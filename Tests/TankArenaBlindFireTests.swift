import XCTest
@testable import Incursion2

final class TankArenaBlindFireTests: XCTestCase {
    private func field(targetX: Double = 24.5) throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(terrain: Array(repeating: .groundA, count: 4096),
            width: 64, height: 64, spawnPoints: [.init(x: 8.5, y: 8.5), .init(x: targetX, y: 8.5),
            .init(x: 45.5, y: 45.5), .init(x: 54.5, y: 54.5)], pickupSpawnPoints: [], pillboxSpawnPoints: [])
        let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, humanPlayerIndices: [1, 2, 3, 4], battlefield: map)
        var state = simulation.snapshot()
        for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
        state.tanks[0].turretAngle = -.pi / 2; state.tanks[0].reloadTicksRemaining = 0
        simulation.restoreState(from: state)
        return simulation
    }

    private func fire(_ simulation: TankArenaSimulation) {
        var input = TankArenaInputState.idle; input.firing = true
        simulation.setInput(for: 1, input: input); simulation.advanceTick()
        simulation.setInput(for: 1, input: .idle)
    }

    func testAllClassesDamageHiddenTankWithActualRangeAndArmorApplied() throws {
        for tankClass in TankClass.allCases {
            let simulation = try field(); var state = simulation.snapshot()
            state.tanks[0].tankClass = tankClass; state.tanks[1].bodyAngle = 0
            simulation.restoreState(from: state)
            XCTAssertEqual(simulation.playerSnapshot(forPlayerIndex: 1).tanks.map(\.playerIndex), [1])
            fire(simulation)
            var sawHiddenShell = false
            for _ in 0..<90 {
                let full = simulation.snapshot(), visible = simulation.playerSnapshot(forPlayerIndex: 1)
                sawHiddenShell = sawHiddenShell || (!full.projectiles.isEmpty && visible.projectiles.isEmpty)
                if full.projectiles.isEmpty { break }
                simulation.advanceTick()
            }
            let tuning = try XCTUnwrap(Incursion2Battlefield.config.classTuning[tankClass])
            let damage = TankArenaCombat.damageWithFalloff(baseDamage: tuning.damagePerShot,
                distance: 16 - 0.68, maxRange: 22, physics: Incursion2Battlefield.config.physics)
            XCTAssertEqual(simulation.snapshot().tanks[1].health, state.tanks[1].health - damage)
            XCTAssertTrue(sawHiddenShell)
            XCTAssertEqual(simulation.playerSnapshot(forPlayerIndex: 1).tanks.map(\.playerIndex), [1])
        }
    }

    func testBlindShotCanDamageAndCapturePillboxWithoutRevealingIt() throws {
        let simulation = try field(targetX: 50); var state = simulation.snapshot()
        state.pillboxes = [.init(id: 901, position: .init(x: 24.5, y: 8.5), turretAngle: 0,
            health: 1, maxHealth: 100, reloadTicksRemaining: 1000, ownerPlayerIndex: 0, respawnTicksRemaining: 0)]
        simulation.restoreState(from: state); fire(simulation)
        for _ in 0..<90 {
            guard try XCTUnwrap(simulation.snapshot().pillboxes.first).health > 0 else { break }
            simulation.advanceTick()
        }
        let pillbox = try XCTUnwrap(simulation.snapshot().pillboxes.first)
        XCTAssertEqual(pillbox.health, 0); XCTAssertEqual(pillbox.ownerPlayerIndex, 1)
        XCTAssertGreaterThan(pillbox.respawnTicksRemaining, 0)
        XCTAssertTrue(simulation.playerSnapshot(forPlayerIndex: 1).pillboxes.isEmpty)
    }

    func testMaximumRangePreventsBombardingDistantTargetsForEveryClass() throws {
        for tankClass in TankClass.allCases {
            let simulation = try field(targetX: 32.5); var state = simulation.snapshot()
            state.tanks[0].tankClass = tankClass; simulation.restoreState(from: state)
            fire(simulation)
            var travelled = 0.0
            for _ in 0..<100 {
                guard let shell = simulation.snapshot().projectiles.first else { break }
                travelled = max(travelled, shell.distanceTravelled ?? 0)
                XCTAssertLessThanOrEqual(shell.position.x, 30.5)
                simulation.advanceTick()
            }
            XCTAssertGreaterThan(travelled, 21, "Shell should reach almost all of its 22-tile range")
            XCTAssertTrue(simulation.snapshot().projectiles.isEmpty)
            XCTAssertEqual(simulation.snapshot().tanks[1].health, state.tanks[1].health)
        }
    }

    func testSweptShotHitsNearestBodyBeforeWallRegardlessOfPlayerOrder() throws {
        let simulation = try field(targetX: 20.5); var state = simulation.snapshot()
        state.tanks[2].position = .init(x: 14.5, y: 8.5)
        state.terrain[8 * 64 + 22] = .rock
        state.projectiles = [.init(id: 90, ownerPlayerIndex: 1, position: .init(x: 11.5, y: 8.5),
            velocity: .init(x: 14, y: 0), damage: 30, impactType: .cannon, lifeTicksRemaining: 50, bouncesRemaining: 0)]
        simulation.restoreState(from: state); simulation.advanceTick()
        XCTAssertLessThan(simulation.snapshot().tanks[2].health, state.tanks[2].health)
        XCTAssertEqual(simulation.snapshot().tanks[1].health, state.tanks[1].health)
        XCTAssertEqual(try XCTUnwrap(simulation.snapshot().impacts.first).position.x, 14.5 - 0.68, accuracy: 0.00001)
    }

    func testPillboxStopsFastRoundBeforeTankAndProtectedTankStillStopsShells() throws {
        for pillbox in [true, false] {
            let simulation = try field(targetX: 20.5); var state = simulation.snapshot()
            if pillbox {
                state.pillboxes = [.init(id: 901, position: .init(x: 14.5, y: 8.5), turretAngle: 0,
                    health: 100, maxHealth: 100, reloadTicksRemaining: 1000, ownerPlayerIndex: 0, respawnTicksRemaining: 0)]
            } else {
                state.tanks[2].position = .init(x: 14.5, y: 8.5)
                state.tanks[2].invulnerabilityTicksRemaining = 1000
            }
            state.projectiles = [.init(id: 90, ownerPlayerIndex: 1, position: .init(x: 11.5, y: 8.5),
                velocity: .init(x: 14, y: 0), damage: 30, impactType: .cannon, lifeTicksRemaining: 50, bouncesRemaining: 0)]
            simulation.restoreState(from: state); simulation.advanceTick()
            XCTAssertTrue(simulation.snapshot().projectiles.isEmpty)
            XCTAssertEqual(simulation.snapshot().tanks[1].health, state.tanks[1].health)
            if pillbox { XCTAssertLessThan(try XCTUnwrap(simulation.snapshot().pillboxes.first).health, 100) }
            else { XCTAssertEqual(simulation.snapshot().tanks[2].health, state.tanks[2].health) }
        }
    }

    func testMuzzleSweepHitsTouchingEnemyAndPreservesKillCredit() throws {
        let simulation = try field(targetX: 9.95); var state = simulation.snapshot()
        state.tanks[0].tankClass = .light; state.tanks[1].tankClass = .light
        state.tanks[1].health = 1
        simulation.restoreState(from: state); fire(simulation)
        XCTAssertEqual(simulation.snapshot().tanks[1].health, 0)
        XCTAssertEqual(simulation.snapshot().tanks[0].kills, 1)
        XCTAssertTrue(simulation.snapshot().projectiles.isEmpty)
    }
}
