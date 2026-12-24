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

    func testVisibilityMembershipAtEveryTileBeforeAndAfterRadarExpires() throws {
        let simulation = try field()
        var state = simulation.snapshot()
        // IDs identify cell centers, so the full ordered list of visible
        // impact IDs must exactly match the authoritative visibility array.
        state.impacts = (0..<4096).map { index in
            let point = TankArenaVector2(x: Double(index % 64) + 0.5, y: Double(index / 64) + 0.5)
            return TankArenaImpactState(id: index, type: .bullet, position: point, lifeTicksRemaining: 3)
        }
        for x in [-0.1, 64.0] {
            state.impacts.append(.init(id: state.impacts.count, type: .bullet,
                position: .init(x: x, y: 1.5), lifeTicksRemaining: 3))
        }
        state.tanks[2].health = 0
        state.tanks[2].respawnTicksRemaining = 30
        state.radarPings = [
            .init(id: 1, ownerPlayerIndex: 1, position: .init(x: 63.5, y: 63.5), radiusTiles: 1, lifeTicksRemaining: 1),
            .init(id: 2, ownerPlayerIndex: 4, position: .init(x: 32, y: 32), radiusTiles: 64, lifeTicksRemaining: 1)
        ]
        simulation.restoreState(from: state)

        for active in [true, false] {
            let cached = simulation.snapshot().visibleTileIndicesByPlayer
            XCTAssertEqual(cached[1]?.contains(4095), active)
            XCTAssertEqual(cached[4]?.count == 4096, active)
            XCTAssertEqual(cached[3], [])
            XCTAssertNil(cached[9])
            for player in [4, 1, 3, 9, 2] {
                let expected = cached[player] ?? []
                XCTAssertEqual(expected, Set(expected).sorted())
                var full = simulation.playerSnapshot(forPlayerIndex: player)
                var delta = simulation.dynamicSnapshot(forPlayerIndex: player)
                XCTAssertEqual(full.visibleTileIndicesByPlayer, [player: expected])
                XCTAssertEqual(delta.visibleTileIndices, expected)
                XCTAssertEqual(full.impacts.map(\.id), expected)
                XCTAssertEqual(delta.impacts.map(\.id), expected)

                full.visibleTileIndicesByPlayer[player]?.append(-1)
                delta.visibleTileIndices.append(-2)
                XCTAssertEqual(simulation.playerSnapshot(forPlayerIndex: player).visibleTileIndicesByPlayer, [player: expected])
                XCTAssertEqual(simulation.snapshot().visibleTileIndicesByPlayer, cached)
            }
            simulation.advanceTick()
        }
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
