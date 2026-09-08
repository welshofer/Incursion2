import XCTest
import CryptoKit
import Darwin
@testable import Incursion2

final class TankArenaSnapshotReuseTests: XCTestCase {
    private func field() throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(terrain: Array(repeating: .groundA, count: 4096), width: 64, height: 64,
            spawnPoints: [.init(x: 8.5, y: 8.5), .init(x: 11.5, y: 8.5), .init(x: 45.5, y: 45.5), .init(x: 8.5, y: 18.5)],
            pickupSpawnPoints: [], pillboxSpawnPoints: [])
        return try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, humanPlayerIndices: [1, 2, 3, 4], battlefield: map)
    }

    func testMultiRecipientReferenceAndPrivacy() throws {
        let simulation = try field()
        var state = simulation.snapshot()
        state.mines = (1...4).map { .init(id: $0, ownerPlayerIndex: $0, position: state.tanks[$0 - 1].position,
            armTicksRemaining: 100, lifeTicksRemaining: 1000) }
        for i in state.tanks.indices { state.tanks[i].reloadTicksRemaining = 10 + i }
        simulation.restoreState(from: state)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        var reference = Data()
        for _ in 0..<8 {
            for player in [4, 2, 1, 3] {
                var view = simulation.playerSnapshot(forPlayerIndex: player)
                XCTAssertEqual(view.randomState, 0)
                XCTAssertEqual(view.stateChecksum, 0)
                XCTAssertEqual(Set(view.visibleTileIndicesByPlayer.keys), [player])
                XCTAssertEqual(Set(view.reloadProgressByPlayerIndex.keys), [player])
                XCTAssertTrue(view.mines.allSatisfy { $0.ownerPlayerIndex == player })
                XCTAssertFalse(view.tanks.contains { player != 3 && $0.playerIndex == 3 })
                XCTAssertEqual(view, simulation.playerSnapshot(forPlayerIndex: player))
                view.lastKnownEnemyPositions.sort { $0.playerIndex < $1.playerIndex }
                reference.append(try encoder.encode(view))
                reference.append(try encoder.encode(simulation.dynamicSnapshot(forPlayerIndex: player)))
            }
            simulation.advanceTick()
        }
        // Captured from the pre-cache implementation at 09d5557, with the same
        // four recipients and eight ticks (both full and dynamic wire views).
        XCTAssertEqual(SHA256.hash(data: reference).description,
            "SHA256 digest: 14fa70d2a2976f598d291d18493dc7d21c93c0810bf4957f49d0cc98d3e1d82c")
        XCTAssertEqual(simulation.commonSnapshotBuildCount, 9)
        XCTAssertEqual(simulation.diagnosticChecksumBuildCount, 1)
    }

    func testSameTickAdministrationAndReturnedValueIsolation() throws {
        let simulation = try field()
        let before = simulation.playerSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(simulation.commonSnapshotBuildCount, 1)
        simulation.setInput(for: 1, input: .idle)
        XCTAssertEqual(simulation.playerSnapshot(forPlayerIndex: 1), before)
        XCTAssertEqual(simulation.commonSnapshotBuildCount, 1)
        simulation.convertPlayerToBot(2)
        XCTAssertEqual(simulation.playerSnapshot(forPlayerIndex: 1).players[2], .bot)
        var state = simulation.snapshot()
        state.tanks[0].health -= 1
        state.terrain[0] = .wall
        simulation.restoreState(from: state)
        let after = simulation.playerSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(simulation.commonSnapshotBuildCount, 3)
        XCTAssertEqual(after.tick, before.tick)
        XCTAssertEqual(after.tanks.first?.health, (before.tanks.first?.health ?? 0) - 1)
        XCTAssertEqual(after.terrain[0], .wall)
        XCTAssertEqual(before.players[2], .human)
        XCTAssertEqual(simulation.snapshot().stateChecksum, simulation.computeStateChecksum())
    }

    func testFourRecipientSnapshotCPU() throws {
        let simulation = try field()
        for _ in 0..<5 { simulation.advanceTick() }
        let start = clock()
        var consumed = 0
        for _ in 0..<2000 {
            for player in 1...4 {
                let view = simulation.playerSnapshot(forPlayerIndex: player)
                consumed += view.tanks.count + view.visibleTileIndicesByPlayer.count
            }
        }
        let cpu = Double(clock() - start) / Double(CLOCKS_PER_SEC)
        XCTAssertGreaterThan(consumed, 0)
        XCTAssertEqual(simulation.commonSnapshotBuildCount, 1)
        XCTAssertEqual(simulation.diagnosticChecksumBuildCount, 0)
        print("PERF-2 CPU seconds for 8000 recipient views: \(cpu); consumed: \(consumed)")
    }
}
