import XCTest
@testable import Incursion2

final class TankArenaSimulationInvariantTests: XCTestCase {
    private struct LCG {
        var state: UInt64

        mutating func nextUInt64() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }

        mutating func nextUnit() -> Double {
            Double(nextUInt64() & 0xFFFF_FFFF) / Double(UInt32.max)
        }

        mutating func nextSignedUnit() -> Double {
            (nextUnit() * 2.0) - 1.0
        }

        mutating func chance(_ probability: Double) -> Bool {
            nextUnit() < probability
        }
    }

    func testOneVsOneLongRunInvariants() throws {
        let simulation = try TankArenaSimulation(
            config: .v1,
            humanPlayerCount: 2,
            arenaWidthTiles: 64,
            arenaHeightTiles: 64,
            randomSeed: 0xA11CE
        )
        try runInvariantSweep(simulation: simulation, humanPlayers: [1, 2], ticks: 900, seed: 0x1234)
    }

    func testFourPlayerLongRunInvariants() throws {
        let simulation = try TankArenaSimulation(
            config: .v1,
            humanPlayerCount: 4,
            arenaWidthTiles: 72,
            arenaHeightTiles: 72,
            randomSeed: 0xBEEF
        )
        try runInvariantSweep(simulation: simulation, humanPlayers: [1, 2, 3, 4], ticks: 900, seed: 0x5678)
    }

    private func runInvariantSweep(
        simulation: TankArenaSimulation,
        humanPlayers: [Int],
        ticks: Int,
        seed: UInt64
    ) throws {
        var rng = LCG(state: seed)
        var fogModel = TankArenaFogOfWarModel()

        for _ in 0 ..< ticks {
            for playerIndex in humanPlayers {
                simulation.setInput(for: playerIndex, input: randomInput(rng: &rng))
            }

            simulation.advanceTick()
            let snapshot = simulation.snapshot(forPlayerIndex: humanPlayers[0])
            let width = Int(snapshot.arenaSize.x)
            let height = Int(snapshot.arenaSize.y)
            let expectedTiles = width * height

            XCTAssertEqual(snapshot.terrain.count, expectedTiles, "Terrain count mismatch at tick \(snapshot.tick)")

            for tank in snapshot.tanks where tank.isAlive {
                let tile = simulation.tileTypeAtPosition(tank.position)
                XCTAssertTrue(tile.isPassable, "Alive tank \(tank.id) is inside impassable tile at tick \(snapshot.tick)")
            }

            for (_, visibleIndices) in snapshot.visibleTileIndicesByPlayer {
                for idx in visibleIndices {
                    XCTAssertGreaterThanOrEqual(idx, 0, "Negative visible index at tick \(snapshot.tick)")
                    XCTAssertLessThan(idx, expectedTiles, "Visible index out of bounds at tick \(snapshot.tick)")
                }
            }

            let localVisible = Set(snapshot.visibleTileIndicesByPlayer[humanPlayers[0]] ?? [])
            fogModel.ingestVisibleTileIndices(localVisible, tileCount: expectedTiles)
            XCTAssertTrue(fogModel.discoveredTileIndices.isSuperset(of: fogModel.visibleTileIndices))
        }
    }

    private func randomInput(rng: inout LCG) -> TankArenaInputState {
        TankArenaInputState(
            move: .zero,
            aim: .zero,
            throttle: rng.nextSignedUnit(),
            hullTurn: rng.nextSignedUnit(),
            turretTurn: rng.nextSignedUnit(),
            firing: rng.chance(0.35),
            abilityActivated: rng.chance(0.06),
            dropMine: rng.chance(0.03)
        )
    }
}
