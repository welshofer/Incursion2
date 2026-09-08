import XCTest
@testable import Incursion2

final class TankArenaBotObjectiveTests: XCTestCase {
    private func field() throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(terrain: Array(repeating: .groundA, count: 4096),
            width: 64, height: 64, spawnPoints: [.init(x: 50.5, y: 50.5), .init(x: 8.5, y: 8.5),
            .init(x: 40.5, y: 50.5), .init(x: 50.5, y: 40.5)], pickupSpawnPoints: [], pillboxSpawnPoints: [])
        let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: 3,
            arenaWidthTiles: 64, arenaHeightTiles: 64, humanPlayerIndices: [1, 3, 4], battlefield: map)
        var state = simulation.snapshot()
        state.pillboxes = [.init(id: 901, position: .init(x: 17.5, y: 8.5), turretAngle: 0,
            health: 1, maxHealth: 100, reloadTicksRemaining: 1000, ownerPlayerIndex: 0, respawnTicksRemaining: 0)]
        state.tanks[1].bodyAngle = -.pi / 2
        state.tanks[1].turretAngle = -.pi / 2
        simulation.restoreState(from: state)
        return simulation
    }

    func testRuntimeBotApproachesCapturesHoldsThenResumesPatrol() throws {
        let simulation = try field()
        let initial = simulation.snapshot().tanks[1].position
        var captured = false
        for _ in 0..<240 {
            simulation.advanceTick()
            if simulation.snapshot().pillboxes[0].ownerPlayerIndex == 2 { captured = true; break }
        }
        XCTAssertTrue(captured)
        let capturePosition = simulation.snapshot().tanks[1].position
        XCTAssertGreaterThan((capturePosition - initial).length, 1)
        for _ in 0..<45 { simulation.advanceTick() }
        let held = simulation.snapshot().tanks[1].position
        XCTAssertLessThan((held - capturePosition).length, 1)
        // Allow the real slow hull to turn around and accelerate after the hold.
        for _ in 0..<300 { simulation.advanceTick() }
        XCTAssertGreaterThan((simulation.snapshot().tanks[1].position - held).length, 1)
    }

    func testRuntimeWoundedBotAbandonsCaptureAndMovesAway() throws {
        let simulation = try field()
        for _ in 0..<8 { simulation.advanceTick() }
        var state = simulation.snapshot()
        state.tanks[1].health = 10
        let initialDistance = (state.tanks[1].position - state.pillboxes[0].position).length
        simulation.restoreState(from: state)
        // A heavy hull takes six seconds to turn 180 degrees before accelerating.
        for _ in 0..<300 { simulation.advanceTick() }
        let result = simulation.snapshot()
        XCTAssertEqual(result.pillboxes[0].ownerPlayerIndex, 0)
        XCTAssertGreaterThan((result.tanks[1].position - result.pillboxes[0].position).length, initialDistance + 1)
    }

    func testObjectiveMemoryDoesNotRefreshThroughFogAndUnreachableApproachIsRejected() throws {
        let simulation = try field()
        let state = simulation.snapshot(), tank = state.tanks[1]
        var terrain = state.terrain
        for row in 0..<64 { for col in 12...14 { terrain[row * 64 + col] = .wall } }
        var memory = TankArenaBotMemory(), rng: UInt64 = 44
        func choose(_ observed: [TankArenaPillboxState], tick: Int) -> TankArenaInputState {
            TankArenaBotAI.computeBotInput(botTank: tank, memory: &memory, allTanks: [2: tank],
                pickups: [], observedObjectives: observed, terrain: terrain,
                arenaWidth: 64, arenaHeight: 64, tick: tick, visionRange: 10,
                config: Incursion2Battlefield.config, hasLineOfSight: { _, _ in true },
                findPath: { from, to in
                    TankArenaPathfinder.findPath(from: from, to: to, terrain: terrain,
                        width: 64, height: 64, currentTick: tick,
                        hullRadius: TankArenaCollision.hullRadius(for: tank.tankClass))
                }, rng: &rng)
        }
        let input = choose(state.pillboxes, tick: 1)
        XCTAssertEqual(input.move, .zero)
        XCTAssertEqual(memory.state, .patrol)
        XCTAssertEqual(memory.knownObjectives[901]?.ownerPlayerIndex, 0)
        _ = choose([], tick: 100)
        XCTAssertEqual(memory.knownObjectives[901]?.ownerPlayerIndex, 0)
        var observed = state.pillboxes; observed[0].ownerPlayerIndex = 3
        _ = choose(observed, tick: 200)
        XCTAssertEqual(memory.knownObjectives[901]?.ownerPlayerIndex, 3)
    }
}
