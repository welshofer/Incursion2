import Foundation
import QuartzCore

/// The authoritative 30 Hz clock lives in Swift, independently of Godot's frame delivery.
@MainActor
final class TankArenaMatchDriver {
    let localPlayerIndex: Int
    let isSolo: Bool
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
    var ready = false
    var focused = true
    var paused = false

    init(mode: TankArenaSceneMode, localPlayerIndex: Int, classSelections: [Int: TankClass]?,
         humanPlayerIndices: Set<Int>?, randomSeed: UInt64) throws {
        self.localPlayerIndex = localPlayerIndex
        switch mode {
        case .solo: network = nil; isSolo = true
        case .host(let session), .client(let session): network = session; isSolo = false
        }
        if network == nil || network?.isHost == true {
            let humans = humanPlayerIndices ?? [1]
            simulation = try TankArenaSimulation(config: Incursion2Battlefield.config,
                humanPlayerCount: humans.count, arenaWidthTiles: 64, arenaHeightTiles: 64,
                randomSeed: randomSeed, humanPlayerIndices: humans,
                classSelections: classSelections, battlefield: Incursion2Battlefield.generate())
            latest = simulation?.playerSnapshot(forPlayerIndex: localPlayerIndex)
        }
        wireNetwork()
    }

    func setInput(_ next: TankArenaInputState, at time: Double = CACurrentMediaTime()) {
        let ability = input.abilityActivated || next.abilityActivated
        let mine = input.dropMine || next.dropMine
        let firing = input.firing || next.firing
        input = next; input.abilityActivated = ability; input.dropMine = mine; input.firing = firing
        inputTime = time
    }

    func clearInput() { input = .idle }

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
        guard ready, !finished, !(isSolo && (!focused || paused)) else { accumulator = 0; return }
        accumulator += elapsed
        let interval = 1.0 / 30
        while accumulator + 0.00000001 >= interval {
            accumulator -= interval
            let command = focused && !paused && time - inputTime < 0.5 ? input : .idle
            input.abilityActivated = false; input.dropMine = false; input.firing = false
            if let simulation {
                simulation.setInput(for: localPlayerIndex, input: command)
                simulation.advanceTick()
                receive(simulation.playerSnapshot(forPlayerIndex: localPlayerIndex))
                if simulation.hasTerrainChangesThisTick || simulation.currentTick.isMultiple(of: 2) {
                    broadcast(full: simulation.hasTerrainChangesThisTick || simulation.currentTick.isMultiple(of: 30))
                }
            } else if let network, let latest {
                inputTick = max(inputTick + 1, latest.tick + 2)
                network.sendInput(.init(playerIndex: localPlayerIndex, input: command, tick: inputTick))
            }
            if finished { break }
        }
    }

    func stop() {
        loop?.cancel(); loop = nil; ready = false; clearInput()
        network?.onInputReceived = nil; network?.onFullSnapshotReceived = nil
        network?.onDynamicSnapshotReceived = nil; network?.onMatchPlayerDisconnected = nil
    }

    private func receive(_ snapshot: TankArenaSnapshot) {
        guard snapshot.tick >= (latest?.tick ?? -1), !finished else { return }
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
            network.onFullSnapshotReceived = { [weak self] snapshot in
                self?.clientBase = snapshot; self?.receive(snapshot)
            }
            network.onDynamicSnapshotReceived = { [weak self] d in
                guard let self, var base = clientBase, d.tick > (latest?.tick ?? -1) else { return }
                for change in d.terrainChanges where base.terrain.indices.contains(change.tileIndex) { base.terrain[change.tileIndex] = change.tileType }
                base.tick = d.tick; base.elapsedSeconds = d.elapsedSeconds
                base.matchTimerSeconds = max(0, Double(Incursion2Battlefield.config.rules.timeLimitSeconds) - d.elapsedSeconds)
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
            if let snapshot = network.latestReceivedFullSnapshot { clientBase = snapshot; latest = snapshot }
        }
    }
}
