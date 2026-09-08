import XCTest
@testable import Incursion2

final class TankArenaBenchmarkWorkloadTests: XCTestCase {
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
