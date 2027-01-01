import GameKit
import XCTest
@testable import Incursion2

@MainActor
final class TankArenaMatchmakingAttemptTests: XCTestCase {
    func testCancelledSearchCannotReplaceNewerSearchOrClearItsError() {
        let lobby = TankArenaLobbyState()
        let old = lobby.beginMatchmakingAttempt()
        lobby.cancelMatchmaking()
        let current = lobby.beginMatchmakingAttempt()
        lobby.matchmakingFailed("late failure", attempt: old)
        XCTAssertEqual(lobby.phase, .matchmaking)
        XCTAssertEqual(lobby.matchmakingAttempt, current)
        XCTAssertNil(lobby.errorMessage)
        lobby.connect(GKMatch(), attempt: old)
        XCTAssertNil(lobby.networkSession)
        XCTAssertEqual(lobby.matchmakingAttempt, current)
        lobby.matchmakingFailed("current failure", attempt: current)
        lobby.matchmakingFailed(nil, attempt: old)
        XCTAssertEqual(lobby.phase, .idle)
        XCTAssertEqual(lobby.errorMessage, "current failure")
    }

    func testReplacementAndSoloInvalidateOutstandingSearch() {
        let lobby = TankArenaLobbyState()
        let old = lobby.beginMatchmakingAttempt()
        let current = lobby.beginMatchmakingAttempt()
        XCTAssertNotEqual(old, current)
        lobby.matchmakingFailed(nil, attempt: old)
        XCTAssertEqual(lobby.phase, .matchmaking)
        lobby.startSoloMatch()
        lobby.connect(GKMatch(), attempt: current)
        lobby.matchmakingFailed("late failure", attempt: current)
        XCTAssertEqual(lobby.phase, .inMatch)
        XCTAssertNil(lobby.networkSession)
        XCTAssertNil(lobby.errorMessage)
        XCTAssertNil(lobby.matchmakingAttempt)
    }

    func testLeavingAnIncompatibleSquadClearsTheWarningWithoutResettingChoices() throws {
        for useMainMenu in [false, true] {
            let lobby = TankArenaLobbyState()
            lobby.selectMap(.canyonPass)
            lobby.selectBattleLength(.strategic)
            lobby.selectClass(.heavy)
            lobby.connect(GKMatch(), attempt: lobby.beginMatchmakingAttempt())
            let session = try XCTUnwrap(lobby.networkSession)
            session.onCompatibilityFailure?()
            XCTAssertNotNil(lobby.compatibilityIssue)
            lobby.toggleReady()
            XCTAssertFalse(lobby.isReady)

            if useMainMenu { lobby.returnToLobby() } else { lobby.leaveMatch() }
            XCTAssertNil(lobby.compatibilityIssue)
            lobby.startSoloMatch()
            XCTAssertNil(lobby.compatibilityIssue)
            XCTAssertEqual(lobby.matchMap, .canyonPass)
            XCTAssertEqual(lobby.matchBattleLength, .strategic)
            XCTAssertEqual(lobby.matchClassSelections[1], .heavy)
        }
    }

    func testRetiredSessionCannotChangeTheReplacementSquad() throws {
        let lobby = TankArenaLobbyState()
        lobby.connect(GKMatch(), attempt: lobby.beginMatchmakingAttempt())
        let old = try XCTUnwrap(lobby.networkSession)
        let roster = lobby.lobbyPlayers
        let disconnect = try XCTUnwrap(old.onPlayerDisconnected)
        let mismatch = try XCTUnwrap(old.onCompatibilityFailure)
        let update = try XCTUnwrap(old.onLobbyUpdateReceived)
        lobby.leaveMatch()
        lobby.selectMap(.canyonPass)
        lobby.connect(GKMatch(), attempt: lobby.beginMatchmakingAttempt())
        defer { lobby.leaveMatch() }
        let current = try XCTUnwrap(lobby.networkSession)
        lobby.toggleReady()
        XCTAssertTrue(lobby.isReady)

        update(.init(players: roster, hostGamePlayerID: old.localGamePlayerID, compatibility: old.expectedCompatibility))
        mismatch()
        disconnect(old.localGamePlayerID, old.localPlayerIndex)
        XCTAssertTrue(lobby.networkSession === current)
        XCTAssertEqual(lobby.phase, .inLobby)
        XCTAssertEqual(lobby.selectedMap, .canyonPass)
        XCTAssertEqual(lobby.readyPlayerCount, 1)
        XCTAssertNil(lobby.compatibilityIssue)

        current.onPlayerDisconnected?(current.localGamePlayerID, current.localPlayerIndex)
        XCTAssertEqual(lobby.phase, .idle)
        XCTAssertNotNil(lobby.errorMessage)
    }
}
