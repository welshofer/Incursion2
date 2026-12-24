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

    func testBridgeMaskPreservesVisibilityAndSnapshotOrder() throws {
        let simulation = try TankArenaSimulation(config: .v1, humanPlayerCount: 2,
            arenaWidthTiles: 64, arenaHeightTiles: 64, randomSeed: 27)
        var snapshot = simulation.snapshot()
        let count = snapshot.terrain.count
        XCTAssertEqual(count, 4096)
        var fog = TankArenaFogOfWarModel()
        XCTAssertTrue(fog.visibilityMask().isEmpty)

        var previous = Data()
        let views = [[], [-1, 2, 2, count - 1, count], [3, count - 1], [3, count - 1],
                     Array(0..<count), [], [1, 63, 64, 128]]
        for (tick, visible) in views.enumerated() {
            snapshot.tick = tick
            snapshot.visibleTileIndicesByPlayer[1] = visible
            snapshot.visibleTileIndicesByPlayer[2] = [0]
            fog.ingest(snapshot, playerIndex: 1)
            let expected = Data(snapshot.terrain.indices.map { index -> UInt8 in
                if fog.visibleTileIndices.contains(index) { return 0 }
                return fog.discoveredTileIndices.contains(index) ? 174 : 255
            })
            let mask = fog.visibilityMask()
            XCTAssertEqual(mask, expected, "Mask mismatch at tick \(tick)")
            if tick == 2 {
                XCTAssertEqual(Array(mask.prefix(4)), [255, 255, 174, 0])
                XCTAssertEqual(mask.last, 0)
            }
            if tick == 3 { XCTAssertEqual(mask, previous) }
            if tick == 5 { XCTAssertEqual(mask, Data(repeating: 174, count: count)) }
            previous = mask
        }

        // A caller can sanitize new indices before the terrain array has changed.
        fog.ingestVisibleTileIndices([0, count], tileCount: count + 1)
        XCTAssertEqual(fog.visibilityMask().count, count)
        XCTAssertEqual(fog.visibilityMask().first, 0)
        fog.reset()
        XCTAssertTrue(fog.visibilityMask().isEmpty)
        XCTAssertEqual(previous.count, count)
        XCTAssertEqual(previous[1], 0)
    }

    func testTerrainSharesStorageUntilVisibleChange() throws {
        let simulation = try TankArenaSimulation(config: .v1, humanPlayerCount: 2,
            arenaWidthTiles: 64, arenaHeightTiles: 64, randomSeed: 9)
        var snapshot = simulation.snapshot()
        snapshot.terrain = Array(repeating: .groundA, count: 4096)
        snapshot.tick = 100
        snapshot.visibleTileIndicesByPlayer[1] = [0, 1]
        var fog = TankArenaFogOfWarModel()
        fog.ingest(snapshot, playerIndex: 1)
        let sent = fog.rememberedTerrain
        func stillShared(_ current: [TankArenaTileType]) -> Bool {
            sent.withUnsafeBufferPointer { before in
                current.withUnsafeBufferPointer { after in before.baseAddress == after.baseAddress }
            }
        }

        snapshot.tick += 1
        fog.ingest(snapshot, playerIndex: 1)
        XCTAssertTrue(stillShared(fog.rememberedTerrain))
        snapshot.terrain[1] = .wall
        snapshot.visibleTileIndicesByPlayer[1] = [0, 4095, -1, 4096]
        snapshot.tick += 1
        fog.ingest(snapshot, playerIndex: 1)
        XCTAssertTrue(stillShared(fog.rememberedTerrain))
        XCTAssertEqual(fog.rememberedTerrain[1], .groundA)
        XCTAssertEqual(fog.state(for: 1), .discovered)
        XCTAssertEqual(fog.state(for: 4095), .visible)

        snapshot.visibleTileIndicesByPlayer[1] = [1, 4095]
        fog.ingest(snapshot, playerIndex: 1)
        XCTAssertFalse(stillShared(fog.rememberedTerrain))
        XCTAssertEqual(fog.rememberedTerrain[1], .wall)
        XCTAssertEqual(sent[1], .groundA)
    }

    func testRepeatedVisibilityAndChangingBounds() {
        var fog = TankArenaFogOfWarModel()
        fog.ingestVisibleTileIndices([0, 0, 2, 5, 6, -1, Int.max, Int.min], tileCount: 7)
        let first = fog
        XCTAssertEqual(first.visibleTileIndices, [0, 2, 5, 6])

        // The old set has four entries, but it does not cover the new field.
        fog.ingestVisibleTileIndices([1, 1, 3, 4], tileCount: 4)
        XCTAssertEqual(fog.visibleTileIndices, [1, 3])
        XCTAssertEqual(fog.discoveredTileIndices, [0, 1, 2, 3])
        fog.ingestVisibleTileIndices([2], tileCount: 4)
        XCTAssertEqual(fog.visibleTileIndices, [2])
        XCTAssertEqual(fog.discoveredTileIndices, [0, 1, 2, 3])
        fog.ingestVisibleTileIndices([4, 5, 6], tileCount: 6)
        XCTAssertEqual(fog.discoveredTileIndices, Set(0..<6))
        fog.ingestVisibleTileIndices([], tileCount: 6)
        XCTAssertTrue(fog.visibleTileIndices.isEmpty)
        XCTAssertEqual(fog.discoveredTileIndices, Set(0..<6))
        fog.ingestVisibleTileIndices([1], tileCount: 0)
        XCTAssertEqual(fog, TankArenaFogOfWarModel())
        XCTAssertEqual(first.visibleTileIndices, [0, 2, 5, 6])
        XCTAssertEqual(first.discoveredTileIndices, first.visibleTileIndices)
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
