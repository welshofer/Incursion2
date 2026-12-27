import GameKit
import Foundation

@MainActor @Observable
final class TankArenaNetworkSession: NSObject, GKMatchDelegate {
    enum Role: Equatable, Sendable {
        case host
        case client
    }

    nonisolated private let ingress = TankArenaIngress()
    private let match: GKMatch
    private let terminalDelivery = TankArenaTerminalDelivery()
    let controlDelivery = TankArenaControlDelivery()
    private(set) var transportNotice: String?
    private(set) var controlSendFailed = false
    private var failedControlKeys: Set<String> = []
    private var retryingControlKeys: Set<String> = []
    let localGamePlayerID: String
    private(set) var role: Role
    private(set) var playerIndexByGamePlayerID: [String: Int] = [:]
    private(set) var disconnectedPlayerIndices: Set<Int> = []
    private static let maxPlayerIndex = 4
    private static let minPlayerIndex = 1
    private static let maxSnapshotTickDelta = 60 // 2 seconds at 30Hz
    private static let maxSnapshotFutureTickDelta = 120 // 4 seconds at 30Hz
    private static let maxInitialInputTick = 60
    private static let maxDisplayNameCharacters = 24
    private static let messageRateWindowSeconds: TimeInterval = 1.0
    private static let maxInputMessagesPerSecond = 120
    private static let maxDynamicSnapshotMessagesPerSecond = 30
    private static let maxLobbyControlMessagesPerSecond = 12
    private static let maxTankStateCount = 16
    private static let maxProjectileCount = 2_048
    private static let maxImpactCount = 2_048
    private static let maxPillboxCount = 256
    private static let maxPickupCount = 256
    private static let maxMineCount = 512
    private static let maxGhostPositionCount = 16
    private static let maxDamageEventCount = 4_096
    private static let maxSmokeCloudCount = 256
    private static let maxRadarPingCount = 256
    private static let maxArtilleryStrikeCount = 256
    private static let maxVisibleTileIndexCount = 250_000
    private static let maxTerrainChangeCount = 1_024

    private var lastHandledInputTickByPlayerIndex: [Int: Int] = [:]
    private var lastHandledDynamicSnapshotTickByPlayerIndex: [Int: Int] = [:]
    private var lastHandledFullSnapshotTickByPlayerIndex: [Int: Int] = [:]
    private var activeMatchID: UInt64?
    private var lastHandledSnapshotTick = -1
    private var recentInputMessageTimesByPlayerIndex: [Int: [TimeInterval]] = [:]
    private var recentDynamicSnapshotTimesByPlayerIndex: [Int: [TimeInterval]] = [:]
    private var recentLobbyControlMessageTimesByPlayerIndex: [Int: [TimeInterval]] = [:]

    var expectedCompatibility = TankArenaCompatibility.current(map: .riverValley)
    var onCompatibilityFailure: (() -> Void)?

    var isHost: Bool { role == .host }

    var localPlayerIndex: Int? {
        playerIndexByGamePlayerID[localGamePlayerID]
    }

    // MARK: - Callbacks

    private(set) var latestReceivedFullSnapshot: TankArenaSnapshot?
    var onMatchPlayerDisconnected: ((_ gamePlayerID: String, _ playerIndex: Int?) -> Void)?

    var onInputReceived: ((_ message: TankArenaInputMessage) -> Void)?
    var onDynamicSnapshotReceived: ((_ snapshot: TankArenaDynamicSnapshot) -> Void)?
    var onFullSnapshotReceived: ((_ snapshot: TankArenaSnapshot) -> Void)?
    var onStartMatchReceived: ((_ message: TankArenaStartMatchMessage) -> Void)?
    var onLobbyUpdateReceived: ((_ message: TankArenaLobbyUpdateMessage) -> Void)?
    var onLobbyReadyReceived: ((_ message: TankArenaLobbyReadyMessage) -> Void)?
    var onPlayerEventReceived: ((_ message: TankArenaPlayerEventMessage) -> Void)?
    var onPlayerDisconnected: ((_ gamePlayerID: String, _ playerIndex: Int?) -> Void)?

    // MARK: - Init

    init(match: GKMatch) {
        self.match = match
        self.localGamePlayerID = GKLocalPlayer.local.gamePlayerID
        self.role = .client

        super.init()
        match.delegate = self
        controlDelivery.onStatus = { [weak self] key, status in
            guard let self else { return }
            switch status {
            case .sending(let attempt):
                failedControlKeys.remove(key)
                if attempt > 1 { retryingControlKeys.insert(key) } else { retryingControlKeys.remove(key) }
            case .failed: failedControlKeys.insert(key); retryingControlKeys.remove(key)
            case .delivered: failedControlKeys.remove(key); retryingControlKeys.remove(key)
            }
            controlSendFailed = !failedControlKeys.isEmpty
            transportNotice = controlSendFailed ? "A lobby message could not be sent. Check your connection and retry." :
                (retryingControlKeys.isEmpty ? nil : "Retrying connection…")
        }
        assignPlayers()
        refreshRole()
    }

    // MARK: - Player Assignment

    private func assignPlayers() {
        let connectedIDs = Set(match.players.map(\.gamePlayerID) + [localGamePlayerID])
        var nextPlayerIndexByGamePlayerID: [String: Int] = [:]
        var usedIndices: Set<Int> = []

        for (gamePlayerID, index) in playerIndexByGamePlayerID
            .filter({ connectedIDs.contains($0.key) })
            .sorted(by: { $0.value < $1.value })
        {
            guard (Self.minPlayerIndex ... Self.maxPlayerIndex).contains(index) else {
                continue
            }
            guard !nextPlayerIndexByGamePlayerID.values.contains(index) else {
                continue
            }
            nextPlayerIndexByGamePlayerID[gamePlayerID] = index
            usedIndices.insert(index)
        }

        let remaining = connectedIDs.filter { nextPlayerIndexByGamePlayerID[$0] == nil }.sorted()
        var cursor = Self.minPlayerIndex
        for gamePlayerID in remaining {
            while usedIndices.contains(cursor) {
                cursor += 1
            }
            guard cursor <= Self.maxPlayerIndex else { break }
            nextPlayerIndexByGamePlayerID[gamePlayerID] = cursor
            usedIndices.insert(cursor)
            cursor += 1
        }

        playerIndexByGamePlayerID = nextPlayerIndexByGamePlayerID
        refreshRole()
    }

    private func refreshRole() {
        role = hostGamePlayerID == localGamePlayerID ? .host : .client
        refreshIngressPolicy()
    }

    private func refreshIngressPolicy() {
        ingress.update(.init(
            peers: Set(playerIndexByGamePlayerID.keys.filter {
                $0 != localGamePlayerID && isConnectedPlayer($0)
            }), hostID: hostGamePlayerID, isHost: isHost, matchID: activeMatchID))
    }

    // MARK: - Send Methods

