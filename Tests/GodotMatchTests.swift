import XCTest
@testable import Incursion2

final class GodotMatchTests: XCTestCase {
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
        try bridge.start(headless: true, testOutput: output.path)
        for _ in 0..<200 {
            if FileManager.default.fileExists(atPath: output.path) || bridge.failure != nil { break }
            try await Task.sleep(for: .milliseconds(100))
        }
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
        XCTAssertEqual(result["audio_clips_loaded"] as? Int, 3)
        XCTAssertEqual(result["distant_engine_playing"] as? Bool, true)
        XCTAssertLessThan(try XCTUnwrap(result["distant_engine_direction_error"] as? Double), 0.001)
        XCTAssertEqual(result["engines_stopped_on_suspend"] as? Bool, true)
        XCTAssertEqual(result["mine_used"] as? Bool, true)
        XCTAssertEqual(result["paused_tick_unchanged"] as? Bool, true)
        XCTAssertGreaterThan(try XCTUnwrap(result["resumed_ticks"] as? Int), 40)
        XCTAssertLessThan(try XCTUnwrap(result["cursor_error_pixels"] as? Double), 0.1)
        print("Godot integration: \(String(decoding: data, as: UTF8.self))")
    }
}
