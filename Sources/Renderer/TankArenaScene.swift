import AppKit
import SpriteKit

enum TankArenaSceneMode {
    case solo
    case host(TankArenaNetworkSession)
    case client(TankArenaNetworkSession)
}

/// Owns the match clock and input. Rendering consumes snapshots; it never rewinds the world.
final class TankArenaScene: SKScene {
    static let tileSize: CGFloat = 96
    let sessionID: UUID
    let localPlayerIndex: Int
    var onMatchEnded: ((TankArenaSnapshot) -> Void)?
    var onMatchSnapshotUpdated: ((TankArenaSnapshot) -> Void)?

    private let mode: TankArenaSceneMode
    private var simulation: TankArenaSimulation?
    private var battlefield: TankArenaBattlefieldRenderer!
    private var latest: TankArenaSnapshot?
    private var previous: TankArenaSnapshot?
    private var frameTime: TimeInterval?
    private var accumulator = 0.0
    private var inputAccumulator = 0.0
    private var inputTick = 0
    private var finished = false
    private var keys: Set<UInt16> = []
    private var mouseFiring = false
    private var abilityPressed = false
    private var minePressed = false
    private var pointerInView: CGPoint?
    private var clientFrames: [(time: TimeInterval, snapshot: TankArenaSnapshot)] = []
    private var clientBase: TankArenaSnapshot?
    private var lastPublishedTick = -1

    private var network: TankArenaNetworkSession? {
        switch mode { case .solo: nil; case .host(let session), .client(let session): session }
    }
    private var isClient: Bool { if case .client = mode { return true }; return false }
    private var isSolo: Bool { if case .solo = mode { return true }; return false }

