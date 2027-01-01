import Foundation
import QuartzCore

/// macOS sees the visible battlefield and its hidden native host as different
/// processes. Keep the active 30 Hz host timer from being coalesced into
/// 150–200 ms bursts when macOS considers its own window fully occluded.
/// This activity permits normal Mac sleep and ends with the last owner.
private final class RunningMatchActivity {
    private let token = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
        reason: "Run the Incursion 2 match clock while the Godot battlefield is active")

    deinit { ProcessInfo.processInfo.endActivity(token) }
}

/// The authoritative 30 Hz clock lives in Swift, independently of Godot's frame delivery.
@MainActor
final class TankArenaMatchDriver {
    let localPlayerIndex: Int
    let isSolo: Bool
    private let isRemoteClient: Bool
    private let clock: () -> Double
    private let battleLength: TankArenaBattleLength
    private var lastAuthoritativeTime: Double?
    private(set) var remoteHostStalled = false
    private(set) var inputGeneration = 0
    var onRemoteHostStalled: ((Bool) -> Void)?
    var onClientInputSent: ((TankArenaInputMessage) -> Void)?
    static let hostStallTimeout = 3.0
    private(set) var mapSelection: TankArenaMapSelection
    private(set) var matchRules: TankArenaMatchRules
    private(set) var training = TankArenaTrainingProgress()
    var onSnapshot: ((TankArenaSnapshot) -> Void)?
    var onMatchEnded: ((TankArenaSnapshot) -> Void)? {
        didSet { deliverPendingResult() }
    }
    private var pendingResult: TankArenaSnapshot?
    private(set) var latest: TankArenaSnapshot?
    private var simulation: TankArenaSimulation?
    private var peerIDs: [Int: TankArenaPeerIDs] = [:]
    private let network: TankArenaNetworkSession?
    private var clientBase: TankArenaSnapshot?
    private var input = TankArenaInputState.idle
    private var inputTime = 0.0
    private var inputTick = 0
    private var outbox = TankArenaActionOutbox()
    private var remoteControls: [Int: TankArenaRemoteControls] = [:]
    private var minimumInputTick = 0
    private var loop: Task<Void, Never>?
    private var activity: RunningMatchActivity?
    var hasMatchActivity: Bool { activity != nil }
    private var accumulator = 0.0
    private var lastTime: Double?
    private var finished = false
    private var finishing = false
    var benchmarking = false
    var onSimulationSample: ((Double) -> Void)?
    var ready = false
    var focused = true
    var paused = false

    init(mode: TankArenaSceneMode, localPlayerIndex: Int, classSelections: [Int: TankClass]?,
         humanPlayerIndices: Set<Int>?, randomSeed: UInt64, map: TankArenaMapSelection = .riverValley,
         battleLength: TankArenaBattleLength = .short,
         swapApproaches: Bool = false,
         clock: @escaping () -> Double = { CACurrentMediaTime() }) throws {
        self.clock = clock
        self.battleLength = battleLength
        mapSelection = map
        let config = map.config(battleLength: battleLength)
        matchRules = config.rules
        self.localPlayerIndex = localPlayerIndex
        switch mode {
        case .solo: network = nil; isSolo = true; isRemoteClient = false
        case .host(let session): network = session; isSolo = false; isRemoteClient = false
        case .client(let session): network = session; isSolo = false; isRemoteClient = !map.isTraining
        }
        if !isRemoteClient {
            let humans: Set<Int> = map.isTraining ? [1, 2, 3, 4] : (humanPlayerIndices ?? [1])
            let defaults: [Int: TankClass] = [1: .medium, 2: .heavy, 3: map.isTraining ? .medium : .light, 4: .medium]
            let classes = defaults.merging(classSelections ?? [:]) { _, selected in selected }
            simulation = try TankArenaSimulation(config: config,
                humanPlayerCount: humans.count, arenaWidthTiles: 64, arenaHeightTiles: 64,
                randomSeed: randomSeed, humanPlayerIndices: humans,
                classSelections: classes, battlefield: try map.makeMap(swapApproaches: swapApproaches),
                trainingMode: map.isTraining)
            latest = simulation?.playerSnapshot(forPlayerIndex: localPlayerIndex)
        }
        wireNetwork()
    }

