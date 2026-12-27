import XCTest
@testable import Incursion2

/// Virtual network time, before the renderer or display adds latency. Host
/// and guest both steer for 600 ms and release. The two views are filtered
/// by the same tick/receipt rule as the local bridge.
struct TankArenaRouteMetrics: Encodable {
    struct Pose: Encodable {
        let ms: Int, tick: Int
        let body: Double, turret: Double
        let steps: GodotFrame.TurnSteps
    }

    let rtt: Int, loss: Int
    let forced: Bool
    var host = [Pose]()
    var guest = [Pose]()
    var localReplies: [Int: Int] = [:]
    var remoteReplies: [Int: Int] = [:]

    mutating func record(_ state: TankArenaSnapshot, player: Int, ms: Int, press: Int) throws {
        guard ms < 1000 else { return } // The blackout has its own recovery assertions.
        let local = player == 1
        for receipt in state.actionReceipts ?? [] {
            XCTAssertEqual(receipt.result, .accepted)
            if local {
                XCTAssertTrue((11...13).contains(receipt.id))
                if localReplies[receipt.id] == nil { localReplies[receipt.id] = ms - press }
            } else {
                XCTAssertTrue((1...3).contains(receipt.id))
                if remoteReplies[receipt.id] == nil { remoteReplies[receipt.id] = ms - press }
            }
        }
        guard state.tick.isMultiple(of: 2) || state.actionReceipts?.last?.tick == state.tick else { return }
        let tank = try XCTUnwrap(state.tanks.first { $0.playerIndex == player })
        let pose = Pose(ms: ms, tick: state.tick, body: tank.bodyAngle, turret: tank.turretAngle,
                        steps: try XCTUnwrap(.init(tank: tank)))
        if local { host.append(pose) } else { guest.append(pose) }
    }

    static func verify(_ routes: [Self]) throws {
        XCTAssertEqual(routes.count, 18)
        for route in routes {
            XCTAssertEqual(route.localReplies.count, 3)
            XCTAssertEqual(route.remoteReplies.count, 3)
            XCTAssertTrue(route.localReplies.values.allSatisfy { (0...34).contains($0) })
            XCTAssertTrue(route.remoteReplies.values.allSatisfy { (0..<600).contains($0) })
            for poses in [route.host, route.guest] {
                XCTAssertGreaterThan(poses.count, 5)
                XCTAssertTrue(zip(poses, poses.dropFirst()).allSatisfy { $0.tick < $1.tick })
            }
        }
        // Run the same steering interpolation the player sees, with these
        // actual delivered angles and times. No live hardware timing here.
        let resources = try XCTUnwrap(Bundle.main.resourceURL)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let input = dir.appendingPathComponent("routes.json")
        try JSONEncoder().encode(routes).write(to: input)
        let log = dir.appendingPathComponent("output.txt")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = resources.appendingPathComponent("GodotRuntime/Godot.app/Contents/MacOS/Godot")
        process.arguments = ["--headless", "--path", resources.appendingPathComponent("GodotGame").path,
                             "--quit-after", "10", "--script", "res://tests/route_pose_check.gd", "--", input.path]
        var environment = ProcessInfo.processInfo.environment
        environment["HOME"] = dir.path
        environment["CFFIXED_USER_HOME"] = dir.path
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        process.waitUntilExit()
        let output = try String(contentsOf: log, encoding: .utf8)
        XCTAssertEqual(process.terminationStatus, 0, output)
        XCTAssertTrue(output.contains("ROUTE_METRICS ") && !output.contains("ERROR:"), output)
        for line in output.split(separator: "\n") where line.hasPrefix("ROUTE_METRICS ") { print(line) }
    }
}
