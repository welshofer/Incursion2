import GameKit
import Foundation

@MainActor @Observable
final class TankArenaLobbyState {
    enum Phase: Equatable {
        case idle
        case matchmaking
        case inLobby
        case starting
        case inMatch
        case postMatch

        static func == (lhs: Phase, rhs: Phase) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle),
                 (.matchmaking, .matchmaking),
                 (.inLobby, .inLobby),
                 (.starting, .starting),
                 (.inMatch, .inMatch),
                 (.postMatch, .postMatch):
                return true
            default:
                return false
            }
        }
    }

    private(set) var phase: Phase = .idle
    private(set) var errorMessage: String?

    // Lobby state
    private(set) var lobbyPlayers: [TankArenaLobbyPlayer] = []
    private(set) var networkSession: TankArenaNetworkSession?
    @ObservationIgnored private var matchmaker: TankArenaMatchmaker?
    @ObservationIgnored private(set) var matchmakingAttempt: UUID?

    @discardableResult
    func beginMatchmakingAttempt() -> UUID {
        invalidateMatchmakingAttempt()
        let attempt = UUID()
        matchmakingAttempt = attempt
        errorMessage = nil
        phase = .matchmaking
        return attempt
    }

    private func invalidateMatchmakingAttempt() {
        matchmakingAttempt = nil
        matchmaker?.dismiss()
        GKMatchmaker.shared().cancel()
    }

    private func consumeMatchmakingAttempt(_ attempt: UUID) -> Bool {
        guard phase == .matchmaking, matchmakingAttempt == attempt else { return false }
        matchmakingAttempt = nil
        return true
    }

    func registerInvitations() {
        guard matchmaker == nil else { return }
        let coordinator = TankArenaMatchmaker(lobby: self)
        matchmaker = coordinator
        GKLocalPlayer.local.register(coordinator)
    }

    func inviteFriends() {
        guard GameCenterManager.shared.isAuthenticated else {
            errorMessage = "Sign in to Game Center to invite friends. Solo play is available now."
            GameCenterManager.shared.authenticate()
            return
        }
        registerInvitations()
        let attempt = beginMatchmakingAttempt()
        matchmaker?.invite(attempt: attempt)
    }

    func connect(_ match: GKMatch, attempt: UUID) {
        guard consumeMatchmakingAttempt(attempt) else { match.disconnect(); return }
        disconnectSquad()
        let session = TankArenaNetworkSession(match: match)
        networkSession = session
        session.expectedCompatibility = .current(map: selectedMap, battleLength: selectedBattleLength)
        wireSessionCallbacks(session)
        phase = .inLobby
        updateLocalLobbyPlayer()
        if session.isHost { broadcastLobbyUpdate() } else { sendLobbyReady() }
    }

    func matchmakingFailed(_ message: String?, attempt: UUID) {
        guard consumeMatchmakingAttempt(attempt) else { return }
        phase = .idle
        errorMessage = message
    }

    func acceptInvitation(_ invite: GKInvite) {
        leaveMatch()
        registerInvitations()
        let attempt = beginMatchmakingAttempt()
        matchmaker?.accept(invite, attempt: attempt)
    }


    // Local player preferences
    var selectedClass: TankClass = .medium
    private(set) var selectedBattleLength: TankArenaBattleLength = .short
    private(set) var matchBattleLength: TankArenaBattleLength = .short
    private(set) var selectedMap: TankArenaMapSelection = .riverValley
    private(set) var matchMap: TankArenaMapSelection = .riverValley
    private(set) var compatibilityIssue: String?
    private var compatiblePlayers: Set<String> = []
    var isReady: Bool = false

    // Match parameters (set when starting)
    private(set) var matchSessionID = UUID()
    private(set) var crossingDeployment: String?
    private(set) var matchRandomSeed: UInt64 = 0xC0FFEE
    private(set) var swapApproaches = false
    private(set) var matchHumanPlayerIndices: Set<Int> = [1]
    private(set) var matchClassSelections: [Int: TankClass] = [:]
    private(set) var matchLocalPlayerIndex: Int = 1
    private(set) var matchWinnerPlayerIndex: Int?
    private(set) var matchElapsedSeconds: Double = 0
    private(set) var matchPlayerStats: [Int: (kills: Int, deaths: Int, defenses: Int)] = [:]
    private static let maxLobbyPlayers = 4
    private static let minLobbyPlayers = 2
    private static let maxDisplayNameCharacters = 24

    var readyPlayerCount: Int {
        lobbyPlayers.filter(\.isReady).count
    }

    var allPlayersConnected: Bool {
        let playerCount = lobbyPlayers.count
        return playerCount >= Self.minLobbyPlayers && playerCount <= Self.maxLobbyPlayers
    }

    var canStartMatch: Bool {
        isHost && allPlayersConnected && allPlayersReady && compatibilityIssue == nil &&
            lobbyPlayers.allSatisfy { $0.isHost || compatiblePlayers.contains($0.gamePlayerID) }
    }

    var postMatchHeader: String {
        if let winner = matchWinnerPlayerIndex {
            if winner == 0 {
                return "Match complete (Draw)"
            }
            return "Winner: Player \(winner)"
        }
        return "Match complete"
    }

    var startMatchDisabledReason: String? {
        guard isHost else {
            return "Only host can start the match"
        }
        if !allPlayersConnected {
            if lobbyPlayers.count < Self.minLobbyPlayers {
                return "Waiting for more players (\(Self.minLobbyPlayers - lobbyPlayers.count) needed)"
            }
            if lobbyPlayers.count > Self.maxLobbyPlayers {
                return "Too many players"
            }
        }
        if let compatibilityIssue { return compatibilityIssue }
        if lobbyPlayers.contains(where: { !$0.isHost && !compatiblePlayers.contains($0.gamePlayerID) }) {
            return "Waiting for matching game content. All players need the same Incursion 2 build."
        }
        if !allPlayersReady {
            return "All players must be ready"
        }
        return nil
    }

    var maxPlayerCount: Int {
        Self.maxLobbyPlayers
    }

    var isHost: Bool {
        networkSession?.isHost ?? false
    }

    var allPlayersReady: Bool {
        !lobbyPlayers.isEmpty && lobbyPlayers.allSatisfy(\.isReady)
    }

    // First launch is a playable deployment. Returning from the field leaves the
    // native lobby open until the player chooses a game or accepts an invitation.
    static func opening() -> TankArenaLobbyState {
        let lobby = TankArenaLobbyState()
        lobby.startCrossing()
        return lobby
    }

    // MARK: - Solo Match

    func startSoloMatch() {
        swapApproaches = phase == .postMatch && matchMap == selectedMap && !swapApproaches
        invalidateMatchmakingAttempt()
        matchMap = selectedMap
        matchBattleLength = selectedBattleLength
        matchRandomSeed = UInt64.random(in: 0 ... UInt64.max)
        matchHumanPlayerIndices = [1]
        matchClassSelections = [1: selectedClass]
        matchLocalPlayerIndex = 1
        clearMatchResults()
        disconnectSquad()
        phase = .inMatch
    }

    func startCrossing() {
        guard phase == .idle, networkSession == nil else { return }
        startSoloMatch()
        let region = selectedMap == .canyonPass ? "canyon" : "river"
        let hull = selectedClass == .light ? "scout" : selectedClass == .heavy ? "juggernaut" : "vanguard"
        crossingDeployment = "\(region)/1/\(hull)/range"
    }

    func startTraining() {
        startSoloMatch()
        swapApproaches = false
        matchMap = .trainingGround
        matchHumanPlayerIndices = [1, 2, 3, 4]
    }

    func selectMap(_ map: TankArenaMapSelection) {
        guard !map.isTraining, networkSession == nil || isHost, selectedMap != map else { return }
        selectedMap = map
        resetReadinessForRulesChange()
    }

    func selectBattleLength(_ battleLength: TankArenaBattleLength) {
        guard networkSession == nil || isHost, selectedBattleLength != battleLength else { return }
        selectedBattleLength = battleLength
        resetReadinessForRulesChange()
    }

    private func resetReadinessForRulesChange() {
        isReady = false; compatibilityIssue = nil
        compatiblePlayers.removeAll()
        for index in lobbyPlayers.indices { lobbyPlayers[index].isReady = false }
        networkSession?.expectedCompatibility = .current(map: selectedMap, battleLength: selectedBattleLength)
        if isHost { broadcastLobbyUpdate() }
    }

    // MARK: - Online Matchmaking

    func findMatch() async {
        guard GameCenterManager.shared.isAuthenticated else {
            errorMessage = "Game Center not authenticated"
            return
        }

        let attempt = beginMatchmakingAttempt()

        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 4
        request.playerGroup = 3

        do {
            let transfer: GameKitDelegateTransfer<GKMatch> = try await withCheckedThrowingContinuation { continuation in
                GKMatchmaker.shared().findMatch(for: request) { match, error in
                    if let match { continuation.resume(returning: GameKitDelegateTransfer(value: match)) }
                    else { continuation.resume(throwing: error ?? NSError(domain: "Incursion2.Matchmaking", code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Game Center returned no match."])) }
                }
            }
            let match = transfer.value
            connect(match, attempt: attempt)
        } catch {
            matchmakingFailed("Matchmaking failed: \(error.localizedDescription)", attempt: attempt)
        }
    }

    func cancelMatchmaking() {
        if phase == .starting { leaveMatch(); return }
        invalidateMatchmakingAttempt()
        phase = .idle
        errorMessage = nil
    }

    // MARK: - Lobby Actions

    func selectClass(_ tankClass: TankClass) {
        selectedClass = tankClass
        updateLocalLobbyPlayer()
        if isHost {
            broadcastLobbyUpdate()
        } else {
            sendLobbyReady()
        }
    }

    func toggleReady() {
        guard compatibilityIssue == nil else { return }
        isReady.toggle()
        updateLocalLobbyPlayer()
        if isHost {
            broadcastLobbyUpdate()
        } else {
            sendLobbyReady()
        }
    }

    func startMatch() {
        guard canStartMatch else { return }
        guard let session = networkSession else { return }
        let allPlayerIndices = Set(lobbyPlayers.map(\.playerIndex))
        guard !allPlayerIndices.isEmpty else { return }
        guard allPlayerIndices.count >= Self.minLobbyPlayers else { return }
        guard allPlayerIndices.count <= Self.maxLobbyPlayers else { return }
        guard allPlayerIndices.allSatisfy(Self.isValidPlayerIndex) else { return }

        let seed = UInt64.random(in: 0 ... UInt64.max)
        var classSelections: [Int: TankClass] = [:]
        var humanIndices: Set<Int> = []

        for player in lobbyPlayers {
            classSelections[player.playerIndex] = player.selectedClass
            humanIndices.insert(player.playerIndex)
        }

        // Fill remaining slots (up to 4) with bots
        let botClasses: [TankClass] = [.medium, .heavy, .light, .medium]
        for playerIndex in 1 ... 4 where classSelections[playerIndex] == nil {
            classSelections[playerIndex] = botClasses[(playerIndex - 1) % botClasses.count]
        }

        swapApproaches = phase == .postMatch && matchMap == selectedMap && !swapApproaches
        matchMap = selectedMap
        matchBattleLength = selectedBattleLength
        matchRandomSeed = seed
        matchHumanPlayerIndices = humanIndices
        matchClassSelections = classSelections
        matchLocalPlayerIndex = session.localPlayerIndex ?? 1
        clearMatchResults()

        let startMessage = TankArenaStartMatchMessage(
            randomSeed: seed,
            humanPlayerIndices: Array(humanIndices).sorted(),
            classSelections: classSelections,
            playerIndexByGamePlayerID: session.playerIndexByGamePlayerID,
            compatibility: .current(map: selectedMap, battleLength: selectedBattleLength),
            swapApproaches: swapApproaches
        )
        phase = .starting
        session.sendStartMatch(startMessage) { [weak self] in self?.phase = .inMatch }
    }

    func leaveMatch() {
        invalidateMatchmakingAttempt()
        clearMatchResults()
        disconnectSquad()
        phase = .idle
        errorMessage = nil
    }

    func returnToLobby() {
        leaveMatch()
    }

    private func disconnectSquad() {
        let previous = networkSession
        networkSession = nil
        compatibilityIssue = nil
        compatiblePlayers.removeAll()
        lobbyPlayers.removeAll()
        isReady = false
        previous?.disconnect()
    }

    func matchEnded(_ snapshot: TankArenaSnapshot) {
        matchWinnerPlayerIndex = snapshot.winnerPlayerIndex
        matchElapsedSeconds = snapshot.elapsedSeconds
        var playerStats: [Int: (kills: Int, deaths: Int, defenses: Int)] = [:]
        for tank in snapshot.scores {
            guard Self.isValidPlayerIndex(tank.playerIndex) else { continue }
            playerStats[tank.playerIndex] = (kills: max(0, tank.kills), deaths: max(0, tank.deaths),
                                            defenses: max(0, tank.defenses ?? 0))
        }
        matchPlayerStats = playerStats
        phase = .postMatch
    }

    // MARK: - Internal

    private func clearMatchResults() {
        crossingDeployment = nil
        matchSessionID = UUID()
        matchWinnerPlayerIndex = nil
        matchElapsedSeconds = 0
        matchPlayerStats.removeAll(keepingCapacity: true)
    }

    private func updateLocalLobbyPlayer() {
        guard let session = networkSession else { return }
        let localIndex = session.localPlayerIndex ?? 1

        if let existingIdx = lobbyPlayers.firstIndex(where: { $0.gamePlayerID == session.localGamePlayerID }) {
            lobbyPlayers[existingIdx].selectedClass = selectedClass
            lobbyPlayers[existingIdx].isReady = isReady
        } else {
            let player = TankArenaLobbyPlayer(
                gamePlayerID: session.localGamePlayerID,
                displayName: sanitizeDisplayName(GKLocalPlayer.local.displayName),
                playerIndex: localIndex,
                selectedClass: selectedClass,
                isReady: isReady,
                isHost: session.isHost
            )
            lobbyPlayers.append(player)
        }
    }

    private func broadcastLobbyUpdate() {
        guard let session = networkSession else { return }
        let message = TankArenaLobbyUpdateMessage(
            players: lobbyPlayers,
            hostGamePlayerID: session.localGamePlayerID, compatibility: .current(map: selectedMap, battleLength: selectedBattleLength)
        )
        session.sendLobbyUpdate(message)
    }

    private func sendLobbyReady() {
        guard let session = networkSession else { return }
        let message = TankArenaLobbyReadyMessage(
            gamePlayerID: session.localGamePlayerID,
            isReady: isReady,
            selectedClass: selectedClass, compatibility: .current(map: selectedMap, battleLength: selectedBattleLength)
        )
        session.sendLobbyReady(message)
    }

    private func sanitizeLobbyPlayers(
        _ players: [TankArenaLobbyPlayer],
        hostGamePlayerID: String,
        session: TankArenaNetworkSession
    ) -> [TankArenaLobbyPlayer]? {
        guard !players.isEmpty else { return nil }
        guard let sessionHostGamePlayerID = session.playerIndexByGamePlayerID.keys.min(),
              sessionHostGamePlayerID == hostGamePlayerID else { return nil }
        guard session.playerIndexByGamePlayerID.keys.contains(hostGamePlayerID) else { return nil }
        guard players.count == session.playerIndexByGamePlayerID.count else { return nil }

        var sanitized: [TankArenaLobbyPlayer] = []
        var seenIDs: Set<String> = []
        var seenIndices: Set<Int> = []

        for player in players {
            guard session.playerIndexByGamePlayerID.keys.contains(player.gamePlayerID) else { continue }
            guard let expectedIndex = session.playerIndexByGamePlayerID[player.gamePlayerID],
                  expectedIndex == player.playerIndex,
                  Self.isValidPlayerIndex(expectedIndex)
            else { continue }
            guard seenIDs.insert(player.gamePlayerID).inserted else { continue }
            guard seenIndices.insert(expectedIndex).inserted else { continue }

            sanitized.append(TankArenaLobbyPlayer(
                gamePlayerID: player.gamePlayerID,
                displayName: sanitizeDisplayName(player.displayName),
                playerIndex: expectedIndex,
                selectedClass: player.selectedClass,
                isReady: player.isReady,
                isHost: player.gamePlayerID == hostGamePlayerID
            ))
        }

        guard !sanitized.isEmpty else { return nil }
        guard sanitized.contains(where: { $0.gamePlayerID == hostGamePlayerID }) else { return nil }

        return sanitized.sorted { $0.playerIndex < $1.playerIndex }
    }

    private static func isValidPlayerIndex(_ index: Int) -> Bool {
        (1 ... maxLobbyPlayers).contains(index)
    }

    private func hostGamePlayerID(for session: TankArenaNetworkSession) -> String? {
        return session.playerIndexByGamePlayerID.keys.min()
    }

    private func sanitizeDisplayName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{0000}", with: "")
        let trimmedName = String(trimmed.prefix(Self.maxDisplayNameCharacters))
        return trimmedName.isEmpty ? "Player" : trimmedName
    }

    // MARK: - Network Callbacks

    private func wireSessionCallbacks(_ session: TankArenaNetworkSession) {
        // A Game Center callback can reach the main actor after a squad was replaced.
        session.onCompatibilityFailure = { [weak self, weak session] in
            guard let self, let session, self.networkSession === session else { return }
            self.compatibilityIssue = "Match blocked: install the same Incursion 2 build on every Mac."
        }
        session.onLobbyUpdateReceived = { [weak self, weak session] message in
            guard let self, let session, self.networkSession === session else { return }
            guard let sanitized = self.sanitizeLobbyPlayers(message.players, hostGamePlayerID: message.hostGamePlayerID, session: session) else {
                return
            }
            let map = message.compatibility?.map ?? .riverValley
            let battleLength = message.compatibility?.battleLength ?? .short
            let changedRules = self.selectedMap != map || self.selectedBattleLength != battleLength
            self.selectedMap = map
            self.selectedBattleLength = battleLength
            session.expectedCompatibility = .current(map: map, battleLength: battleLength)
            self.compatibilityIssue = session.expectedCompatibility.accepts(message.compatibility) ? nil : "Different game content. Install the same Incursion 2 build on every Mac before deploying."
            self.lobbyPlayers = sanitized
            self.isReady = sanitized.first { $0.gamePlayerID == session.localGamePlayerID }?.isReady ?? false
            if changedRules {
                self.isReady = false
                for index in self.lobbyPlayers.indices { self.lobbyPlayers[index].isReady = false }
                self.sendLobbyReady()
            }
        }

        session.onLobbyReadyReceived = { [weak self, weak session] message in
            guard let self, let session, self.networkSession === session else { return }
            guard let playerIndex = session.playerIndexByGamePlayerID[message.gamePlayerID],
                  Self.isValidPlayerIndex(playerIndex) else { return }
            let compatible = TankArenaCompatibility.current(map: self.selectedMap, battleLength: self.selectedBattleLength).accepts(message.compatibility)
            if compatible { self.compatiblePlayers.insert(message.gamePlayerID) }
            else { self.compatiblePlayers.remove(message.gamePlayerID) }
            let hostGamePlayerID = self.hostGamePlayerID(for: session)
            // Host processes ready messages from clients
            if let idx = self.lobbyPlayers.firstIndex(where: { $0.gamePlayerID == message.gamePlayerID }) {
                self.lobbyPlayers[idx].isReady = message.isReady && compatible
                self.lobbyPlayers[idx].selectedClass = message.selectedClass
                self.lobbyPlayers[idx].isHost = message.gamePlayerID == hostGamePlayerID
            } else {
                // New player joining
                guard let playerIndex = session.playerIndexByGamePlayerID[message.gamePlayerID] else { return }
                let remoteDisplayName = session.remotePlayer(forGamePlayerID: message.gamePlayerID)?.displayName ?? "Player"
                let player = TankArenaLobbyPlayer(
                    gamePlayerID: message.gamePlayerID,
                    displayName: sanitizeDisplayName(remoteDisplayName),
                    playerIndex: playerIndex,
                    selectedClass: message.selectedClass,
                    isReady: message.isReady && compatible,
                    isHost: message.gamePlayerID == hostGamePlayerID
                )
                self.lobbyPlayers.append(player)
            }
            self.lobbyPlayers.sort { $0.playerIndex < $1.playerIndex }
            self.broadcastLobbyUpdate()
        }

        session.onStartMatchReceived = { [weak self, weak session] message in
            guard let self, let session, self.networkSession === session else { return }
            let remoteIndices = Set(session.playerIndexByGamePlayerID.values)
            guard !remoteIndices.isEmpty else { return }
            guard
                let localIndex = message.playerIndexByGamePlayerID[session.localGamePlayerID],
                remoteIndices.contains(localIndex)
            else {
                return
            }
            guard message.humanPlayerIndices.count >= Self.minLobbyPlayers else { return }
            guard message.playerIndexByGamePlayerID.count == session.playerIndexByGamePlayerID.count else { return }
            guard message.playerIndexByGamePlayerID.count <= Self.maxLobbyPlayers else { return }
            for (playerID, playerIndex) in message.playerIndexByGamePlayerID {
                guard session.playerIndexByGamePlayerID[playerID] == playerIndex else {
                    return
                }
            }

            let normalizedHumanIndices = Set(message.humanPlayerIndices
                .filter(Self.isValidPlayerIndex)
                .filter(remoteIndices.contains))
            guard normalizedHumanIndices.count == message.humanPlayerIndices.count else { return }
            guard !normalizedHumanIndices.isEmpty else { return }
            guard normalizedHumanIndices.allSatisfy(remoteIndices.contains) else { return }

            let classSelections = message.classSelections.reduce(into: [Int: TankClass]()) { result, entry in
                let playerIndex = entry.key
                guard Self.isValidPlayerIndex(playerIndex), remoteIndices.contains(playerIndex) else { return }
                result[playerIndex] = entry.value
            }

            var normalizedClassSelections = classSelections
            let botClasses: [TankClass] = [.medium, .heavy, .light, .medium]
            for playerIndex in 1 ... Self.maxLobbyPlayers {
                if normalizedClassSelections[playerIndex] == nil, remoteIndices.contains(playerIndex) {
                    normalizedClassSelections[playerIndex] = botClasses[(playerIndex - 1) % botClasses.count]
                }
            }
            let remoteOnlyClassIndices = Set(normalizedClassSelections.keys).filter { remoteIndices.contains($0) }
            guard remoteOnlyClassIndices.isSubset(of: remoteIndices) else { return }

            self.clearMatchResults()
            self.matchMap = message.compatibility?.map ?? .riverValley
            self.matchBattleLength = message.compatibility?.battleLength ?? .short
            self.matchRandomSeed = message.randomSeed
            self.swapApproaches = message.swapApproaches ?? false
            self.matchHumanPlayerIndices = normalizedHumanIndices
            self.matchClassSelections = normalizedClassSelections
            self.matchLocalPlayerIndex = localIndex
            self.phase = .inMatch
        }

        session.onPlayerDisconnected = { [weak self, weak session] gamePlayerID, _ in
            guard let self, let session, self.networkSession === session else { return }

            // Check if the disconnected player was the host
            let disconnectedWasHost = self.lobbyPlayers.first(where: {
                $0.gamePlayerID == gamePlayerID
            })?.isHost == true

            self.lobbyPlayers.removeAll { $0.gamePlayerID == gamePlayerID }

            if self.phase == .inLobby {
                if disconnectedWasHost {
                    self.leaveMatch()
                    self.errorMessage = "The host disconnected. Start another match to reconnect."
                } else if self.isHost {
                    self.broadcastLobbyUpdate()
                }
            } else if self.phase == .inMatch, disconnectedWasHost {
                // Client: host disconnected during match — end match
                self.errorMessage = "Host disconnected"
                self.phase = .postMatch
            }
        }
    }
}
