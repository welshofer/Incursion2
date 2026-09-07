import XCTest
@testable import Incursion2

final class TankArenaVehicleCollisionTests: XCTestCase {
    private func field() throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(terrain: Array(repeating: .groundA, count: 4096),
            width: 64, height: 64, spawnPoints: [.init(x: 8.5, y: 8.5), .init(x: 11.5, y: 8.5),
            .init(x: 45.5, y: 45.5), .init(x: 54.5, y: 54.5)], pickupSpawnPoints: [], pillboxSpawnPoints: [])
        return try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, humanPlayerIndices: [1, 2, 3, 4], battlefield: map)
    }

    private func separation(_ tanks: [TankArenaTankState]) -> Double {
        TankArenaCollision.hullRadius(for: tanks[0].tankClass) + TankArenaCollision.hullRadius(for: tanks[1].tankClass)
    }

    private func drive(_ simulation: TankArenaSimulation, ticks: Int, first: Double = 1, second: Double = 0) {
        for _ in 0..<ticks {
            var a = TankArenaInputState.idle; a.throttle = first
            var b = TankArenaInputState.idle; b.throttle = second
            simulation.setInput(for: 1, input: a); simulation.setInput(for: 2, input: b)
            simulation.advanceTick()
            let tanks = simulation.snapshot().tanks
            if tanks[0].isAlive && tanks[1].isAlive {
                XCTAssertGreaterThanOrEqual((tanks[0].position - tanks[1].position).length,
                    separation(tanks) - 0.00001)
            }
        }
    }

    func testEveryClassStopsAtAStationaryTankWithoutPushingThroughIt() throws {
        for first in TankClass.allCases {
            for second in TankClass.allCases {
                let simulation = try field(); var state = simulation.snapshot()
                state.tanks[0].tankClass = first; state.tanks[1].tankClass = second
                state.tanks[0].bodyAngle = -.pi / 2
                simulation.restoreState(from: state)
                drive(simulation, ticks: 150)
                let tanks = simulation.snapshot().tanks
                XCTAssertEqual(tanks[1].position, state.tanks[1].position)
                XCTAssertLessThan(tanks[0].position.x, tanks[1].position.x)
                XCTAssertEqual((tanks[0].position - tanks[1].position).length, separation(tanks), accuracy: 0.02)
            }
        }
    }

    func testHeadOnTanksCanReverseAwayAfterContact() throws {
        let simulation = try field(); var state = simulation.snapshot()
        state.tanks[0].bodyAngle = -.pi / 2; state.tanks[1].bodyAngle = .pi / 2
        simulation.restoreState(from: state)
        drive(simulation, ticks: 120, second: 1)
        let contact = simulation.snapshot().tanks
        XCTAssertLessThan(contact[0].position.x, contact[1].position.x)
        drive(simulation, ticks: 90, first: -1, second: -1)
        let after = simulation.snapshot().tanks
        XCTAssertGreaterThan((after[0].position - after[1].position).length, separation(after) + 0.5)
    }

    func testGlancingContactSlidesAroundTankButCannotPushIntoTerrain() throws {
        for wall in [false, true] {
            let simulation = try field(); var state = simulation.snapshot()
            state.tanks[0].position.y = 9.5; state.tanks[0].bodyAngle = -.pi / 2
            if wall { for x in 5...18 { state.terrain[10 * 64 + x] = .wall } }
            simulation.restoreState(from: state)
            drive(simulation, ticks: 200)
            let tank = simulation.snapshot().tanks[0]
            XCTAssertFalse(TankArenaCollision.isBlocked(tank.position, radius: 0.46,
                width: 64, height: 64, terrain: state.terrain))
            if wall { XCTAssertLessThan(tank.position.x, state.tanks[1].position.x) }
            else { XCTAssertGreaterThan(tank.position.x, state.tanks[1].position.x + 1) }
        }
    }

    func testDestroyedTanksDoNotBlockAndOccupiedSpawnsChooseFreeGround() throws {
        let simulation = try field(); var state = simulation.snapshot()
        state.tanks[0].bodyAngle = -.pi / 2
        state.tanks[1].health = 0; state.tanks[1].respawnTicksRemaining = 1000
        simulation.restoreState(from: state); drive(simulation, ticks: 180)
        XCTAssertGreaterThan(simulation.snapshot().tanks[0].position.x, state.tanks[1].position.x)
        state.tanks[0].health = 0; state.tanks[0].respawnTicksRemaining = 1
        state.tanks[1].health = 100; state.tanks[1].respawnTicksRemaining = 0
        state.tanks[1].position = .init(x: 8.5, y: 8.5)
        simulation.restoreState(from: state); simulation.advanceTick()
        let tanks = simulation.snapshot().tanks
        XCTAssertTrue(tanks[0].isAlive)
        XCTAssertEqual(tanks[1].position, state.tanks[1].position)
        XCTAssertGreaterThanOrEqual((tanks[0].position - tanks[1].position).length, separation(tanks))
    }
}
