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
}