    init(size: CGSize, sessionID: UUID = UUID(), mode: TankArenaSceneMode = .solo,
         localPlayerIndex: Int = 1, classSelections: [Int: TankClass]? = nil,
         humanPlayerIndices: Set<Int>? = nil, randomSeed: UInt64 = 0xC0FFEE) {
        self.sessionID = sessionID
        self.mode = mode
        self.localPlayerIndex = localPlayerIndex
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = NSColor(calibratedRed: 0.06, green: 0.085, blue: 0.065, alpha: 1)
        battlefield = TankArenaBattlefieldRenderer(scene: self, localPlayerIndex: localPlayerIndex)
        if !isClient {
            do {
                let humans = humanPlayerIndices ?? [1]
                simulation = try TankArenaSimulation(config: .battlefield, humanPlayerCount: humans.count,
                    arenaWidthTiles: TankArenaRiverValleyMap.width, arenaHeightTiles: TankArenaRiverValleyMap.height,
                    randomSeed: randomSeed, humanPlayerIndices: humans, classSelections: classSelections,
                    battlefield: TankArenaRiverValleyMap.generate())
                latest = simulation?.playerSnapshot(forPlayerIndex: localPlayerIndex)
            } catch {
                assertionFailure("Could not initialize River Valley: \(error)")
            }
        }
        wireNetwork()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMove(to view: SKView) {
        view.window?.acceptsMouseMovedEvents = true
        view.window?.makeFirstResponder(view)
        if let latest { receive(latest); battlefield.render(latest, delta: 0, reticle: nil) }
        if !isClient { broadcast(full: true) }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if let latest, let battlefield { battlefield.render(latest, delta: 1, reticle: nil) }
    }

    override func willMove(from view: SKView) {
        battlefield.stopAudio()
        clearKeyStates()
        network?.onInputReceived = nil
        network?.onDynamicSnapshotReceived = nil
        network?.onFullSnapshotReceived = nil
        network?.onMatchPlayerDisconnected = nil
        super.willMove(from: view)
    }

    override func update(_ currentTime: TimeInterval) {
        let delta = frameTime.map { min(0.1, max(0, currentTime - $0)) } ?? 0
        frameTime = currentTime
        guard !finished else { return }
        let settings = TankArenaRuntimeSettings.shared
        if settings.menuPresented && isSolo {
            accumulator = 0
            return
        }
        let tickInterval = 1.0 / 30
        if isClient {
            inputAccumulator += delta
            if inputAccumulator >= tickInterval, let latest, let network {
                inputAccumulator.formTruncatingRemainder(dividingBy: tickInterval)
                inputTick = max(inputTick + 1, latest.tick + 2)
                network.sendInput(.init(playerIndex: localPlayerIndex, input: makeInput(), tick: inputTick))
            }
            if let frame = clientRenderFrame(at: currentTime - 0.08) {
                battlefield.render(frame, delta: delta, reticle: reticlePoint)
            }
        } else if let simulation {
            accumulator += delta
            while accumulator >= tickInterval, !finished {
                simulation.setInput(for: localPlayerIndex, input: makeInput())
                simulation.advanceTick()
                accumulator -= tickInterval
                let snapshot = simulation.playerSnapshot(forPlayerIndex: localPlayerIndex)
                receive(snapshot)
                let full = simulation.hasTerrainChangesThisTick || snapshot.tick.isMultiple(of: 30) || snapshot.winnerPlayerIndex != nil
                if full || snapshot.tick.isMultiple(of: 2) { broadcast(full: full) }
            }
            if let latest {
                let frame = previous.map { TankArenaSnapshotInterpolation.blend($0, latest, fraction: accumulator / tickInterval) } ?? latest
                battlefield.render(frame, delta: delta, reticle: reticlePoint)
            }
        }
    }

    @discardableResult
    func handleKeyDown(_ event: NSEvent) -> Bool {
        let code = event.keyCode
        if code == 53 {
            if !event.isARepeat {
                TankArenaRuntimeSettings.shared.menuPresented.toggle()
                clearKeyStates()
            }
            return true
        }
        guard !TankArenaRuntimeSettings.shared.menuPresented else { return false }
        switch code {
        case 13, 0, 1, 2, 123, 124, 49: keys.insert(code)
        case 14: if !event.isARepeat { abilityPressed = true }
        case 46: if !event.isARepeat { minePressed = true }
        case 48: if !event.isARepeat { TankArenaRuntimeSettings.shared.showMinimap.toggle() }
        default: return false
        }
        return true
    }

    @discardableResult
    func handleKeyUp(_ event: NSEvent) -> Bool {
        let handled = [13, 0, 1, 2, 123, 124, 49, 14, 46, 48, 53].contains(event.keyCode)
        keys.remove(event.keyCode)
        return handled
    }

    func clearKeyStates() {
        keys.removeAll(); mouseFiring = false; abilityPressed = false; minePressed = false
    }

    override func mouseMoved(with event: NSEvent) { updatePointer(event) }
    override func mouseDragged(with event: NSEvent) { updatePointer(event) }
    override func mouseDown(with event: NSEvent) {
        guard !TankArenaRuntimeSettings.shared.menuPresented else { return }
        view?.window?.makeFirstResponder(view)
        updatePointer(event)
        mouseFiring = true
    }
    override func mouseUp(with event: NSEvent) { mouseFiring = false; updatePointer(event) }

    private func updatePointer(_ event: NSEvent) {
        guard let view else { return }
        pointerInView = view.convert(event.locationInWindow, from: nil)
    }
    private var reticlePoint: CGPoint? {
        guard TankArenaRuntimeSettings.shared.mouseAimEnabled,
              !TankArenaRuntimeSettings.shared.menuPresented, let pointerInView else { return nil }
        return convertPoint(fromView: pointerInView)
    }
    private func makeInput() -> TankArenaInputState {
        guard !TankArenaRuntimeSettings.shared.menuPresented, view?.window?.isKeyWindow == true else { return .idle }
        var aim = TankArenaVector2.zero
        if let point = reticlePoint,
           let tank = latest?.tanks.first(where: { $0.playerIndex == localPlayerIndex }) {
            aim = (TankArenaVector2(x: point.x / Self.tileSize, y: point.y / Self.tileSize) - tank.position).normalized()
        }
        let input = TankArenaInputState(move: .zero, aim: aim,
            throttle: Double((keys.contains(13) ? 1 : 0) - (keys.contains(1) ? 1 : 0)),
            hullTurn: Double((keys.contains(0) ? 1 : 0) - (keys.contains(2) ? 1 : 0)),
            turretTurn: Double((keys.contains(123) ? 1 : 0) - (keys.contains(124) ? 1 : 0)),
            firing: mouseFiring || keys.contains(49), abilityActivated: abilityPressed, dropMine: minePressed)
        abilityPressed = false; minePressed = false
        return input
    }

    private func receive(_ snapshot: TankArenaSnapshot) {
        guard snapshot.tick >= (latest?.tick ?? -1), !finished else { return }
        previous = latest
        latest = snapshot
        battlefield.consume(snapshot)
        if snapshot.tick - lastPublishedTick >= 3 || lastPublishedTick < 0 || snapshot.winnerPlayerIndex != nil {
            lastPublishedTick = snapshot.tick
            onMatchSnapshotUpdated?(snapshot)
        }
        if snapshot.winnerPlayerIndex != nil {
            finished = true
            let callback = onMatchEnded
            DispatchQueue.main.async { callback?(snapshot) }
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
