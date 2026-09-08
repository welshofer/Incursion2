import XCTest
@testable import Incursion2

final class TankArenaImpactMaterialTests: XCTestCase {
    private func field(cover: TankArenaTileType? = nil, pillbox: Bool = false) throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(
            terrain: Array(repeating: .groundA, count: 4096), width: 64, height: 64,
            spawnPoints: [.init(x: 8.5, y: 8.5), .init(x: 14.5, y: 8.5),
                          .init(x: 45.5, y: 45.5), .init(x: 54.5, y: 54.5)],
            pickupSpawnPoints: [], pillboxSpawnPoints: [])
        let simulation = try TankArenaSimulation(config: .battlefield, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, battlefield: map)
        var state = simulation.snapshot()
        for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
        state.tanks[0].turretAngle = -.pi / 2
        state.tanks[0].reloadTicksRemaining = 0
        if let cover { state.terrain[8 * 64 + 12] = cover }
        if pillbox {
            state.pillboxes = [.init(id: 80, position: .init(x: 12.5, y: 8.5), turretAngle: 0,
                health: 100, maxHealth: 100, reloadTicksRemaining: 100,
                ownerPlayerIndex: 1, respawnTicksRemaining: 0)]
        }
        simulation.restoreState(from: state)
        var input = TankArenaInputState.idle; input.firing = true
        simulation.setInput(for: 1, input: input)
        for _ in 0..<30 {
            simulation.advanceTick()
            if !simulation.snapshot().impacts.isEmpty { break }
        }
        return simulation
    }

    func testOutgoingVisibleArmorHitSurvivesWithoutPrivateDamageEvents() throws {
        let simulation = try field()
        let view = simulation.playerSnapshot(forPlayerIndex: 1)
        XCTAssertTrue(view.damageEvents.isEmpty)
        XCTAssertEqual(try XCTUnwrap(view.impacts.first).material, .armor)
        XCTAssertLessThan(try XCTUnwrap(view.tanks.first { $0.playerIndex == 2 }).health,
                          try XCTUnwrap(view.tanks.first { $0.playerIndex == 2 }).maxHealth)
        let dynamic = simulation.dynamicSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(dynamic.impacts.first?.material, .armor)
        let encoded = try JSONEncoder().encode(dynamic)
        XCTAssertEqual(try JSONDecoder().decode(TankArenaDynamicSnapshot.self, from: encoded).impacts,
                       dynamic.impacts)
        let victim = simulation.playerSnapshot(forPlayerIndex: 2)
        XCTAssertFalse(victim.damageEvents.isEmpty)
    }

    func testRealShotsClassifyCoverAndPillboxesAsMasonry() throws {
        for cover: TankArenaTileType in [.wall, .rock, .barricade] {
            XCTAssertEqual(try XCTUnwrap(field(cover: cover).playerSnapshot(forPlayerIndex: 1).impacts.first).material,
                           .masonry)
        }
        XCTAssertEqual(try XCTUnwrap(field(pillbox: true).playerSnapshot(forPlayerIndex: 1).impacts.first).material,
                       .masonry)
    }

    func testHiddenHitAndMaterialNeverEnterUninvolvedPlayerSnapshots() throws {
        let simulation = try field()
        XCTAssertEqual(simulation.snapshot().impacts.first?.material, .armor)
        for observer in [3, 4] {
            let view = simulation.playerSnapshot(forPlayerIndex: observer)
            XCTAssertTrue(view.impacts.isEmpty)
            XCTAssertTrue(view.damageEvents.isEmpty)
            XCTAssertFalse(view.tanks.contains { $0.playerIndex == 2 })
            let dynamic = simulation.dynamicSnapshot(forPlayerIndex: observer)
            XCTAssertTrue(dynamic.impacts.isEmpty)
            XCTAssertTrue(dynamic.damageEvents.isEmpty)
            let json = String(decoding: try JSONEncoder().encode(dynamic), as: UTF8.self)
            XCTAssertFalse(json.contains("\"material\":\"armor\""))
        }
    }

    func testLegacyImpactWithoutMaterialDecodesSafely() throws {
        let legacy = Data(#"{"id":1,"type":"cannon","position":{"x":1,"y":2},"lifeTicksRemaining":8}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(TankArenaImpactState.self, from: legacy).material)
    }
}
