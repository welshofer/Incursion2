import AppKit
import QuartzCore
import RealityKit
import OSLog

/// Owns deterministic match timing; RealityKit receives snapshots and never runs gameplay physics.
@MainActor
final class Battlefield3DSession {
    let world: Battlefield3DWorld
    let localPlayerIndex: Int
    var onMatchEnded: ((TankArenaSnapshot) -> Void)?
    var onMatchSnapshotUpdated: ((TankArenaSnapshot) -> Void)?
    var subscription: EventSubscription?
    weak var inputView: NSView?
    var viewport = CGSize(width: 1280, height: 800) { didSet { world.viewport = viewport } }
    var pointer: CGPoint?
    #if DEBUG
    var projectionDiagnostic: ((CGPoint) -> String)?
    #endif
    var keys: Set<UInt16> = []
    var mouseFiring = false
    var firePressed = false
    var abilityPressed = false
    var minePressed = false
    private let mode: TankArenaSceneMode
    private var simulation: TankArenaSimulation?
    private var latest: TankArenaSnapshot?
    private var previous: TankArenaSnapshot?
    private var frameTime: TimeInterval?
    private var clock = Battlefield3DClock()
    private var accumulator = 0.0
    private var inputAccumulator = 0.0
    private var inputTick = 0
    private var finished = false
    private var isReady = false
    private var lastPublishedTick = -1
    private var clientFrames: [(time: TimeInterval, snapshot: TankArenaSnapshot)] = []
    private var clientBase: TankArenaSnapshot?
    #if DEBUG
    private let performanceLog = Logger(subsystem: "com.welshofer.incursion2", category: "Performance")
    private var timingStart: TimeInterval?
    private var timingFrames = 0
    private var timingWork = 0.0
    private var timingStartTick = 0
    #endif
    private var network: TankArenaNetworkSession? {
        switch mode { case .solo: nil; case .host(let session), .client(let session): session }
    }
    private var isClient: Bool { if case .client = mode { true } else { false } }
    private var isSolo: Bool { if case .solo = mode { true } else { false } }