    private var fourTankDrill = false

    func prepareBenchmark(fourTanks: Bool = false) {
        guard let simulation, isSolo else { return }
        benchmarking = true
        fourTankDrill = fourTanks
        var state = simulation.snapshot()
        for i in state.tanks.indices {
            if fourTanks {
                let west = i.isMultiple(of: 2)
                state.tanks[i].position = .init(x: west ? 28 : 36, y: i < 2 ? 33 : 35)
                state.tanks[i].bodyAngle = west ? -.pi / 2 : .pi / 2
                state.tanks[i].turretAngle = state.tanks[i].bodyAngle
                state.tanks[i].invulnerabilityTicksRemaining = 90_000
                continue
            }
            state.tanks[i].position = .init(x: 22.5 + Double(i) * 3, y: 33.5)
            state.tanks[i].bodyAngle = -.pi / 2; state.tanks[i].turretAngle = -.pi / 2
            state.tanks[i].invulnerabilityTicksRemaining = 10_000
        }
        simulation.restoreState(from: state)
        latest = benchmarkSnapshot(simulation.snapshot())
    }

    /// Fixed positions on two open lanes. Keep all four models moving, firing and in
    /// view even on a baseline where bots can get stuck. Only the benchmark uses this.
    private func driveFormation(_ simulation: TankArenaSimulation) {
        guard let latest else { return }
        for (i, tank) in latest.tanks.enumerated() {
            let west = i.isMultiple(of: 2)
            let phase = (simulation.currentTick + i * 60) % 360
            let goal = (west ? 28.0 : 36.0) + (phase < 180 ? 1.5 : -1.5)
            var input = TankArenaInputState.idle
            input.throttle = min(1, max(-1, (goal - tank.position.x) * (west ? 1 : -1)))
            input.aim = .init(x: west ? 1 : -1, y: sin(Double(phase) * .pi / 180) * 0.06)
            input.firing = true
            input.abilityActivated = phase == 0
            simulation.setInput(for: tank.playerIndex, input: input)
        }
    }

    private func benchmarkSnapshot(_ source: TankArenaSnapshot) -> TankArenaSnapshot {
        var value = source
        value.visibleTileIndicesByPlayer[localPlayerIndex] = Array(0..<4096)
        return value
    }

    func setInput(_ next: TankArenaInputState, at time: Double = CACurrentMediaTime()) {
        updateRemoteHostState(at: time)
        guard !remoteHostStalled else { clearInput(); return }
        let target = next.abilityActivated ? next.abilityTarget : input.abilityTarget
        let ability = input.abilityActivated || next.abilityActivated
        let mine = input.dropMine || next.dropMine
        let firing = input.firing || next.firing
        input = next; input.abilityTarget = target; input.abilityActivated = ability; input.dropMine = mine; input.firing = firing
        inputTime = time
    }

    func setRendererInput(_ next: TankArenaInputState, generation: Int?, tap: TankArenaAction? = nil) {
        guard (generation ?? 0) == inputGeneration, ready, focused, !paused, !finished, !finishing else { return }
        let time = clock()
        setInput(next, at: time)
        guard !remoteHostStalled, let tap, tap.observedTick >= minimumInputTick else { return }
        if let simulation {
            simulation.submit(tap, for: localPlayerIndex)
        } else {
            outbox.submit(tap, at: time)
        }
    }

    func observeTrainingLesson(_ action: String, generation: Int?) {
        guard mapSelection.isTraining, ready, focused, !paused,
              (generation ?? 0) == inputGeneration,
              let tank = latest?.tanks.first(where: { $0.playerIndex == localPlayerIndex }) else { return }
        training.observeLessonAction(action, tank: tank)
    }

    func clearInput() {
        input = .idle
        outbox = TankArenaActionOutbox()
        simulation?.cancelActions(for: localPlayerIndex)
    }

