import XCTest
@testable import Incursion2

final class TankArenaFogRegressionTests: XCTestCase {
    func testFogTransitionsHiddenDiscoveredVisible() {
        var fog = TankArenaFogOfWarModel()

        fog.ingestVisibleTileIndices(Set([2, 3]), tileCount: 16)
        XCTAssertEqual(fog.state(for: 2), .visible)
        XCTAssertEqual(fog.state(for: 3), .visible)
        XCTAssertEqual(fog.state(for: 4), .hidden)

        fog.ingestVisibleTileIndices(Set([3]), tileCount: 16)
        XCTAssertEqual(fog.state(for: 3), .visible)
        XCTAssertEqual(fog.state(for: 2), .discovered)
        XCTAssertEqual(fog.state(for: 4), .hidden)
    }

    func testFogSanitizesOutOfBoundsTiles() {
        var fog = TankArenaFogOfWarModel()
        fog.ingestVisibleTileIndices(Set([-5, 1, 2, 999]), tileCount: 8)

        XCTAssertEqual(fog.visibleTileIndices, Set([1, 2]))
        XCTAssertEqual(fog.discoveredTileIndices, Set([1, 2]))

        fog.sanitize(forTileCount: 2)
        XCTAssertEqual(fog.visibleTileIndices, Set([1]))
        XCTAssertEqual(fog.discoveredTileIndices, Set([1]))
    }

    func testTimelineGuardResetsOnTickRestart() {
        XCTAssertTrue(TankArenaTimelineGuard.shouldResetFogMemory(previousTick: 400, newTick: 0))
        XCTAssertTrue(TankArenaTimelineGuard.shouldResetFogMemory(previousTick: 300, newTick: 100))
        XCTAssertFalse(TankArenaTimelineGuard.shouldResetFogMemory(previousTick: 120, newTick: 121))
    }

    func testTimelineGuardRefreshesMinimapOnTickReset() {
        XCTAssertTrue(TankArenaTimelineGuard.shouldRefreshMinimapTexture(lastTerrainUpdateTick: -1, snapshotTick: 0))
        XCTAssertTrue(TankArenaTimelineGuard.shouldRefreshMinimapTexture(lastTerrainUpdateTick: 200, snapshotTick: 0))
        XCTAssertFalse(TankArenaTimelineGuard.shouldRefreshMinimapTexture(lastTerrainUpdateTick: 100, snapshotTick: 105))
        XCTAssertTrue(TankArenaTimelineGuard.shouldRefreshMinimapTexture(lastTerrainUpdateTick: 100, snapshotTick: 110))
    }
}
