import XCTest
@testable import Incursion2

final class TankArenaBenchmarkWorkloadTests: XCTestCase {
    @MainActor
    func testFormationExercisesAllFourVehiclesForTheEntireProbe() throws {
        let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
            classSelections: [1: .medium, 2: .light, 3: .heavy, 4: .medium],
            humanPlayerIndices: [1, 2, 3, 4], randomSeed: 9, map: .canyonPass, battleLength: .strategic)
        defer { driver.stop() }
        driver.prepareBenchmark(fourTanks: true)
        driver.ready = true
        driver.advance(at: 0)
        for tick in 1...900 { driver.advance(at: Double(tick) / 30) }
        // Match the renderer workload. An early burst followed by an idle tank
        // would make the late performance measurements misleading.
        for minute in 0..<10 {
            var shots = Set<Int>()
            var low = Array(repeating: 64.0, count: 4)
            var high = Array(repeating: 0.0, count: 4)
            for offset in 1...1800 {
                let tick = 900 + minute * 1800 + offset
                driver.advance(at: Double(tick) / 30)
                for (i, tank) in try XCTUnwrap(driver.latest).tanks.enumerated() {
                    if tank.discharge?.tick == tick { shots.insert(tank.playerIndex) }
                    low[i] = min(low[i], tank.position.x)
                    high[i] = max(high[i], tank.position.x)
                }
            }
            XCTAssertEqual(shots, [1, 2, 3, 4], "Minute \(minute + 1)")
            for i in 0..<4 {
                XCTAssertGreaterThan(high[i] - low[i], 2, "Tank \(i + 1), minute \(minute + 1)")
            }
        }
        XCTAssertEqual(driver.latest?.tick, 18_900)
        XCTAssertNil(driver.latest?.winnerPlayerIndex)
    }

    @MainActor
    func testNormalWorkloadPreservesFogAndNativeBotProgress() throws {
        let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
            classSelections: [1: .medium, 2: .light, 3: .heavy, 4: .medium],
            humanPlayerIndices: [1], randomSeed: 9, map: .canyonPass)
        defer { driver.stop() }
        let first = try XCTUnwrap(driver.latest)
        XCTAssertFalse(driver.benchmarking)
        XCTAssertLessThan(first.visibleTileIndicesByPlayer[1]?.count ?? 4096, 4096)
        XCTAssertTrue(first.tanks.allSatisfy { $0.invulnerabilityTicksRemaining < 10_000 })
        driver.ready = true
        driver.advance(at: 0)
        for tick in 1...150 { driver.advance(at: Double(tick) / 30) }
        let last = try XCTUnwrap(driver.latest)
        XCTAssertEqual(last.tick, 150)
        XCTAssertLessThan(last.visibleTileIndicesByPlayer[1]?.count ?? 4096, 4096)
        XCTAssertFalse(driver.benchmarking)
    }
}