    /// The renderer may announce the same active window more than once
    /// during launch. Only a transition should cancel a pending command.
    @discardableResult
    func setRendererActivity(focused: Bool, paused: Bool) -> Bool {
        guard focused != self.focused || paused != self.paused else { return false }
        self.focused = focused
        self.paused = paused
        clearInput()
        if isSolo {
            // No simulation time passes in a solo menu or behind another
            // window. Start a fresh interval even if the timer was suspended.
            lastTime = clock()
            accumulator = 0
        }
        return true
    }

    private func updateRemoteHostState(at time: Double) {
        guard isRemoteClient, ready, !finished else { return }
        if lastAuthoritativeTime == nil { lastAuthoritativeTime = time }
        setRemoteHostStalled(time - (lastAuthoritativeTime ?? time) >= Self.hostStallTimeout)
    }

    private func setRemoteHostStalled(_ stalled: Bool) {
        guard remoteHostStalled != stalled else { return }
        remoteHostStalled = stalled
        inputGeneration += 1
        clearInput() // Neither queued fire nor movement may survive a stall or recovery.
        inputTick = latest?.tick ?? 0
        onRemoteHostStalled?(stalled)
    }

    func start() {
        guard loop == nil else { return }
        loop = Task(priority: .userInitiated) { [weak self] in
            while !Task.isCancelled {
                let start = CACurrentMediaTime()
                self?.advance(at: start)
                guard let remaining = self?.timeUntilNextTick else { return }
                // Sleep to the next simulation boundary. Subtract work already
                // done this turn and retain fractional time across wakeups.
                let delay = max(0.001, remaining - (CACurrentMediaTime() - start))
                try? await Task.sleep(for: .seconds(delay), tolerance: .microseconds(500))
            }
        }
    }

    private var timeUntilNextTick: Double { 1.0 / 30 - accumulator }

    /// Public within the module for deterministic clock/replay tests without a renderer.
    func advance(at time: Double) {
        let previousTime = lastTime
        lastTime = time
        guard ready, !finished, !finishing, !(isSolo && (!focused || paused)) else {
            activity = nil
            accumulator = 0
            return
        }
        if let previousTime, time - previousTime > 0.5, let simulation {
            // Host sleep or a long freeze may leave old packets in the actor
            // queue while the simulation clock barely advanced.
            clearInput()
            for player in remoteControls.keys { simulation.cancelActions(for: player) }
            remoteControls.removeAll(keepingCapacity: true)
            minimumInputTick = simulation.currentTick + 1
        }
        let elapsed = previousTime.map { min(0.25, max(0, time - $0)) } ?? 0
        if loop != nil && activity == nil { activity = RunningMatchActivity() }
        updateRemoteHostState(at: time)
        accumulator += elapsed
        let interval = 1.0 / 30
        while accumulator + 0.00000001 >= interval {
            accumulator -= interval
            let command = focused && !paused && time - inputTime < 0.5 ? input : .idle
            input.abilityActivated = false; input.dropMine = false; input.firing = false
            if let simulation {
                for (player, controls) in remoteControls {
                    simulation.setInput(for: player, input: controls.sample(
                        at: simulation.currentTick, life: simulation.currentLife(of: player)))
                }
                if fourTankDrill {
                    driveFormation(simulation)
                } else {
                    simulation.setInput(for: localPlayerIndex, input: command)
                }
                if let onSimulationSample {
                    let tickStart = CACurrentMediaTime()
                    simulation.advanceTick()
                    onSimulationSample((CACurrentMediaTime() - tickStart) * 1000)
                } else {
                    simulation.advanceTick()
                }
                if mapSelection.isTraining { training.observe(simulation.snapshot(forPlayerIndex: localPlayerIndex), player: localPlayerIndex) }
                handleAuthoritativeSnapshot(
                    benchmarking ? benchmarkSnapshot(simulation.snapshot()) : simulation.playerSnapshot(forPlayerIndex: localPlayerIndex),
                    sendTerminal: { [self] completion in
                        guard let network, network.isHost else { completion(); return }
                        var snapshots: [String: TankArenaSnapshot] = [:]
                        for id in network.allGamePlayerIDs where id != network.localGamePlayerID {
                            guard let index = network.playerIndexByGamePlayerID[id],
                                  !network.disconnectedPlayerIndices.contains(index) else { continue }
                            snapshots[id] = fullView(for: index)
                        }
                        network.sendTerminalResults(snapshots, completed: completion)
                    }, sendLive: { [self] in broadcast() })
            } else if let network, let latest, !remoteHostStalled {
                inputTick = max(inputTick + 1, latest.tick + 2)
                let tank = latest.tanks.first { $0.playerIndex == localPlayerIndex }
                let taps = outbox.take(at: time, tick: latest.tick, life: tank?.isAlive == true ? tank?.deaths : nil)
                let message = TankArenaInputMessage(playerIndex: localPlayerIndex, input: command, tick: inputTick,
                    observedTick: latest.tick, life: tank?.deaths, actions: taps)
                network.sendInput(message)
                onClientInputSent?(message)
            }
            if finished || finishing { break }
        }
    }

