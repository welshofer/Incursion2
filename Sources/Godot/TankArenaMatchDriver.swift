import Foundation
import QuartzCore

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
    var onMatchEnded: ((TankArenaSnapshot) -> Void)?
    private(set) var latest: TankArenaSnapshot?
    private var simulation: TankArenaSimulation?
    private let network: TankArenaNetworkSession?
    private var clientBase: TankArenaSnapshot?
    private var input = TankArenaInputState.idle
    private var inputTime = 0.0
    private var inputTick = 0
    private var loop: Task<Void, Never>?
    private var accumulator = 0.0
    private var lastTime: Double?
    private var finished = false
    private var finishing = false
    var benchmarking = false
    var ready = false
    var focused = true
    var paused = false

    init(mode: TankArenaSceneMode, localPlayerIndex: Int, classSelections: [Int: TankClass]?,
         humanPlayerIndices: Set<Int>?, randomSeed: UInt64, map: TankArenaMapSelection = .riverValley,
         battleLength: TankArenaBattleLength = .short,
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
            let defaults: [Int: TankClass] = [1: .medium, 2: .heavy, 3: .light, 4: .medium]
            let classes = defaults.merging(classSelections ?? [:]) { _, selected in selected }
            simulation = try TankArenaSimulation(config: config,
                humanPlayerCount: humans.count, arenaWidthTiles: 64, arenaHeightTiles: 64,
                randomSeed: randomSeed, humanPlayerIndices: humans,
                classSelections: classes, battlefield: try map.makeMap(), trainingMode: map.isTraining)
            latest = simulation?.playerSnapshot(forPlayerIndex: localPlayerIndex)
        }
        wireNetwork()
    }

    func prepareBenchmark() {
        guard let simulation, isSolo else { return }
        benchmarking = true
        var state = simulation.snapshot()
        for i in state.tanks.indices {
            state.tanks[i].position = .init(x: 22.5 + Double(i) * 3, y: 33.5)
            state.tanks[i].bodyAngle = -.pi / 2; state.tanks[i].turretAngle = -.pi / 2
            state.tanks[i].invulnerabilityTicksRemaining = 10_000
        }
        simulation.restoreState(from: state)
        latest = benchmarkSnapshot(simulation.snapshot())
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

    func setRendererInput(_ next: TankArenaInputState, generation: Int?) {
        guard (generation ?? 0) == inputGeneration else { return }
        setInput(next, at: clock())
    }

    func observeTrainingLesson(_ action: String, generation: Int?) {
        guard mapSelection.isTraining, ready, focused, !paused,
              (generation ?? 0) == inputGeneration,
              let tank = latest?.tanks.first(where: { $0.playerIndex == localPlayerIndex }) else { return }
        training.observeLessonAction(action, tank: tank)
    }

    func clearInput() { input = .idle }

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
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.advance(at: CACurrentMediaTime())
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
    }

    /// Public within the module for deterministic clock/replay tests without a renderer.
    func advance(at time: Double) {
        let elapsed = lastTime.map { min(0.25, max(0, time - $0)) } ?? 0
        lastTime = time
        guard ready, !finished, !finishing, !(isSolo && (!focused || paused)) else { accumulator = 0; return }
        updateRemoteHostState(at: time)
        accumulator += elapsed
        let interval = 1.0 / 30
        while accumulator + 0.00000001 >= interval {
            accumulator -= interval
            let command = focused && !paused && time - inputTime < 0.5 ? input : .idle
            input.abilityActivated = false; input.dropMine = false; input.firing = false
            if let simulation {
                simulation.setInput(for: localPlayerIndex, input: command)
                simulation.advanceTick()
                if mapSelection.isTraining { training.observe(simulation.snapshot(forPlayerIndex: localPlayerIndex), player: localPlayerIndex) }
                handleAuthoritativeSnapshot(
                    benchmarking ? benchmarkSnapshot(simulation.snapshot()) : simulation.playerSnapshot(forPlayerIndex: localPlayerIndex),
                    terrainChanged: simulation.hasTerrainChangesThisTick,
                    sendTerminal: { [self] completion in
                        guard let network, network.isHost else { completion(); return }
                        var snapshots: [String: TankArenaSnapshot] = [:]
                        for id in network.allGamePlayerIDs where id != network.localGamePlayerID {
                            guard let index = network.playerIndexByGamePlayerID[id],
                                  !network.disconnectedPlayerIndices.contains(index) else { continue }
                            snapshots[id] = simulation.playerSnapshot(forPlayerIndex: index)
                        }
                        network.sendTerminalResults(snapshots, completed: completion)
                    }, sendLive: { [self] full in broadcast(full: full) })
            } else if let network, let latest, !remoteHostStalled {
                inputTick = max(inputTick + 1, latest.tick + 2)
                let message = TankArenaInputMessage(playerIndex: localPlayerIndex, input: command, tick: inputTick)
                network.sendInput(message)
                onClientInputSent?(message)
            }
            if finished || finishing { break }
        }
    }

    /// Terminal publication is independent of ordinary snapshot cadence and precedes teardown.
    func handleAuthoritativeSnapshot(_ snapshot: TankArenaSnapshot, terrainChanged: Bool,
                                     sendTerminal: (@escaping () -> Void) -> Void,
                                     sendLive: (Bool) -> Void) {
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
            if terrainChanged || snapshot.tick.isMultiple(of: 2) {
                sendLive(terrainChanged || snapshot.tick.isMultiple(of: 30))
            }
        }
    }

    func stop() {
        finishing = false
        loop?.cancel(); loop = nil; ready = false; clearInput()
        network?.onInputReceived = nil; network?.onFullSnapshotReceived = nil
        network?.onDynamicSnapshotReceived = nil; network?.onMatchPlayerDisconnected = nil
    }

    private func receive(_ snapshot: TankArenaSnapshot) {
        guard snapshot.tick >= (latest?.tick ?? -1), !finished else { return }
        if isRemoteClient, snapshot.tick > (latest?.tick ?? -1) {
            lastAuthoritativeTime = clock()
            setRemoteHostStalled(false)
        }
        latest = snapshot; onSnapshot?(snapshot)
        if snapshot.winnerPlayerIndex != nil {
            finished = true; onMatchEnded?(snapshot)
        }
    }

    private func broadcast(full: Bool) {
        guard let network, network.isHost, let simulation else { return }
        for id in network.allGamePlayerIDs where id != network.localGamePlayerID {
            guard let index = network.playerIndexByGamePlayerID[id], !network.disconnectedPlayerIndices.contains(index),
                  let player = network.remotePlayer(forGamePlayerID: id) else { continue }
            if full { network.sendFullSnapshot(simulation.playerSnapshot(forPlayerIndex: index), to: player) }
            else { network.sendDynamicSnapshot(simulation.dynamicSnapshot(forPlayerIndex: index), to: player) }
        }
    }

    private func wireNetwork() {
        guard let network else { return }
        if !isRemoteClient {
            network.onInputReceived = { [weak self] message in
                self?.simulation?.setInput(for: message.playerIndex, input: message.input, forTick: message.tick)
            }
            network.onMatchPlayerDisconnected = { [weak self, weak network] _, index in
                guard let index else { return }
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
                base.visibleTileIndicesByPlayer = [localPlayerIndex: d.visibleTileIndices]
                clientBase = base; receive(base)
            }
            if let snapshot = network.latestReceivedFullSnapshot { clientBase = snapshot; receive(snapshot) }
        }
    }
}

extension TankArenaMatchDriver {
    func stageCrossing(_ deployment: Crossing.Deployment) throws {
        guard isSolo else { throw CocoaError(.featureUnsupported) }
        let sim = try Crossing.read().simulation(heavy: deployment.heavy, duel: deployment.duel,
            field: deployment.field, lane: deployment.lane, scout: deployment.scout,
            equipped: Bundle.main.bundleIdentifier != "com.welshofer.incursion2.crossing", battleLength: battleLength)
        mapSelection = deployment.field.base
        matchRules = sim.matchRules
        clearInput()
        accumulator = 0
        lastTime = nil
        finished = false
        finishing = false
        simulation = sim
        latest = sim.playerSnapshot(forPlayerIndex: localPlayerIndex)
    }
}