    func sendInput(_ message: TankArenaInputMessage) {
        guard !isHost else { return }
        guard let localPlayerIndex = playerIndexByGamePlayerID[localGamePlayerID] else { return }
        var sanitized = sanitizeInputMessage(message)
        sanitized.playerIndex = localPlayerIndex
        guard let data = TankArenaMessageSerializer.encode(sanitized, type: .input, matchID: activeMatchID ?? 0) else { return }
        sendToHost(data, mode: .unreliable)
    }

    func sendDynamicSnapshot(_ snapshot: TankArenaDynamicSnapshot, to player: GKPlayer) {
        guard isHost else { return }
        guard let snapshot = sanitizeDynamicSnapshot(snapshot) else { return }
        guard let data = TankArenaMessageSerializer.encode(snapshot, type: .dynamicState, matchID: activeMatchID ?? 0) else { return }
        send(data, to: [player], mode: .unreliable)
    }

    func sendFullSnapshot(_ snapshot: TankArenaSnapshot, to player: GKPlayer) {
        guard isHost else { return }
        guard let snapshot = sanitizeFullSnapshot(snapshot) else { return }
        guard let data = TankArenaMessageSerializer.encode(snapshot, type: .fullSnapshot, matchID: activeMatchID ?? 0) else { return }
        send(data, to: [player], mode: .reliable)
    }

    func sendFullSnapshotToAll(_ snapshot: TankArenaSnapshot) {
        guard isHost else { return }
        guard let snapshot = sanitizeFullSnapshot(snapshot) else { return }
        guard let data = TankArenaMessageSerializer.encode(snapshot, type: .fullSnapshot, matchID: activeMatchID ?? 0) else { return }
        sendToAll(data, mode: .reliable)
    }

    /// Capture every recipient's restricted full result before starting any sends.
    func sendTerminalResults(_ snapshots: [String: TankArenaSnapshot], completed: @escaping () -> Void) {
        guard isHost, let activeMatchID, let tick = snapshots.values.first?.tick else {
            completed(); return
        }
        let packets = snapshots.mapValues { snapshot in
            sanitizeFullSnapshot(snapshot).flatMap {
                TankArenaMessageSerializer.encode($0, type: .terminalResult, matchID: activeMatchID)
            }
        }
        terminalDelivery.begin(tick: tick, peers: Set(snapshots.keys), send: { [weak self] id in
            guard let self, let player = remotePlayer(forGamePlayerID: id),
                  let packet = packets[id] ?? nil else { throw CocoaError(.fileNoSuchFile) }
            try match.send(packet, to: [player], dataMode: .reliable)
        }, completion: { [weak self] missing in
            if !missing.isEmpty {
                self?.transportNotice = "Some players did not confirm the final result. Check the connection before a rematch."
            }
            completed()
        })
    }

    private func prepareForMatch(seed: UInt64) {
        terminalDelivery.reset()
        controlDelivery.cancel(key: "terminal-ack")
        activeMatchID = seed
        refreshIngressPolicy()
        lastHandledInputTickByPlayerIndex.removeAll()
        lastHandledDynamicSnapshotTickByPlayerIndex.removeAll()
        lastHandledFullSnapshotTickByPlayerIndex.removeAll()
        lastHandledSnapshotTick = -1
        latestReceivedFullSnapshot = nil
        recentInputMessageTimesByPlayerIndex.removeAll()
        recentDynamicSnapshotTimesByPlayerIndex.removeAll()
    }

    func sendStartMatch(_ message: TankArenaStartMatchMessage, delivered: @escaping () -> Void = {}) {
        guard isHost else { return }
        guard let message = sanitizeStartMatchMessage(message, senderGamePlayerID: localGamePlayerID) else { return }
        guard let data = TankArenaMessageSerializer.encode(message, type: .startMatch) else { return }
        controlDelivery.submit(key: "start", send: { [weak self] in
            guard let self else { throw CocoaError(.userCancelled) }
            try match.sendData(toAllPlayers: data, with: .reliable)
        }, delivered: { [weak self] in self?.prepareForMatch(seed: message.randomSeed); delivered() })
    }

    func sendLobbyUpdate(_ message: TankArenaLobbyUpdateMessage) {
        guard isHost else { return }
        guard let message = sanitizeLobbyUpdateMessage(message, senderGamePlayerID: localGamePlayerID) else { return }
        guard let data = TankArenaMessageSerializer.encode(message, type: .lobbyUpdate) else { return }
        controlDelivery.submit(key: "lobby", send: { [weak self] in
            guard let self else { throw CocoaError(.userCancelled) }
            try match.sendData(toAllPlayers: data, with: .reliable)
        })
    }

    func sendLobbyReady(_ message: TankArenaLobbyReadyMessage) {
        guard !isHost else { return }
        guard let message = sanitizeLobbyReadyMessage(message, senderGamePlayerID: localGamePlayerID) else { return }
        guard let data = TankArenaMessageSerializer.encode(message, type: .lobbyReady) else { return }
        controlDelivery.submit(key: "ready", send: { [weak self] in
            guard let self, let host = match.players.first(where: { $0.gamePlayerID == hostGamePlayerID }) else { throw CocoaError(.fileNoSuchFile) }
            try match.send(data, to: [host], dataMode: .reliable)
        })
    }

    func sendPlayerEvent(_ message: TankArenaPlayerEventMessage) {
        guard isHost else { return }
        guard Self.isValidPlayerIndex(message.playerIndex) else { return }
        guard let data = TankArenaMessageSerializer.encode(message, type: .playerEvent, matchID: activeMatchID ?? 0) else { return }
        sendToAll(data, mode: .reliable)
    }

    func disconnect() {
        terminalDelivery.reset()
        controlDelivery.cancel()
        ingress.update(.init())
        match.disconnect()
    }

    // MARK: - Transport

    private func sendToAll(_ data: Data, mode: GKMatch.SendDataMode) {
        do {
            try match.sendData(toAllPlayers: data, with: mode)
        } catch {
            transportNotice = "Connection interrupted. Trying the next update…"
        }
    }

    private func send(_ data: Data, to players: [GKPlayer], mode: GKMatch.SendDataMode) {
        do {
            try match.send(data, to: players, dataMode: mode)
            if !controlSendFailed { transportNotice = nil }
        } catch {
            transportNotice = "Connection interrupted. Trying the next update…"
        }
    }

    private func sendToHost(_ data: Data, mode: GKMatch.SendDataMode) {
        let hostID = hostGamePlayerID

        if hostID == localGamePlayerID {
            // We are the host — process locally
            handleReceived(data: data, fromGamePlayerID: localGamePlayerID)
            return
        }

        guard let hostPlayer = match.players.first(where: { $0.gamePlayerID == hostID }) else { return }
        send(data, to: [hostPlayer], mode: mode)
    }