    /// Terminal publication is independent of ordinary snapshot cadence and precedes teardown.
    func handleAuthoritativeSnapshot(_ snapshot: TankArenaSnapshot,
                                     sendTerminal: (@escaping () -> Void) -> Void,
                                     sendLive: () -> Void) {
        guard !finished, !finishing else { return }
        if snapshot.winnerPlayerIndex != nil {
            finishing = true
            latest = snapshot; onSnapshot?(snapshot)
            sendTerminal { [weak self] in
                guard let self, finishing else { return }
                finishing = false
                receive(snapshot)
            }
        } else {
            receive(snapshot)
            sendLive()
        }
    }

    func stop() {
        finishing = false
        pendingResult = nil
        peerIDs.removeAll()
        loop?.cancel(); loop = nil; activity = nil; ready = false; clearInput()
        network?.onInputReceived = nil; network?.onFullSnapshotReceived = nil
        network?.onDynamicSnapshotReceived = nil; network?.onMatchPlayerDisconnected = nil
    }

    private func receive(_ snapshot: TankArenaSnapshot) {
        guard snapshot.tick >= (latest?.tick ?? -1), !finished else { return }
        if isRemoteClient, snapshot.tick > (latest?.tick ?? -1) {
            lastAuthoritativeTime = clock()
            setRemoteHostStalled(false)
        }
        if isRemoteClient { outbox.acknowledge(snapshot.actionReceipts) }
        latest = snapshot; onSnapshot?(snapshot)
        if snapshot.winnerPlayerIndex != nil {
            finished = true
            pendingResult = snapshot
            deliverPendingResult()
        }
    }

    // A client can consume the session's cached final frame during init, before the bridge binds.
    private func deliverPendingResult() {
        guard let pendingResult, let onMatchEnded else { return }
        self.pendingResult = nil
        onMatchEnded(pendingResult)
    }

    func fullView(for player: Int) -> TankArenaSnapshot? {
        guard var view = simulation?.playerSnapshot(forPlayerIndex: player) else { return nil }
        peerIDs[player, default: .init()].assign(to: &view)
        return view
    }

    func dynamicView(for player: Int) -> TankArenaDynamicSnapshot? {
        guard var view = simulation?.dynamicSnapshot(forPlayerIndex: player) else { return nil }
        peerIDs[player, default: .init()].assign(to: &view)
        return view
    }

    func publication(for player: Int) -> TankArenaPublication? {
        guard let simulation else { return nil }
        return TankArenaPublication(for: player, in: simulation)
    }

    private func broadcast() {
        guard let network, network.isHost else { return }
        for id in network.allGamePlayerIDs where id != network.localGamePlayerID {
            guard let index = network.playerIndexByGamePlayerID[id], !network.disconnectedPlayerIndices.contains(index),
                  let delivery = publication(for: index),
                  let player = network.remotePlayer(forGamePlayerID: id) else { continue }
            if delivery == .full, let view = fullView(for: index) { network.sendFullSnapshot(view, to: player) }
            else if let view = dynamicView(for: index) { network.sendDynamicSnapshot(view, to: player) }
        }
    }

