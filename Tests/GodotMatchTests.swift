import XCTest
@testable import Incursion2

final class GodotMatchTests: XCTestCase {
    @MainActor
    func testUnexpectedBattlefieldEndCannotBecomeASilentLeave() throws {
        let orders: [[GodotMatchBridge.BattlefieldEnd]] = [
            [.connectionLost, .connectionLost, .exited(1)],
            [.exited(1), .connectionLost],
            [.connectionLost, .deadline]
        ]
        for order in orders {
            let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
                classSelections: nil, humanPlayerIndices: nil, randomSeed: 9, onMatchEnded: { _ in XCTFail() })
            defer { bridge.stop() }
            bridge.onLeave = { XCTFail("Unexpected shutdown returned to the lobby without explanation") }
            for event in order { bridge.handleEnd(event) }
            let message = try XCTUnwrap(bridge.failure)
            XCTAssertFalse(message.isEmpty)
            bridge.handleEnd(.exited(0))
            bridge.handleEnd(.deadline)
            bridge.handleEnd(.exited(2))
            XCTAssertEqual(bridge.failure, message)
            XCTAssertFalse(try bridge.start(headless: true))
        }
    }

    @MainActor
    func testLostConnectionWithoutAnExitActuallyExpires() async throws {
        let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
            classSelections: nil, humanPlayerIndices: nil, randomSeed: 9, onMatchEnded: { _ in XCTFail() })
        defer { bridge.stop() }
        bridge.onLeave = { XCTFail("Unresolved loss must show a failure") }
        bridge.handleEnd(.connectionLost)
        XCTAssertNil(bridge.failure)
        for _ in 0..<40 where bridge.failure == nil {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(try XCTUnwrap(bridge.failure).contains("connection"))
    }

    @MainActor
    func testBridgeEndWaitCanFinishCleanlyOrBeCancelled() throws {
        for event in [GodotMatchBridge.BattlefieldEnd.exited(0), .leave, .restartTraining] {
            let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
                classSelections: nil, humanPlayerIndices: nil, randomSeed: 9, map: .trainingGround,
                onMatchEnded: { _ in XCTFail() })
            defer { bridge.stop() }
            var transitions: [String] = []
            bridge.onLeave = { transitions.append("leave") }
            bridge.onRestartTraining = { transitions.append("restart") }
            bridge.handleEnd(.connectionLost)
            XCTAssertTrue(transitions.isEmpty)
            XCTAssertNil(bridge.failure)
            bridge.handleEnd(event)
            bridge.handleEnd(.deadline)
            bridge.handleEnd(.exited(1))
            bridge.handleEnd(.leave)
            if case .restartTraining = event { XCTAssertEqual(transitions, ["restart"]) }
            else { XCTAssertEqual(transitions, ["leave"]) }
            XCTAssertNil(bridge.failure)
        }
        let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
            classSelections: nil, humanPlayerIndices: nil, randomSeed: 9, onMatchEnded: { _ in XCTFail() })
        bridge.onLeave = { XCTFail("An explicit stop must not navigate") }
        bridge.handleEnd(.connectionLost)
        bridge.stop()
        bridge.handleEnd(.deadline)
        bridge.handleEnd(.exited(1))
        XCTAssertNil(bridge.failure)
    }

    @MainActor
    func testCrossingDeploymentIsLocalAndClearedByLeaving() throws {
        let lobby = TankArenaLobbyState()
        lobby.selectedClass = .heavy
        lobby.selectMap(.canyonPass)
        lobby.startCrossing()
        XCTAssertEqual(lobby.crossingDeployment, "canyon/1/juggernaut/range")
        XCTAssertNil(lobby.networkSession)
        let originalSession = lobby.matchSessionID
        lobby.startCrossing()
        XCTAssertEqual(lobby.matchSessionID, originalSession)
        lobby.leaveMatch()
        XCTAssertNil(lobby.crossingDeployment)
        lobby.startSoloMatch()
        XCTAssertNil(lobby.crossingDeployment)
        XCTAssertEqual(lobby.matchMap, .canyonPass)
        lobby.leaveMatch()
        lobby.selectedClass = .medium
        lobby.selectMap(.riverValley)
        lobby.startCrossing()
        XCTAssertEqual(lobby.crossingDeployment, "river/1/vanguard/range")
        lobby.leaveMatch()
        lobby.startTraining()
        XCTAssertNil(lobby.crossingDeployment)
        XCTAssertEqual(lobby.matchMap, .trainingGround)
        lobby.leaveMatch()
    }

    @MainActor
    func testCrossingPackConnectsAndCanChangeFieldsInOneSession() async throws {
        let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
            classSelections: [1: .medium], humanPlayerIndices: [1], randomSeed: 9,
            onMatchEnded: { _ in XCTFail("Crossing outcomes must stay in the solo renderer") })
        defer { bridge.stop() }
        XCTAssertThrowsError(try bridge.setUpCrossing("river/3/vanguard/range"))
        try bridge.setUpCrossing("river/1/vanguard/range")
        try bridge.start(headless: true)
        for _ in 0..<150 {
            if bridge.connected || bridge.failure != nil { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertNil(bridge.failure)
        XCTAssertTrue(bridge.connected)
        try bridge.setUpCrossing("canyon/2/juggernaut/duel")
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertNil(bridge.failure)
        XCTAssertTrue(bridge.connected)
    }

    func testBundledTerrainMatchesAuthoritativeCollisionMap() throws {
        let file = try XCTUnwrap(Bundle.main.resourceURL).appendingPathComponent("GodotGame/assets/battlefield.json")
        let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let terrain = try XCTUnwrap(fixture["terrain"] as? [String])
        XCTAssertEqual(terrain, Incursion2Battlefield.generate().terrain.map(\.rawValue),
            "Regenerate the Godot fixture when changing the authoritative map, so cover matches collisions.")
    }

    @MainActor
    func testSimulationClockIgnoresRendererFrameRateAndPausesSoloWithoutCatchup() throws {
        func run(step: Double) throws -> TankArenaSnapshot {
            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
                classSelections: [1: .medium], humanPlayerIndices: [1, 2, 3, 4], randomSeed: 9)
            driver.ready = true; driver.advance(at: 0)
            var input = TankArenaInputState.idle; input.throttle = 1
            for i in 1...Int(round(2 / step)) {
                driver.setInput(input, at: Double(i) * step); driver.advance(at: Double(i) * step)
            }
            let before = try XCTUnwrap(driver.latest)
            XCTAssertEqual(before.tick, 60)
            driver.focused = false
            for i in 1...20 { driver.advance(at: 2 + Double(i) / 10) }
            XCTAssertEqual(driver.latest?.tick, 60)
            driver.focused = true; driver.advance(at: 4 + 1.0 / 30)
            XCTAssertEqual(driver.latest?.tick, 61)
            driver.paused = true; driver.advance(at: 5)
            XCTAssertEqual(driver.latest?.tick, 61)
            driver.stop()
            return before
        }
        let fast = try run(step: 1.0 / 120), slow = try run(step: 1.0 / 10)
        XCTAssertEqual(fast.tanks, slow.tanks)
    }

    @MainActor
    func testBundledGodotCanDriveRealMatchOverAuthenticatedBridge() async throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("incursion2-integration-\(UUID()).json")
        let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
            classSelections: [1: .medium], humanPlayerIndices: [1, 2, 3, 4], randomSeed: 9,
            onMatchEnded: { _ in })
        defer { bridge.stop(); try? FileManager.default.removeItem(at: output) }
        var leaves = 0
        bridge.onLeave = { leaves += 1 }
        try bridge.start(headless: true, testOutput: output.path)
        for _ in 0..<200 {
            if (leaves > 0 && FileManager.default.fileExists(atPath: output.path)) || bridge.failure != nil { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(leaves, 1)
        XCTAssertNil(bridge.failure)
        let data = try Data(contentsOf: output)
        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(result["headless"] as? Bool, true)
        XCTAssertEqual(result["stray_connection_rejected"] as? Bool, true)
        XCTAssertGreaterThan(try XCTUnwrap(result["heartbeat_pongs"] as? Int), 0)
        XCTAssertLessThan(try XCTUnwrap(result["turret_alignment_degrees"] as? Double), 0.1)
        XCTAssertEqual(result["terrain_count"] as? Int, 4096)
        XCTAssertGreaterThan(try XCTUnwrap(result["moved_tiles"] as? Double), 0.5)
        XCTAssertGreaterThan(try XCTUnwrap(result["hull_rotation"] as? Double), 0.2)
        XCTAssertEqual(result["shell_or_impact_seen"] as? Bool, true)
        XCTAssertEqual(result["reload_bar_emptied"] as? Bool, true)
        XCTAssertEqual(result["reload_bar_partial"] as? Bool, true)
        XCTAssertEqual(result["reload_bar_ready_again"] as? Bool, true)
        XCTAssertLessThan(try XCTUnwrap(result["reload_bar_max_error"] as? Double), 0.002)
        XCTAssertLessThan(try XCTUnwrap(result["listener_distance_from_tank"] as? Double), 0.1)
        let idlePitch = try XCTUnwrap(result["engine_idle_pitch"] as? Double)
        let maxPitch = try XCTUnwrap(result["engine_max_pitch"] as? Double)
        let stoppedPitch = try XCTUnwrap(result["engine_stopped_pitch"] as? Double)
        XCTAssertGreaterThan(maxPitch, idlePitch + 0.02)
        XCTAssertLessThan(stoppedPitch, maxPitch - 0.02)
        let loaded = try XCTUnwrap(result["audio_clips_loaded"] as? [String])
        XCTAssertEqual(Set(loaded), [
            "shot", "explosion", "pickup", "shot-light", "shot-medium", "shot-heavy",
            "impact-stone", "impact-steel", "reload-ready", "breech", "shell-load",
            "heavy-pressure", "blocked", "shield"
        ])
        XCTAssertEqual(result["distant_engine_playing"] as? Bool, true)
        XCTAssertLessThan(try XCTUnwrap(result["distant_engine_direction_error"] as? Double), 0.001)
        XCTAssertEqual(result["engines_stopped_on_suspend"] as? Bool, true)
        XCTAssertEqual(result["mine_used"] as? Bool, true)
        XCTAssertEqual(result["actions"] as? [String: String],
                       ["fire": "accepted", "mine": "accepted", "ability": "accepted"])
        XCTAssertEqual(result["paused_tick_unchanged"] as? Bool, true)
        XCTAssertGreaterThan(try XCTUnwrap(result["resumed_ticks"] as? Int), 40)
        XCTAssertLessThan(try XCTUnwrap(result["cursor_error_pixels"] as? Double), 0.1)
        print("Godot integration: \(String(decoding: data, as: UTF8.self))")
    }
}
