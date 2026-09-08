import XCTest
@testable import Incursion2

final class TankArenaMapAndDeliveryTests: XCTestCase {
    func testAuthoredMapsHaveConnectedSafeSpawnsAndDifferentFingerprints() throws {
        var hashes: Set<String> = []
        for selection in TankArenaMapSelection.allCases {
            let map = try selection.makeMap(); try selection.config.validate()
            XCTAssertEqual(map.terrain.count, 4096)
            XCTAssertTrue(hashes.insert(selection.fingerprint).inserted)
            XCTAssertEqual(selection.fingerprint.count, 64)
            // Check traversable routes with the heaviest hull's clearance, not just single-cell connectivity.
            let radius = TankArenaCollision.hullRadius(for: .heavy)
            func open(_ index: Int) -> Bool {
                let x = index % 64, y = index / 64
                guard x > 0, x < 63, y > 0, y < 63, map.terrain[index].isPassable else { return false }
                if radius > 0.5 {
                    for dy in -1...1 { for dx in -1...1 where abs(dx) + abs(dy) == 1 {
                        if !map.terrain[(y + dy) * 64 + x + dx].isPassable { return false }
                    } }
                }
                return true
            }
            let start = Int(map.spawnPoints[0].y) * 64 + Int(map.spawnPoints[0].x)
            var reached: Set<Int> = [start], queue = [start], cursor = 0
            while cursor < queue.count {
                let index = queue[cursor]; cursor += 1
                for next in [index - 1, index + 1, index - 64, index + 64] where next >= 0 && next < 4096 && open(next) {
                    if reached.insert(next).inserted { queue.append(next) }
                }
            }
            for point in map.spawnPoints {
                let index = Int(point.y) * 64 + Int(point.x)
                XCTAssertTrue(open(index), "Unsafe spawn on \(selection)")
                XCTAssertTrue(reached.contains(index), "Disconnected spawn on \(selection)")
                XCTAssertFalse(map.pillboxSpawnPoints.contains { ($0 - point).lengthSquared < 16 })
            }
        }
    }

    func testCompatibilityRejectsOldBuildChangedRulesAndWrongMap() throws {
        let current = TankArenaCompatibility.current(map: .riverValley)
        XCTAssertTrue(current.accepts(current))
        XCTAssertFalse(current.accepts(nil))
        for field in ["build", "rules", "map", "mapHash"] {
            var changed = current
            switch field {
            case "build": changed.build = "different"
            case "rules": changed.rules = "different"
            case "map": changed.map = .canyonPass
            default: changed.mapHash = "different"
            }
            XCTAssertFalse(current.accepts(changed))
        }
        XCTAssertFalse(TankArenaCompatibility.current(map: .trainingGround).accepts(.current(map: .trainingGround)))
    }

    @MainActor
    func testTrainingTargetsStayStillAndNeverFire() throws {
        let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
            classSelections: [1: .medium], humanPlayerIndices: [1], randomSeed: 9, map: .trainingGround)
        driver.ready = true; driver.advance(at: 0)
        let start = try XCTUnwrap(driver.latest)
        for tick in 1...450 { driver.advance(at: Double(tick) / 30) }
        let end = try XCTUnwrap(driver.latest)
        XCTAssertEqual(end.tick, 450)
        XCTAssertEqual(end.tanks, start.tanks.map { tank in var t = tank; t.invulnerabilityTicksRemaining = 0; return t })
        XCTAssertTrue(end.projectiles.isEmpty); XCTAssertNil(end.winnerPlayerIndex)
        driver.stop()
    }

    @MainActor
    func testControlDeliveryRetriesSamePacketAndCanRecoverAfterExhaustion() async throws {
        let delivery = TankArenaControlDelivery(retryDelay: .milliseconds(1))
        let exhausted = expectation(description: "Start packet exhausted all retries")
        var attempts = 0, completions = 0, allow = false
        var status: TankArenaControlDelivery.Status?
        delivery.onStatus = { key, value in
            status = value
            if key == "start", case .failed = value { exhausted.fulfill() }
        }
        delivery.submit(key: "start", send: { attempts += 1; if !allow { throw URLError(.networkConnectionLost) } }, delivered: { completions += 1 })
        await fulfillment(of: [exhausted], timeout: 2)
        XCTAssertEqual(attempts, 3); XCTAssertEqual(completions, 0)
        if case .failed = status {} else { XCTFail("Exhausted send did not surface failure") }
        allow = true; delivery.retryFailed()
        XCTAssertEqual(attempts, 4); XCTAssertEqual(completions, 1); XCTAssertEqual(status, .delivered)
        delivery.cancel()
    }

    @MainActor
    func testNewControlSupersedesStaleRetryAndDisconnectCancels() async throws {
        let delivery = TankArenaControlDelivery(retryDelay: .milliseconds(5))
        var old = 0, new = 0
        delivery.submit(key: "ready", send: { old += 1; throw URLError(.networkConnectionLost) })
        delivery.submit(key: "ready", send: { new += 1 })
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(old, 1); XCTAssertEqual(new, 1)
        delivery.submit(key: "ready", send: { old += 1; throw URLError(.networkConnectionLost) })
        delivery.cancel(); try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(old, 2)
    }
}