    func receiveRemoteInput(_ message: TankArenaInputMessage) {
        let player = message.playerIndex
        guard let simulation, !isSolo, !finished, !finishing, ready, player != localPlayerIndex,
              network?.disconnectedPlayerIndices.contains(player) == false,
              (1...matchRules.maxPlayers).contains(player),
              let observed = message.observedTick, observed >= minimumInputTick,
              observed <= simulation.currentTick else { return }
        remoteControls[player, default: .init()].receive(message, at: simulation.currentTick)
        // Process receipts independently of movement ordering. A reordered
        // packet may be the only surviving copy of an earlier press.
        if let actions = message.actions {
            for tap in actions.prefix(TankArenaAction.capacity) where tap.observedTick >= minimumInputTick
                && tap.observedTick <= observed {
                simulation.submit(tap, for: player)
            }
        }
    }

    private func wireNetwork() {
        guard let network else { return }
        if !isRemoteClient {
            network.onInputReceived = { [weak self] message in
                self?.receiveRemoteInput(message)
            }
            network.onMatchPlayerDisconnected = { [weak self, weak network] _, index in
                guard let index else { return }
                self?.remoteControls.removeValue(forKey: index)
                self?.simulation?.convertPlayerToBot(index)
                network?.sendPlayerEvent(.init(playerIndex: index, event: .convertedToBot))
            }
        } else {
            network.onFullSnapshotReceived = { [weak self] snapshot in
                guard let self, snapshot.tick >= (latest?.tick ?? -1) else { return }
                clientBase = snapshot; receive(snapshot)
            }
            network.onDynamicSnapshotReceived = { [weak self] d in
                guard let self, var base = clientBase, d.tick > (latest?.tick ?? -1) else { return }
                for change in d.terrainChanges where base.terrain.indices.contains(change.tileIndex) { base.terrain[change.tileIndex] = change.tileType }
                base.tick = d.tick; base.elapsedSeconds = d.elapsedSeconds
                base.matchTimerSeconds = max(0, Double(matchRules.timeLimitSeconds) - d.elapsedSeconds)
                base.scores = d.scores; base.tanks = d.tanks; base.projectiles = d.projectiles
                base.impacts = d.impacts; base.pickups = d.pickups; base.mines = d.mines
                base.winnerPlayerIndex = d.winnerPlayerIndex; base.damageEvents = d.damageEvents
                base.smokeClouds = d.smokeClouds; base.radarPings = d.radarPings
                base.artilleryStrikes = d.artilleryStrikes; base.pillboxes = d.pillboxes
                base.lastKnownEnemyPositions = d.lastKnownEnemyPositions
                base.reloadProgressByPlayerIndex = d.reloadProgressByPlayerIndex
                base.audibleEngines = d.audibleEngines
                base.actionReceipts = d.actionReceipts
                base.combatCues = d.combatCues
                base.visibleTileIndicesByPlayer = [localPlayerIndex: d.visibleTileIndices]
                clientBase = base; receive(base)
            }
            if let snapshot = network.latestReceivedFullSnapshot { network.onFullSnapshotReceived?(snapshot) }
        }
    }
}

extension TankArenaMatchDriver {
    func stageCrossing(_ deployment: Crossing.Deployment, swapApproaches: Bool = false) throws {
        guard isSolo else { throw CocoaError(.featureUnsupported) }
        let sim = try Crossing.read().simulation(heavy: deployment.heavy, duel: deployment.duel,
            field: deployment.field, lane: deployment.lane, scout: deployment.scout,
            equipped: Bundle.main.bundleIdentifier != "com.welshofer.incursion2.crossing", battleLength: battleLength,
            swapApproaches: swapApproaches)
        mapSelection = deployment.field.base
        matchRules = sim.matchRules
        clearInput()
        minimumInputTick = 0
        accumulator = 0
        lastTime = nil
        finished = false
        finishing = false
        pendingResult = nil
        simulation = sim
        latest = sim.playerSnapshot(forPlayerIndex: localPlayerIndex)
    }
}
