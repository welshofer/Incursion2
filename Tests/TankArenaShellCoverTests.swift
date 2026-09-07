import XCTest
@testable import Incursion2

final class TankArenaShellCoverTests: XCTestCase {
    private func field() throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(
            terrain: Array(repeating: .groundA, count: 64 * 64), width: 64, height: 64,
            spawnPoints: [.init(x: 8.5, y: 8.5), .init(x: 14.5, y: 8.5),
                          .init(x: 45.5, y: 45.5), .init(x: 54.5, y: 54.5)],
            pickupSpawnPoints: [], pillboxSpawnPoints: [])
        let simulation = try TankArenaSimulation(config: .battlefield, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, battlefield: map)
        var state = simulation.snapshot()
        for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
        simulation.restoreState(from: state)
        return simulation
    }

    func testSolidCoverConsumesLegacyBouncingShellBeforeItCanHitTankBeyondWall() throws {
        for cover: TankArenaTileType in [.wall, .rock, .barricade] {
            let simulation = try field()
            var state = simulation.snapshot()
            state.terrain[8 * 64 + 12] = cover
            // Cross an entire tile in one tick, with old replay bounce counters still set.
            state.projectiles = [.init(id: 90, ownerPlayerIndex: 1, position: .init(x: 11.5, y: 8.5),
                velocity: .init(x: 3, y: 0), damage: 30, impactType: .bullet,
                lifeTicksRemaining: 50, bouncesRemaining: 2)]
            simulation.restoreState(from: state)
            simulation.advanceTick()
            let result = simulation.snapshot()
            XCTAssertTrue(result.projectiles.isEmpty, "\(cover)")
            XCTAssertEqual(result.tanks[1].health, state.tanks[1].health)
            XCTAssertFalse(result.impacts.contains { $0.type == .ricochet })
            let impact = try XCTUnwrap(result.impacts.first)
            XCTAssertEqual(impact.position.x, 12, accuracy: 0.00001)
            for _ in 0..<10 { simulation.advanceTick() }
            XCTAssertEqual(simulation.snapshot().tanks[1].health, state.tanks[1].health)
        }
    }

    func testMuzzleCannotSpawnRoundThroughAdjacentCoverForAnyTankClass() throws {
        for tankClass in TankClass.allCases {
            let simulation = try field()
            var state = simulation.snapshot()
            state.tanks[0].tankClass = tankClass
            state.tanks[0].position = .init(x: 11.5, y: 8.5)
            state.tanks[0].turretAngle = -.pi / 2
            state.tanks[0].reloadTicksRemaining = 0
            state.terrain[8 * 64 + 12] = .rock
            simulation.restoreState(from: state)
            var input = TankArenaInputState.idle; input.firing = true
            simulation.setInput(for: 1, input: input); simulation.advanceTick()
            XCTAssertTrue(simulation.snapshot().projectiles.isEmpty)
            XCTAssertEqual(try XCTUnwrap(simulation.snapshot().impacts.first).position.x, 12, accuracy: 0.00001)
        }
    }

    func testUnobstructedRoundStillDamagesTank() throws {
        let simulation = try field()
        var state = simulation.snapshot()
        state.projectiles = [.init(id: 90, ownerPlayerIndex: 1, position: .init(x: 13.5, y: 8.5),
            velocity: .init(x: 1, y: 0), damage: 30, impactType: .cannon,
            lifeTicksRemaining: 50, bouncesRemaining: 0)]
        simulation.restoreState(from: state); simulation.advanceTick()
        XCTAssertLessThan(simulation.snapshot().tanks[1].health, state.tanks[1].health)
        XCTAssertTrue(simulation.snapshot().projectiles.isEmpty)
    }

    func testGridTraversalInBothDirectionsAndAlongDiagonal() throws {
        var terrain = Array(repeating: TankArenaTileType.groundA, count: 64 * 64)
        terrain[12 * 64 + 12] = .wall
        let rays: [(TankArenaVector2, TankArenaVector2)] = [(.init(x: 8.5, y: 8.5), .init(x: 16.5, y: 16.5)),
                             (.init(x: 16.5, y: 16.5), .init(x: 8.5, y: 8.5)),
                             (.init(x: 12.5, y: 8.5), .init(x: 12.5, y: 16.5))]
        for (start, end) in rays {
            let impact = try XCTUnwrap(TankArenaCollision.firstShellObstacle(from: start, to: end,
                width: 64, height: 64, terrain: terrain))
            XCTAssertEqual(Int(floor(impact.x)), 12); XCTAssertEqual(Int(floor(impact.y)), 12)
        }
        XCTAssertNil(TankArenaCollision.firstShellObstacle(from: .init(x: 8, y: 8), to: .init(x: 8, y: 8),
            width: 64, height: 64, terrain: terrain))
    }

    func testIncursion2FiredRoundsUseDoubleSpeedWithClassReloadsPreserved() throws {
        for tankClass in TankClass.allCases {
            let baseline = try XCTUnwrap(TankArenaV1Config.battlefield.classTuning[tankClass])
            let tuning = try XCTUnwrap(Incursion2Battlefield.config.classTuning[tankClass])
            XCTAssertEqual(tuning.projectileSpeedTilesPerSecond, baseline.projectileSpeedTilesPerSecond * 2)
            XCTAssertEqual(tuning.reloadSeconds, baseline.reloadSeconds)
            let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config,
                humanPlayerCount: 4, arenaWidthTiles: 64, arenaHeightTiles: 64,
                humanPlayerIndices: [1, 2, 3, 4], battlefield: Incursion2Battlefield.generate())
            var state = simulation.snapshot()
            state.terrain = Array(repeating: .groundA, count: 64 * 64)
            state.tanks[0].tankClass = tankClass; state.tanks[0].turretAngle = 0
            state.tanks[0].reloadTicksRemaining = 0
            simulation.restoreState(from: state)
            var input = TankArenaInputState.idle; input.firing = true
            simulation.setInput(for: 1, input: input); simulation.advanceTick()
            let shell = try XCTUnwrap(simulation.snapshot().projectiles.first { $0.ownerPlayerIndex == 1 })
            XCTAssertEqual(shell.velocity.length * 30, tuning.projectileSpeedTilesPerSecond, accuracy: 0.00001)
        }
    }
}