    // MARK: - GKMatchDelegate

    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        let gamePlayerID = player.gamePlayerID
        ingress.enqueue(data: data, from: gamePlayerID) { ticket in
            Task { @MainActor in
                defer { self.ingress.finish(ticket) }
                guard self.ingress.isCurrent(ticket) else { return }
                self.handleReceived(data: data, fromGamePlayerID: gamePlayerID)
            }
        }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        let gamePlayerID = player.gamePlayerID
        Task { @MainActor in
            let previousIndex = self.playerIndexByGamePlayerID[gamePlayerID]
            let previousRole = self.role
            self.assignPlayers()

            defer { self.refreshIngressPolicy() }
            switch state {
            case .disconnected:
                let playerIndex = previousIndex
                if let playerIndex {
                    self.disconnectedPlayerIndices.insert(playerIndex)
                    self.lastHandledInputTickByPlayerIndex.removeValue(forKey: playerIndex)
                    self.lastHandledDynamicSnapshotTickByPlayerIndex.removeValue(forKey: playerIndex)
                    self.lastHandledFullSnapshotTickByPlayerIndex.removeValue(forKey: playerIndex)
                    self.recentInputMessageTimesByPlayerIndex.removeValue(forKey: playerIndex)
                    self.recentDynamicSnapshotTimesByPlayerIndex.removeValue(forKey: playerIndex)
                    self.recentLobbyControlMessageTimesByPlayerIndex.removeValue(forKey: playerIndex)
                }
                self.onPlayerDisconnected?(gamePlayerID, playerIndex)
                self.onMatchPlayerDisconnected?(gamePlayerID, playerIndex)
            case .connected:
                let playerIndex = self.playerIndexByGamePlayerID[gamePlayerID]
                if let playerIndex {
                    self.disconnectedPlayerIndices.remove(playerIndex)
                }
                if previousRole != self.role {
                    NSLog("TankArenaNetworkSession: role changed to \(self.role == .host ? "host" : "client")")
                }
            default:
                break
            }
        }
    }

    // MARK: - Message Handling

    private func handleReceived(data: Data, fromGamePlayerID gamePlayerID: String) {
        guard isConnectedPlayer(gamePlayerID) else { return }
        guard let header = TankArenaMessageSerializer.inspect(data: data),
              TankArenaIngress.Policy(peers: [gamePlayerID], hostID: hostGamePlayerID,
                  isHost: isHost, matchID: activeMatchID).allows(header, from: gamePlayerID)
        else { return }
        guard let decoded = TankArenaMessageSerializer.decode(data: data) else { return }
        if [.input, .dynamicState, .fullSnapshot, .playerEvent, .terminalResult, .terminalAcknowledgment].contains(decoded.type) {
            guard let activeMatchID, decoded.matchID == activeMatchID else { return }
        }
        guard isConnectedPlayer(gamePlayerID) else { return }
        guard let senderPlayerIndex = playerIndexByGamePlayerID[gamePlayerID] else { return }
        guard Self.isValidPlayerIndex(senderPlayerIndex) else { return }
        let receivedAt = currentMessageTime()

        let senderIsHost = isHostMessage(gamePlayerID)

        switch decoded.type {
        case .terminalAcknowledgment:
            guard isHost, !senderIsHost,
                  let acknowledgment = TankArenaMessageSerializer.decodePayload(
                    TankArenaTerminalAcknowledgment.self, from: decoded.payload) else { return }
            terminalDelivery.acknowledge(tick: acknowledgment.tick, peer: gamePlayerID)

        case .terminalResult:
            guard !isHost, senderIsHost,
                  let raw = TankArenaMessageSerializer.decodePayload(TankArenaSnapshot.self, from: decoded.payload),
                  let snapshot = sanitizeFullSnapshot(raw), snapshot.winnerPlayerIndex != nil,
                  snapshot.tick >= lastHandledSnapshotTick, snapshot.tick <= 1_000_000,
                  let acknowledgment = TankArenaMessageSerializer.encode(
                    TankArenaTerminalAcknowledgment(tick: snapshot.tick), type: .terminalAcknowledgment,
                    matchID: decoded.matchID) else { return }
            terminalDelivery.receive(tick: snapshot.tick, acknowledge: { [self] in
                controlDelivery.submit(key: "terminal-ack", send: { [weak self] in
                    guard let self, let host = remotePlayer(forGamePlayerID: gamePlayerID) else {
                        throw CocoaError(.fileNoSuchFile)
                    }
                    try match.send(acknowledgment, to: [host], dataMode: .reliable)
                })
            }, apply: { [self] in
                lastHandledSnapshotTick = snapshot.tick
                latestReceivedFullSnapshot = snapshot
                onFullSnapshotReceived?(snapshot)
            })

        case .input:
            guard isHost else { return }
            guard shouldAcceptMessage(
                now: receivedAt,
                from: senderPlayerIndex,
                limit: Self.maxInputMessagesPerSecond,
                storage: &recentInputMessageTimesByPlayerIndex
            ) else { return }
            guard let message = TankArenaMessageSerializer.decodePayload(
                TankArenaInputMessage.self, from: decoded.payload
            ) else { return }
            guard message.playerIndex == senderPlayerIndex else { return }
            guard message.tick >= 0 else { return }
            guard Self.isValidPlayerIndex(message.playerIndex) else { return }
            guard (message.actions?.count ?? 0) <= TankArenaAction.capacity else { return }
            if let observed = message.observedTick {
                // A client may resume many ticks later. The active driver checks
                // freshness against the host clock, even on the first packet.
                guard (0...1_000_000).contains(observed), (0...1_000_000).contains(message.tick),
                      let life = message.life, (0...1_000_000).contains(life) else { return }
            } else if let lastTick = lastHandledInputTickByPlayerIndex[message.playerIndex] {
                let tickDelta = message.tick - lastTick
                guard tickDelta >= -Self.maxSnapshotTickDelta && tickDelta <= Self.maxSnapshotFutureTickDelta else { return }
            } else {
                guard message.tick >= 0 && message.tick <= Self.maxInitialInputTick + Self.maxSnapshotFutureTickDelta else {
                    return
                }
            }
            onInputReceived?(sanitizeInputMessage(message))
            lastHandledInputTickByPlayerIndex[message.playerIndex] = message.tick

        case .dynamicState:
            guard !isHost else { return }
            guard senderIsHost else { return }
            guard shouldAcceptMessage(
                now: receivedAt,
                from: senderPlayerIndex,
                limit: Self.maxDynamicSnapshotMessagesPerSecond,
                storage: &recentDynamicSnapshotTimesByPlayerIndex
            ) else { return }
            guard let snapshot = TankArenaMessageSerializer.decodePayload(
                TankArenaDynamicSnapshot.self, from: decoded.payload
            ) else { return }
            guard Self.isValidTick(snapshot.tick) else { return }
            guard let snapshot = sanitizeDynamicSnapshot(snapshot) else { return }
            if let lastTick = lastHandledDynamicSnapshotTickByPlayerIndex[senderPlayerIndex] {
                let tickDelta = snapshot.tick - lastTick
                guard tickDelta >= -Self.maxSnapshotTickDelta && tickDelta <= Self.maxSnapshotFutureTickDelta else { return }
            } else if snapshot.tick > Self.maxSnapshotFutureTickDelta {
                return
            }
            guard snapshot.tick >= lastHandledSnapshotTick - Self.maxSnapshotTickDelta else { return }
            if snapshot.tick >= lastHandledSnapshotTick {
                lastHandledSnapshotTick = snapshot.tick
            }
            lastHandledDynamicSnapshotTickByPlayerIndex[senderPlayerIndex] = snapshot.tick
            onDynamicSnapshotReceived?(snapshot)

        case .fullSnapshot:
            guard !isHost else { return }
            guard senderIsHost else { return }
            guard shouldAcceptMessage(
                now: receivedAt,
                from: senderPlayerIndex,
                limit: Self.maxLobbyControlMessagesPerSecond,
                storage: &recentLobbyControlMessageTimesByPlayerIndex
            ) else { return }
            guard let snapshot = TankArenaMessageSerializer.decodePayload(
                TankArenaSnapshot.self, from: decoded.payload
            ) else { return }
            guard Self.isValidTick(snapshot.tick) else { return }
            guard let snapshot = sanitizeFullSnapshot(snapshot) else { return }
            // Reliable full snapshots are also recovery points after packet loss or a stalled app.
            guard snapshot.tick >= lastHandledSnapshotTick, snapshot.tick <= 1_000_000 else { return }
            lastHandledDynamicSnapshotTickByPlayerIndex[senderPlayerIndex] = snapshot.tick
            latestReceivedFullSnapshot = snapshot
            onFullSnapshotReceived?(snapshot)
            lastHandledFullSnapshotTickByPlayerIndex[senderPlayerIndex] = snapshot.tick
            lastHandledSnapshotTick = max(lastHandledSnapshotTick, snapshot.tick)

        case .lobbyUpdate:
            guard !isHost else { return }
            guard senderIsHost else { return }
            guard shouldAcceptMessage(
                now: receivedAt,
                from: senderPlayerIndex,
                limit: Self.maxLobbyControlMessagesPerSecond,
                storage: &recentLobbyControlMessageTimesByPlayerIndex
            ) else { return }
            guard let message = TankArenaMessageSerializer.decodePayload(
                TankArenaLobbyUpdateMessage.self, from: decoded.payload
            ) else { return }
            guard let sanitizedMessage = sanitizeLobbyUpdateMessage(message, senderGamePlayerID: gamePlayerID) else {
                return
            }
            onLobbyUpdateReceived?(sanitizedMessage)

        case .lobbyReady:
            guard isHost else { return }
            guard !senderIsHost else { return }
            guard shouldAcceptMessage(
                now: receivedAt,
                from: senderPlayerIndex,
                limit: Self.maxLobbyControlMessagesPerSecond,
                storage: &recentLobbyControlMessageTimesByPlayerIndex
            ) else { return }
            guard let message = TankArenaMessageSerializer.decodePayload(
                TankArenaLobbyReadyMessage.self, from: decoded.payload
            ) else { return }
            guard let sanitizedMessage = sanitizeLobbyReadyMessage(message, senderGamePlayerID: gamePlayerID) else { return }
            onLobbyReadyReceived?(sanitizedMessage)

        case .startMatch:
            guard !isHost else { return }
            guard senderIsHost else { return }
            guard shouldAcceptMessage(
                now: receivedAt,
                from: senderPlayerIndex,
                limit: Self.maxLobbyControlMessagesPerSecond,
                storage: &recentLobbyControlMessageTimesByPlayerIndex
            ) else { return }
            guard let message = TankArenaMessageSerializer.decodePayload(
                TankArenaStartMatchMessage.self, from: decoded.payload
            ) else { return }
            guard let sanitizedMessage = sanitizeStartMatchMessage(message, senderGamePlayerID: gamePlayerID) else {
                return
            }
            guard expectedCompatibility.accepts(sanitizedMessage.compatibility) else { onCompatibilityFailure?(); return }
            guard activeMatchID != sanitizedMessage.randomSeed else { return }
            prepareForMatch(seed: sanitizedMessage.randomSeed)
            onStartMatchReceived?(sanitizedMessage)

        case .playerEvent:
            guard !isHost else { return }
            guard senderIsHost else { return }
            guard shouldAcceptMessage(
                now: receivedAt,
                from: senderPlayerIndex,
                limit: Self.maxLobbyControlMessagesPerSecond,
                storage: &recentLobbyControlMessageTimesByPlayerIndex
            ) else { return }
            guard let message = TankArenaMessageSerializer.decodePayload(
                TankArenaPlayerEventMessage.self, from: decoded.payload
            ) else { return }
            guard Self.isValidPlayerIndex(message.playerIndex) else { return }
            onPlayerEventReceived?(message)
        }
    }

    // MARK: - Helpers

    func remotePlayer(forGamePlayerID gamePlayerID: String) -> GKPlayer? {
        match.players.first { $0.gamePlayerID == gamePlayerID }
    }

    private static func isValidPlayerIndex(_ index: Int) -> Bool {
        (minPlayerIndex ... maxPlayerIndex).contains(index)
    }

    private static func isValidTick(_ tick: Int) -> Bool {
        tick >= 0
    }

    private func isConnectedPlayer(_ gamePlayerID: String) -> Bool {
        if gamePlayerID == localGamePlayerID {
            return true
        }

        guard match.players.contains(where: { $0.gamePlayerID == gamePlayerID }) else {
            return false
        }
        guard let senderPlayerIndex = playerIndexByGamePlayerID[gamePlayerID] else {
            return false
        }
        guard !disconnectedPlayerIndices.contains(senderPlayerIndex) else {
            return false
        }

        return true
    }

    private func sanitizeFullSnapshot(_ snapshot: TankArenaSnapshot) -> TankArenaSnapshot? {
        guard let dimensions = TankArenaNetworkLimits.dimensions(snapshot.arenaSize) else { return nil }
        let (width, height) = dimensions

        let terrainCount = width.multipliedReportingOverflow(by: height)
        guard !terrainCount.overflow, terrainCount.partialValue > 0 else { return nil }
        let terrainTileCount = terrainCount.partialValue
        guard terrainTileCount <= Self.maxVisibleTileIndexCount, snapshot.terrain.count == terrainTileCount else { return nil }

        return TankArenaSnapshot(
            tick: snapshot.tick,
            elapsedSeconds: sanitizedElapsedSeconds(snapshot.elapsedSeconds, snapshot.tick),
            matchTimerSeconds: snapshot.matchTimerSeconds,
            stateChecksum: snapshot.stateChecksum,
            randomState: snapshot.randomState,
            arenaSize: snapshot.arenaSize,
            terrain: snapshot.terrain,
            visibleTileIndicesByPlayer: sanitizeVisibleTileIndices(snapshot.visibleTileIndicesByPlayer, maxTileIndex: terrainTileCount),
            players: sanitizePlayers(snapshot.players),
            tanks: sanitizeTankStates(snapshot.tanks),
            projectiles: sanitizeProjectiles(snapshot.projectiles),
            impacts: sanitizeImpacts(snapshot.impacts),
            pickups: sanitizePickups(snapshot.pickups),
            mines: sanitizeMines(snapshot.mines),
            winnerPlayerIndex: sanitizeWinner(snapshot.winnerPlayerIndex),
            lastKnownEnemyPositions: sanitizeGhostPositions(snapshot.lastKnownEnemyPositions),
            damageEvents: sanitizeDamageEvents(snapshot.damageEvents, tick: snapshot.tick),
            smokeClouds: sanitizeSmokeClouds(snapshot.smokeClouds),
            radarPings: sanitizeRadarPings(snapshot.radarPings),
            artilleryStrikes: sanitizeArtilleryStrikes(snapshot.artilleryStrikes),
            pillboxes: sanitizePillboxes(snapshot.pillboxes),
            reloadProgressByPlayerIndex: sanitizeReloadProgress(snapshot.reloadProgressByPlayerIndex),
            scores: sanitizeScores(snapshot.scores),
            audibleEngines: sanitizeEngineSounds(snapshot.audibleEngines),
            actionReceipts: TankArenaActionReceipt.validated(snapshot.actionReceipts, through: snapshot.tick),
            combatCues: TankArenaCombatCue.validated(snapshot.combatCues, through: snapshot.tick,
                for: snapshot.tanks.first { $0.playerIndex == localPlayerIndex })
        )
    }

    private func sanitizeDynamicSnapshot(_ snapshot: TankArenaDynamicSnapshot) -> TankArenaDynamicSnapshot? {
        return TankArenaDynamicSnapshot(
            tick: snapshot.tick,
            elapsedSeconds: sanitizedElapsedSeconds(snapshot.elapsedSeconds, snapshot.tick),
            stateChecksum: snapshot.stateChecksum,
            randomState: snapshot.randomState,
            tanks: sanitizeTankStates(snapshot.tanks),
            projectiles: sanitizeProjectiles(snapshot.projectiles),
            impacts: sanitizeImpacts(snapshot.impacts),
            pickups: sanitizePickups(snapshot.pickups),
            mines: sanitizeMines(snapshot.mines),
            winnerPlayerIndex: sanitizeWinner(snapshot.winnerPlayerIndex),
            lastKnownEnemyPositions: sanitizeGhostPositions(snapshot.lastKnownEnemyPositions),
            damageEvents: sanitizeDamageEvents(snapshot.damageEvents, tick: snapshot.tick),
            smokeClouds: sanitizeSmokeClouds(snapshot.smokeClouds),
            radarPings: sanitizeRadarPings(snapshot.radarPings),
            artilleryStrikes: sanitizeArtilleryStrikes(snapshot.artilleryStrikes),
            pillboxes: sanitizePillboxes(snapshot.pillboxes),
            reloadProgressByPlayerIndex: sanitizeReloadProgress(snapshot.reloadProgressByPlayerIndex),
            visibleTileIndices: sanitizeVisibleTileIndices(snapshot.visibleTileIndices, maxTileIndex: Self.maxVisibleTileIndexCount),
            terrainChanges: sanitizeTerrainChanges(snapshot.terrainChanges, maxTileIndex: Self.maxVisibleTileIndexCount),
            scores: sanitizeScores(snapshot.scores),
            audibleEngines: sanitizeEngineSounds(snapshot.audibleEngines),
            actionReceipts: TankArenaActionReceipt.validated(snapshot.actionReceipts, through: snapshot.tick),
            combatCues: TankArenaCombatCue.validated(snapshot.combatCues, through: snapshot.tick,
                for: snapshot.tanks.first { $0.playerIndex == localPlayerIndex })
        )
    }

    private func sanitizeEngineSounds(_ sounds: [TankArenaEngineSound]?) -> [TankArenaEngineSound] {
        var seen = Set<Int>()
        return (sounds ?? []).prefix(8).compactMap { sound in
            guard (0..<8).contains(sound.bearing), sound.intensity.isFinite, sound.load.isFinite,
                  seen.insert(sound.bearing).inserted else { return nil }
            return .init(bearing: sound.bearing, intensity: min(1, max(0, sound.intensity)),
                         load: min(1, max(0, sound.load)))
        }
    }

    private func sanitizeScores(_ scores: [TankArenaScore]) -> [TankArenaScore] {
        var seen = Set<Int>()
        return scores.prefix(4).compactMap { score in
            guard Self.isValidPlayerIndex(score.playerIndex), seen.insert(score.playerIndex).inserted else { return nil }
            return TankArenaScore(playerIndex: score.playerIndex, kills: max(0, score.kills), deaths: max(0, score.deaths),
                                  defenses: score.defenses.map { min(100_000, max(0, $0)) })
        }
    }

    private func sanitizePlayers(_ players: [Int: TankArenaPlayerKind]) -> [Int: TankArenaPlayerKind] {
        var sanitized: [Int: TankArenaPlayerKind] = [:]
        for (playerIndex, playerKind) in players where Self.isValidPlayerIndex(playerIndex) {
            sanitized[playerIndex] = playerKind
        }
        return sanitized
    }

    private func sanitizeVisibleTileIndices(_ visibleTileIndicesByPlayer: [Int: [Int]], maxTileIndex: Int)
        -> [Int: [Int]] {
        var sanitized: [Int: [Int]] = [:]
        for (playerIndex, visibleTileIndices) in visibleTileIndicesByPlayer where Self.isValidPlayerIndex(playerIndex) {
            sanitized[playerIndex] = sanitizeVisibleTileIndices(visibleTileIndices, maxTileIndex: maxTileIndex)
        }
        return sanitized
    }

    private func sanitizeVisibleTileIndices(_ visibleTileIndices: [Int], maxTileIndex: Int) -> [Int] {
        guard maxTileIndex > 0 else { return [] }

        var seen: Set<Int> = []
        var sanitized: [Int] = []
        sanitized.reserveCapacity(min(visibleTileIndices.count, Self.maxVisibleTileIndexCount))

        for idx in visibleTileIndices.prefix(Self.maxVisibleTileIndexCount) {
            guard idx >= 0, idx < maxTileIndex else { continue }
            if seen.insert(idx).inserted {
                sanitized.append(idx)
            }
        }

        return sanitized
    }

    private func sanitizeTerrainChanges(_ changes: [TankArenaTileChange], maxTileIndex: Int) -> [TankArenaTileChange] {
        guard maxTileIndex > 0 else { return [] }

        var latestByIndex: [Int: TankArenaTileType] = [:]
        latestByIndex.reserveCapacity(min(changes.count, Self.maxTerrainChangeCount))

        for change in changes.prefix(Self.maxTerrainChangeCount) {
            guard change.tileIndex >= 0, change.tileIndex < maxTileIndex else { continue }
            latestByIndex[change.tileIndex] = change.tileType
        }

        return latestByIndex
            .map { TankArenaTileChange(tileIndex: $0.key, tileType: $0.value) }
            .sorted { $0.tileIndex < $1.tileIndex }
    }

    private func sanitizeTankStates(_ tankStates: [TankArenaTankState]) -> [TankArenaTankState] {
        var seenIDs: Set<Int> = []
        var seenPlayerIndices: Set<Int> = []
        var sanitized: [TankArenaTankState] = []
        sanitized.reserveCapacity(min(tankStates.count, Self.maxTankStateCount))

        for tank in tankStates.prefix(Self.maxTankStateCount) {
            guard tank.id >= 0 else { continue }
            guard Self.isValidPlayerIndex(tank.playerIndex) else { continue }
            guard seenIDs.insert(tank.id).inserted else { continue }
            guard seenPlayerIndices.insert(tank.playerIndex).inserted else { continue }

            var clean = tank
            clean.position = sanitizedVector(clean.position)
            clean.bodyAngle = clean.bodyAngle.isFinite ? clean.bodyAngle : 0
            clean.turretAngle = clean.turretAngle.isFinite ? clean.turretAngle : 0
            if let shot = clean.discharge,
               !(0...1_000_000).contains(shot.tick) || !shot.angle.isFinite || !(0...Double.pi).contains(shot.aimError) {
                clean.discharge = nil
            }
            clean.health = max(0, clean.health)
            clean.maxHealth = max(1, clean.maxHealth)
            clean.health = min(clean.health, clean.maxHealth)
            clean.kills = max(0, clean.kills)
            clean.deaths = max(0, clean.deaths)
            clean.reloadTicksRemaining = max(0, clean.reloadTicksRemaining)
            clean.respawnTicksRemaining = max(0, clean.respawnTicksRemaining)
            clean.invulnerabilityTicksRemaining = max(0, clean.invulnerabilityTicksRemaining)
            clean.speedBoostTicksRemaining = max(0, clean.speedBoostTicksRemaining)
            clean.attackBoostTicksRemaining = max(0, clean.attackBoostTicksRemaining)
            clean.currentSpeed = clean.currentSpeed.isFinite ? max(-3.0, min(3.0, clean.currentSpeed)) : 0
            clean.abilityChargeTicksRemaining = max(0, clean.abilityChargeTicksRemaining)
            clean.abilityCooldownTicksRemaining = max(0, clean.abilityCooldownTicksRemaining)
            clean.minesRemaining = TankArenaNetworkLimits.mineInventory(clean.minesRemaining, carryCap: Incursion2Battlefield.config.killRewards.mineCarryCap)
            clean.mineCooldownTicksRemaining = max(0, clean.mineCooldownTicksRemaining)
            clean.leftTrackDirection = max(-1, min(1, clean.leftTrackDirection))
            clean.rightTrackDirection = max(-1, min(1, clean.rightTrackDirection))
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.playerIndex < $1.playerIndex }
    }

    private func sanitizeProjectiles(_ projectiles: [TankArenaProjectileState]) -> [TankArenaProjectileState] {
        var seenIDs: Set<Int> = []
        var sanitized: [TankArenaProjectileState] = []
        sanitized.reserveCapacity(min(projectiles.count, Self.maxProjectileCount))

        for projectile in projectiles.prefix(Self.maxProjectileCount) {
            guard projectile.id >= 0 else { continue }
            guard projectile.ownerPlayerIndex == 0 || Self.isValidPlayerIndex(projectile.ownerPlayerIndex) else { continue }
            guard seenIDs.insert(projectile.id).inserted else { continue }

            var clean = projectile
            clean.position = sanitizedVector(clean.position)
            clean.velocity = sanitizedVector(clean.velocity)
            clean.damage = max(0, clean.damage)
            clean.lifeTicksRemaining = max(0, clean.lifeTicksRemaining)
            clean.bouncesRemaining = max(0, clean.bouncesRemaining)
            clean.distanceTravelled = clean.distanceTravelled.flatMap { $0.isFinite ? max(0, $0) : nil }
            // Muzzle traversal is local to the authoritative firing tick.
            clean.muzzleTravelRemaining = nil
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.id < $1.id }
    }

    private func sanitizePillboxes(_ pillboxes: [TankArenaPillboxState]) -> [TankArenaPillboxState] {
        var seenIDs: Set<Int> = []
        var sanitized: [TankArenaPillboxState] = []
        sanitized.reserveCapacity(min(pillboxes.count, Self.maxPillboxCount))

        for pillbox in pillboxes.prefix(Self.maxPillboxCount) {
            guard pillbox.id >= 0 else { continue }
            guard seenIDs.insert(pillbox.id).inserted else { continue }
            guard pillbox.ownerPlayerIndex == 0 || Self.isValidPlayerIndex(pillbox.ownerPlayerIndex) else { continue }

            var clean = pillbox
            if let defense = clean.defense,
               clean.ownerPlayerIndex == 0 || !(1...108_000).contains(defense.requiredTicks)
                || defense.ticks < 0 || defense.ticks > defense.requiredTicks {
                clean.defense = nil
            }
            clean.position = sanitizedVector(clean.position)
            clean.turretAngle = clean.turretAngle.isFinite ? clean.turretAngle : 0
            clean.health = max(0, clean.health)
            clean.maxHealth = max(1, clean.maxHealth)
            clean.health = min(clean.health, clean.maxHealth)
            clean.reloadTicksRemaining = max(0, clean.reloadTicksRemaining)
            clean.respawnTicksRemaining = max(0, clean.respawnTicksRemaining)
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.id < $1.id }
    }

    private func sanitizeImpacts(_ impacts: [TankArenaImpactState]) -> [TankArenaImpactState] {
        var seenIDs: Set<Int> = []
        var sanitized: [TankArenaImpactState] = []
        sanitized.reserveCapacity(min(impacts.count, Self.maxImpactCount))

        for impact in impacts.prefix(Self.maxImpactCount) {
            guard impact.id >= 0 else { continue }
            guard seenIDs.insert(impact.id).inserted else { continue }

            var clean = impact
            clean.position = sanitizedVector(clean.position)
            clean.lifeTicksRemaining = max(0, clean.lifeTicksRemaining)
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.id < $1.id }
    }

    private func sanitizePickups(_ pickups: [TankArenaPickupState]) -> [TankArenaPickupState] {
        var seenIDs: Set<Int> = []
        var sanitized: [TankArenaPickupState] = []
        sanitized.reserveCapacity(min(pickups.count, Self.maxPickupCount))

        for pickup in pickups.prefix(Self.maxPickupCount) {
            guard pickup.id >= 0 else { continue }
            guard seenIDs.insert(pickup.id).inserted else { continue }

            var clean = pickup
            clean.position = sanitizedVector(clean.position)
            clean.respawnTicksRemaining = max(0, clean.respawnTicksRemaining)
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.id < $1.id }
    }

    private func sanitizeMines(_ mines: [TankArenaMineState]) -> [TankArenaMineState] {
        var seenIDs: Set<Int> = []
        var sanitized: [TankArenaMineState] = []
        sanitized.reserveCapacity(min(mines.count, Self.maxMineCount))

        for mine in mines.prefix(Self.maxMineCount) {
            guard mine.id >= 0 else { continue }
            guard Self.isValidPlayerIndex(mine.ownerPlayerIndex) else { continue }
            guard seenIDs.insert(mine.id).inserted else { continue }

            var clean = mine
            clean.position = sanitizedVector(clean.position)
            clean.armTicksRemaining = max(0, clean.armTicksRemaining)
            clean.lifeTicksRemaining = max(0, clean.lifeTicksRemaining)
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.id < $1.id }
    }

    private func sanitizeGhostPositions(_ ghostPositions: [TankArenaGhostPosition]) -> [TankArenaGhostPosition] {
        var seenPlayerIndices: Set<Int> = []
        var sanitized: [TankArenaGhostPosition] = []
        sanitized.reserveCapacity(min(ghostPositions.count, Self.maxGhostPositionCount))

        for ghost in ghostPositions.prefix(Self.maxGhostPositionCount) {
            guard Self.isValidPlayerIndex(ghost.playerIndex) else { continue }
            guard seenPlayerIndices.insert(ghost.playerIndex).inserted else { continue }

            var clean = ghost
            clean.position = sanitizedVector(clean.position)
            clean.bodyAngle = clean.bodyAngle.isFinite ? clean.bodyAngle : 0
            clean.ageTicks = max(0, clean.ageTicks)
            sanitized.append(clean)
        }

        return sanitized
    }

    private func sanitizeDamageEvents(_ events: [TankArenaDamageEvent], tick: Int) -> [TankArenaDamageEvent] {
        var sanitized: [TankArenaDamageEvent] = []
        sanitized.reserveCapacity(min(events.count, Self.maxDamageEventCount))

        for event in events.prefix(Self.maxDamageEventCount) {
            guard Self.isValidPlayerIndex(event.targetPlayerIndex) else { continue }
            guard event.sourcePlayerIndex == 0 || Self.isValidPlayerIndex(event.sourcePlayerIndex) else { continue }

            var clean = event
            clean.sourcePosition = sanitizedVector(clean.sourcePosition)
            clean.targetPosition = sanitizedVector(clean.targetPosition)
            clean.damage = max(0, clean.damage)
            clean.tick = max(0, min(clean.tick, tick))
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.tick < $1.tick }
    }

    private func sanitizeSmokeClouds(_ smokeClouds: [TankArenaSmokeCloudState]) -> [TankArenaSmokeCloudState] {
        var seenIDs: Set<Int> = []
        var sanitized: [TankArenaSmokeCloudState] = []
        sanitized.reserveCapacity(min(smokeClouds.count, Self.maxSmokeCloudCount))

        for cloud in smokeClouds.prefix(Self.maxSmokeCloudCount) {
            guard cloud.id >= 0 else { continue }
            guard Self.isValidPlayerIndex(cloud.ownerPlayerIndex) else { continue }
            guard seenIDs.insert(cloud.id).inserted else { continue }

            var clean = cloud
            clean.position = sanitizedVector(clean.position)
            clean.radiusTiles = min(64.0, max(0.0, clean.radiusTiles.isFinite ? clean.radiusTiles : 0.0))
            clean.lifeTicksRemaining = max(0, clean.lifeTicksRemaining)
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.id < $1.id }
    }

    private func sanitizeRadarPings(_ pings: [TankArenaRadarPingState]) -> [TankArenaRadarPingState] {
        var seenIDs: Set<Int> = []
        var sanitized: [TankArenaRadarPingState] = []
        sanitized.reserveCapacity(min(pings.count, Self.maxRadarPingCount))

        for ping in pings.prefix(Self.maxRadarPingCount) {
            guard ping.id >= 0 else { continue }
            guard Self.isValidPlayerIndex(ping.ownerPlayerIndex) else { continue }
            guard seenIDs.insert(ping.id).inserted else { continue }

            var clean = ping
            clean.position = sanitizedVector(clean.position)
            clean.radiusTiles = min(64.0, max(0.0, clean.radiusTiles.isFinite ? clean.radiusTiles : 0.0))
            clean.lifeTicksRemaining = max(0, clean.lifeTicksRemaining)
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.id < $1.id }
    }

    private func sanitizeArtilleryStrikes(_ strikes: [TankArenaArtilleryStrikeState]) -> [TankArenaArtilleryStrikeState] {
        var seenIDs: Set<Int> = []
        var sanitized: [TankArenaArtilleryStrikeState] = []
        sanitized.reserveCapacity(min(strikes.count, Self.maxArtilleryStrikeCount))

        for strike in strikes.prefix(Self.maxArtilleryStrikeCount) {
            guard strike.id >= 0 else { continue }
            guard Self.isValidPlayerIndex(strike.ownerPlayerIndex) else { continue }
            guard seenIDs.insert(strike.id).inserted else { continue }

            var clean = strike
            clean.targetPosition = sanitizedVector(clean.targetPosition)
            clean.radiusTiles = min(64.0, max(0.0, clean.radiusTiles.isFinite ? clean.radiusTiles : 0.0))
            clean.delayTicksRemaining = max(0, clean.delayTicksRemaining)
            clean.damage = max(0, clean.damage)
            sanitized.append(clean)
        }

        return sanitized.sorted { $0.id < $1.id }
    }

    private func sanitizeReloadProgress(_ reloadProgress: [Int: Double]) -> [Int: Double] {
        var sanitized: [Int: Double] = [:]
        for (playerIndex, progress) in reloadProgress where Self.isValidPlayerIndex(playerIndex) {
            sanitized[playerIndex] = progress.isFinite ? max(0, min(1, progress)) : 0
        }
        return sanitized
    }

    private func sanitizeWinner(_ winner: Int?) -> Int? {
        guard let winner else { return nil }
        if winner == 0 { return 0 }
        guard Self.isValidPlayerIndex(winner) else { return nil }
        return winner
    }

    private func sanitizedElapsedSeconds(_ elapsedSeconds: Double, _ tick: Int) -> Double {
        guard elapsedSeconds.isFinite else {
            return Double(max(0, tick)) / Double(TankArenaSimulation.ticksPerSecond)
        }
        return max(0, elapsedSeconds)
    }

    private func sanitizeInputMessage(_ message: TankArenaInputMessage) -> TankArenaInputMessage {
        TankArenaInputMessage(
            playerIndex: message.playerIndex,
            input: sanitizedInputState(message.input),
            tick: message.tick,
            observedTick: message.observedTick,
            life: message.life,
            actions: message.actions?.prefix(TankArenaAction.capacity).filter(\.isValid)
        )
    }

    private func sanitizeStartMatchMessage(
        _ message: TankArenaStartMatchMessage,
        senderGamePlayerID: String
    ) -> TankArenaStartMatchMessage? {
        guard isHostMessage(senderGamePlayerID) else { return nil }
        let remoteIndices = Set(playerIndexByGamePlayerID.values)
        guard message.playerIndexByGamePlayerID.count <= Self.maxPlayerIndex else { return nil }
        guard message.classSelections.count <= Self.maxPlayerIndex else { return nil }
        guard remoteIndices.isSubset(of: Set(1 ... Self.maxPlayerIndex)) else { return nil }
        guard !message.humanPlayerIndices.isEmpty else { return nil }

        let normalizedHumanIndices = Set(
            message.humanPlayerIndices
                .filter(Self.isValidPlayerIndex)
                .filter(remoteIndices.contains)
        )
        guard !normalizedHumanIndices.isEmpty else { return nil }
        guard normalizedHumanIndices.isSubset(of: remoteIndices) else { return nil }

        for (remoteID, index) in playerIndexByGamePlayerID {
            guard let messageIndex = message.playerIndexByGamePlayerID[remoteID], messageIndex == index else {
                return nil
            }
        }

        for playerID in message.playerIndexByGamePlayerID.keys {
            if !playerIndexByGamePlayerID.keys.contains(playerID) {
                return nil
            }
        }

        let sanitizedClassSelections = message.classSelections.reduce(into: [Int: TankClass]()) { result, entry in
            let playerIndex = entry.key
            guard Self.isValidPlayerIndex(playerIndex), remoteIndices.contains(playerIndex) else { return }
            result[playerIndex] = entry.value
        }

        return TankArenaStartMatchMessage(
            randomSeed: message.randomSeed,
            humanPlayerIndices: Array(normalizedHumanIndices).sorted(),
            classSelections: sanitizedClassSelections,
            playerIndexByGamePlayerID: playerIndexByGamePlayerID, compatibility: message.compatibility,
            swapApproaches: message.swapApproaches
        )
    }

    private func sanitizeLobbyUpdateMessage(
        _ message: TankArenaLobbyUpdateMessage,
        senderGamePlayerID: String
    ) -> TankArenaLobbyUpdateMessage? {
        guard isHostMessage(senderGamePlayerID) else { return nil }
        guard !message.hostGamePlayerID.isEmpty else { return nil }
        guard message.hostGamePlayerID == hostGamePlayerID else { return nil }
        guard playerIndexByGamePlayerID.keys.contains(message.hostGamePlayerID) else { return nil }
        guard message.players.count <= Self.maxPlayerIndex else { return nil }

        var sanitizedPlayers: [TankArenaLobbyPlayer] = []
        var seenIDs: Set<String> = []
        var seenIndices: Set<Int> = []

        for player in message.players {
            guard let expectedIndex = playerIndexByGamePlayerID[player.gamePlayerID] else { continue }
            guard expectedIndex == player.playerIndex else { continue }
            guard Self.isValidPlayerIndex(expectedIndex) else { continue }
            guard seenIDs.insert(player.gamePlayerID).inserted else { continue }
            guard seenIndices.insert(expectedIndex).inserted else { continue }

            let sanitizedDisplayName = player.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sanitizedDisplayName.isEmpty else { continue }
            let normalizedDisplayName = sanitizedDisplayName.prefix(Self.maxDisplayNameCharacters)

            sanitizedPlayers.append(TankArenaLobbyPlayer(
                gamePlayerID: player.gamePlayerID,
                displayName: String(normalizedDisplayName),
                playerIndex: expectedIndex,
                selectedClass: player.selectedClass,
                isReady: player.isReady,
                isHost: player.gamePlayerID == message.hostGamePlayerID
            ))
        }

        guard !sanitizedPlayers.isEmpty else { return nil }
        guard sanitizedPlayers.contains(where: { $0.gamePlayerID == message.hostGamePlayerID }) else { return nil }

        return TankArenaLobbyUpdateMessage(
            players: sanitizedPlayers,
            hostGamePlayerID: message.hostGamePlayerID, compatibility: message.compatibility
        )
    }

    private func sanitizeLobbyReadyMessage(
        _ message: TankArenaLobbyReadyMessage,
        senderGamePlayerID: String
    ) -> TankArenaLobbyReadyMessage? {
        guard message.gamePlayerID == senderGamePlayerID else { return nil }
        guard let senderPlayerIndex = playerIndexByGamePlayerID[senderGamePlayerID],
              Self.isValidPlayerIndex(senderPlayerIndex) else {
            return nil
        }
        return TankArenaLobbyReadyMessage(
            gamePlayerID: senderGamePlayerID,
            isReady: message.isReady,
            selectedClass: message.selectedClass, compatibility: message.compatibility
        )
    }

    private func sanitizedInputState(_ input: TankArenaInputState) -> TankArenaInputState {
        TankArenaInputState(
            move: sanitizedVector(input.move),
            aim: sanitizedVector(input.aim),
            throttle: clampUnit(input.throttle),
            hullTurn: clampUnit(input.hullTurn),
            turretTurn: clampUnit(input.turretTurn),
            firing: input.firing,
            abilityActivated: input.abilityActivated && (input.abilityTarget == nil || TankArenaNetworkLimits.worldTarget(input.abilityTarget) != nil),
            dropMine: input.dropMine,
            abilityTarget: TankArenaNetworkLimits.worldTarget(input.abilityTarget)
        )
    }

    private func sanitizedVector(_ vector: TankArenaVector2) -> TankArenaVector2 {
        guard vector.x.isFinite, vector.y.isFinite else { return .zero }
        let lengthSquared = vector.lengthSquared
        guard lengthSquared.isFinite else { return .zero }
        if lengthSquared <= 1.0 { return vector }
        return vector.normalized()
    }

    private func clampUnit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return max(-1.0, min(1.0, value))
    }

    private func isHostMessage(_ gamePlayerID: String) -> Bool {
        gamePlayerID == hostGamePlayerID
    }

    private var hostGamePlayerID: String {
        var allIDs = match.players.map(\.gamePlayerID)
        allIDs.append(localGamePlayerID)
        allIDs.sort()
        return allIDs[0]
    }

    private func currentMessageTime() -> TimeInterval {
        Date().timeIntervalSince1970
    }

    private func shouldAcceptMessage(
        now: TimeInterval,
        from senderPlayerIndex: Int,
        limit: Int,
        storage: inout [Int: [TimeInterval]]
    ) -> Bool {
        guard Self.isValidPlayerIndex(senderPlayerIndex) else {
            return false
        }
        var history = storage[senderPlayerIndex] ?? []
        let cutoff = now - Self.messageRateWindowSeconds
        history.removeAll { $0 <= cutoff }

        guard history.count < limit else { return false }
        history.append(now)
        storage[senderPlayerIndex] = history
        return true
    }

    var connectedPlayerCount: Int {
        match.players.count + 1 // +1 for local
    }

    var allGamePlayerIDs: [String] {
        var ids = match.players.map(\.gamePlayerID)
        ids.append(localGamePlayerID)
        ids.sort()
        return ids
    }
}