    init(mode: TankArenaSceneMode, localPlayerIndex: Int, classSelections: [Int: TankClass]?,
         humanPlayerIndices: Set<Int>?, randomSeed: UInt64) throws {
        self.mode = mode; self.localPlayerIndex = localPlayerIndex
        world = Battlefield3DWorld(localPlayerIndex: localPlayerIndex)
        if !isClient {
            let humans = humanPlayerIndices ?? [1]
            simulation = try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: humans.count,
                arenaWidthTiles: 64, arenaHeightTiles: 64, randomSeed: randomSeed, humanPlayerIndices: humans,
                classSelections: classSelections, battlefield: Incursion2Battlefield.generate())
            latest = simulation?.playerSnapshot(forPlayerIndex: localPlayerIndex)
        }
        wireNetwork()
        broadcast(full: true)
    }

    func load() async throws {
        while latest == nil { try await Task.sleep(for: .milliseconds(50)) }
        try Task.checkCancellation()
        guard let latest else { return }
        try await world.load(latest)
        isReady = true
        onMatchSnapshotUpdated?(latest)
    }

    func step(delta rawDelta: TimeInterval) {
        guard isReady, !finished else { return }
        let time = CACurrentMediaTime(); frameTime = time
        let delta = clock.advance(at: time, initialDelta: rawDelta)
        if TankArenaRuntimeSettings.shared.menuPresented && isSolo {
            accumulator = 0
            #if DEBUG
            timingStart = nil; timingFrames = 0; timingWork = 0
            #endif
            return
        }
        #if DEBUG
        defer { recordPerformance(frameStart: time) }
        #endif
        let interval = 1.0 / 30
        if isClient {
            inputAccumulator += delta
            if inputAccumulator >= interval, let latest, let network {
                inputAccumulator.formTruncatingRemainder(dividingBy: interval)
                inputTick = max(inputTick + 1, latest.tick + 2)
                network.sendInput(.init(playerIndex: localPlayerIndex, input: makeInput(), tick: inputTick))
            }
            if let frame = clientRenderFrame(at: time - 0.08) { world.render(frame, delta: delta, aimScreen: aimScreenPoint) }
        } else if let simulation {
            accumulator += delta
            while accumulator >= interval, !finished {
                simulation.setInput(for: localPlayerIndex, input: makeInput())
                simulation.advanceTick(); accumulator -= interval
                let snapshot = simulation.playerSnapshot(forPlayerIndex: localPlayerIndex)
                receive(snapshot)
                let full = simulation.hasTerrainChangesThisTick || snapshot.tick.isMultiple(of: 30) || snapshot.winnerPlayerIndex != nil
                if full || snapshot.tick.isMultiple(of: 2) { broadcast(full: full) }
            }
            if let latest {
                let frame = previous.map { TankArenaSnapshotInterpolation.blend($0, latest, fraction: accumulator / interval) } ?? latest
                world.render(frame, delta: delta, aimScreen: aimScreenPoint)
            }
        }
    }

    #if DEBUG
    private func recordPerformance(frameStart: TimeInterval) {
        if timingStart == nil { timingStart = frameStart; timingStartTick = latest?.tick ?? 0 }
        timingFrames += 1; timingWork += CACurrentMediaTime() - frameStart
        guard let start = timingStart, frameStart - start >= 5 else { return }
        let wall = frameStart - start
        let fps = Double(timingFrames) / wall
        let work = timingWork * 1_000 / Double(timingFrames)
        let simulationRate = Double((latest?.tick ?? 0) - timingStartTick) / 30 / wall
        performanceLog.notice("Frames/s: \(fps, privacy: .public); CPU update ms: \(work, privacy: .public); simulation/wall time: \(simulationRate, privacy: .public)")
        timingStart = nil; timingFrames = 0; timingWork = 0
    }
    #endif

    private var aimScreenPoint: CGPoint? {
        guard let pointer, TankArenaRuntimeSettings.shared.mouseAimEnabled, !TankArenaRuntimeSettings.shared.menuPresented else { return nil }
        return pointer
    }
    var aimPoint: TankArenaVector2? {
        guard let pointer = aimScreenPoint else { return nil }
        return world.camera.groundPoint(screen: pointer, viewport: viewport, planeHeight: Battlefield3DAiming.firingHeight)
    }
    private func makeInput() -> TankArenaInputState {
        guard !TankArenaRuntimeSettings.shared.menuPresented, inputView?.window?.isKeyWindow == true else { return .idle }
        #if DEBUG
        if firePressed, let pointer, let report = projectionDiagnostic?(pointer) { performanceLog.notice("Aiming: \(report, privacy: .public)") }
        #endif
        let position = latest?.tanks.first { $0.playerIndex == localPlayerIndex }?.position ?? .zero
        return consumeInput(aim: aimPoint.map { ($0 - position).normalized() } ?? .zero)
    }

    /// Preserve short presses until a simulation tick consumes them, even between display frames.
    func consumeInput(aim: TankArenaVector2) -> TankArenaInputState {
        let input = TankArenaInputState(move: .zero, aim: aim,
            throttle: Double((keys.contains(13) ? 1 : 0) - (keys.contains(1) ? 1 : 0)),
            hullTurn: Double((keys.contains(0) ? 1 : 0) - (keys.contains(2) ? 1 : 0)),
            turretTurn: Double((keys.contains(123) ? 1 : 0) - (keys.contains(124) ? 1 : 0)),
            firing: firePressed || mouseFiring || keys.contains(49), abilityActivated: abilityPressed, dropMine: minePressed)
        firePressed = false; abilityPressed = false; minePressed = false
        return input
    }
    func clearInput() { keys.removeAll(); mouseFiring = false; firePressed = false; abilityPressed = false; minePressed = false }
    func stop() {
        isReady = false
        clearInput(); subscription?.cancel(); subscription = nil; world.stop()
        network?.onInputReceived = nil; network?.onDynamicSnapshotReceived = nil
        network?.onFullSnapshotReceived = nil; network?.onMatchPlayerDisconnected = nil
    }
    private func receive(_ snapshot: TankArenaSnapshot) {
        guard snapshot.tick >= (latest?.tick ?? -1), !finished else { return }
        previous = latest; latest = snapshot
        if isReady { world.consume(snapshot) }
        if snapshot.tick - lastPublishedTick >= 3 || lastPublishedTick < 0 || snapshot.winnerPlayerIndex != nil {
            lastPublishedTick = snapshot.tick; onMatchSnapshotUpdated?(snapshot)
        }
        if snapshot.winnerPlayerIndex != nil {
            finished = true
            let callback = onMatchEnded
            Task { @MainActor in callback?(snapshot) }
        }
    }

    private func broadcast(full: Bool) {
        guard let network, network.isHost, let simulation else { return }
        for id in network.allGamePlayerIDs where id != network.localGamePlayerID {
            guard let index = network.playerIndexByGamePlayerID[id],
                  !network.disconnectedPlayerIndices.contains(index),
                  let player = network.remotePlayer(forGamePlayerID: id) else { continue }
            if full { network.sendFullSnapshot(simulation.playerSnapshot(forPlayerIndex: index), to: player) }
            else { network.sendDynamicSnapshot(simulation.dynamicSnapshot(forPlayerIndex: index), to: player) }
        }
    }

    private func wireNetwork() {
        guard let network else { return }
        if network.isHost {
            network.onInputReceived = { [weak self] message in
                self?.simulation?.setInput(for: message.playerIndex, input: message.input, forTick: message.tick)
            }
            network.onMatchPlayerDisconnected = { [weak self, weak network] _, index in
                guard let index else { return }
                self?.simulation?.convertPlayerToBot(index)
                network?.sendPlayerEvent(.init(playerIndex: index, event: .convertedToBot))
            }
        } else {
            network.onFullSnapshotReceived = { [weak self] snapshot in self?.receiveFull(snapshot) }
            network.onDynamicSnapshotReceived = { [weak self] dynamic in
                guard let self, var base = self.clientBase, dynamic.tick > (self.latest?.tick ?? -1) else { return }
                for change in dynamic.terrainChanges where base.terrain.indices.contains(change.tileIndex) {
                    base.terrain[change.tileIndex] = change.tileType
                }
                base.tick = dynamic.tick
                base.elapsedSeconds = dynamic.elapsedSeconds
                base.matchTimerSeconds = max(0, Double(TankArenaV1Config.battlefield.rules.timeLimitSeconds) - dynamic.elapsedSeconds)
                base.stateChecksum = dynamic.stateChecksum; base.randomState = dynamic.randomState
                base.scores = dynamic.scores
                base.tanks = dynamic.tanks; base.projectiles = dynamic.projectiles; base.impacts = dynamic.impacts
                base.pickups = dynamic.pickups; base.mines = dynamic.mines; base.winnerPlayerIndex = dynamic.winnerPlayerIndex
                base.lastKnownEnemyPositions = dynamic.lastKnownEnemyPositions; base.damageEvents = dynamic.damageEvents
                base.smokeClouds = dynamic.smokeClouds; base.radarPings = dynamic.radarPings
                base.artilleryStrikes = dynamic.artilleryStrikes; base.pillboxes = dynamic.pillboxes
                base.reloadProgressByPlayerIndex = dynamic.reloadProgressByPlayerIndex
                base.visibleTileIndicesByPlayer = [self.localPlayerIndex: dynamic.visibleTileIndices]
                self.clientBase = base
                self.bufferClient(base)
            }
            if let pending = network.latestReceivedFullSnapshot { receiveFull(pending) }
        }
    }
    private func receiveFull(_ snapshot: TankArenaSnapshot) {
        guard snapshot.tick >= (latest?.tick ?? -1) else { return }
        clientBase = snapshot
        bufferClient(snapshot)
    }
    private func bufferClient(_ snapshot: TankArenaSnapshot) {
        clientFrames.append((frameTime ?? CACurrentMediaTime(), snapshot))
        if clientFrames.count > 12 { clientFrames.removeFirst(clientFrames.count - 12) }
        receive(snapshot)
    }
    private func clientRenderFrame(at time: TimeInterval) -> TankArenaSnapshot? {
        guard let first = clientFrames.first else { return latest }
        if time <= first.time { return first.snapshot }
        for pair in zip(clientFrames, clientFrames.dropFirst()) where time <= pair.1.time {
            let duration = max(0.001, pair.1.time - pair.0.time)
            return TankArenaSnapshotInterpolation.blend(pair.0.snapshot, pair.1.snapshot, fraction: (time - pair.0.time) / duration)
        }
        // A network stall freezes the last known state instead of extrapolating through walls.
        return clientFrames.last?.snapshot
    }
}

/// Render callbacks can arrive late or skip frames. Advance gameplay by monotonic elapsed time,
/// with bounded catch-up after a debugger stop or a long app suspension.
struct Battlefield3DClock {
    private var previousTime: TimeInterval?

    mutating func advance(at time: TimeInterval, initialDelta: TimeInterval) -> TimeInterval {
        let elapsed = previousTime.map { time - $0 } ?? initialDelta
        previousTime = time
        return min(0.25, max(0, elapsed))
    }
}
