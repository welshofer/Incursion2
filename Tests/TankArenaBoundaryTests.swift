import XCTest
@testable import Incursion2

final class TankArenaBoundaryTests: XCTestCase {
    func testCompressedExpansionAndCorruptStreamsAreRejected() throws {
        let seed = try XCTUnwrap(TankArenaMessageSerializer.encode([1, 2], type: .input))
        var bomb = seed.prefix(10)
        bomb.append(try (Data(repeating: 65, count: 4_000_000) as NSData).compressed(using: .lz4) as Data)
        XCTAssertLessThan(bomb.count, 280_000)
        XCTAssertNil(TankArenaMessageSerializer.decode(data: bomb))
        var corrupt = seed.prefix(10); corrupt.append(Data(repeating: 0xFF, count: 100))
        XCTAssertNil(TankArenaMessageSerializer.decode(data: corrupt))
        XCTAssertNotNil(TankArenaMessageSerializer.decode(data: seed))
    }

    func testDimensionsRejectFiniteOverflowAndFractionsBeforeConversion() {
        for value in [Double.greatestFiniteMagnitude, Double(Int.max), Double.nan, .infinity, -1, 0, 64.5, 513] {
            XCTAssertNil(TankArenaNetworkLimits.dimensions(.init(x: value, y: 64)))
            XCTAssertNil(TankArenaNetworkLimits.dimensions(.init(x: 64, y: value)))
        }
        XCTAssertEqual(TankArenaNetworkLimits.dimensions(.init(x: 64, y: 64))?.0, 64)
    }

    func testEarnedMineInventorySurvivesHostClientEncodingAndSpending() throws {
        for count in 4...6 {
            let simulation = try field()
            var host = simulation.snapshot()
            host.tanks[0].minesRemaining = TankArenaNetworkLimits.mineInventory(count, carryCap: 6)
            let packet = try XCTUnwrap(TankArenaMessageSerializer.encode(host, type: .fullSnapshot))
            let decoded = try XCTUnwrap(TankArenaMessageSerializer.decode(data: packet))
            var client = try XCTUnwrap(TankArenaMessageSerializer.decodePayload(TankArenaSnapshot.self, from: decoded.payload))
            client.tanks[0].minesRemaining = TankArenaNetworkLimits.mineInventory(client.tanks[0].minesRemaining, carryCap: 6)
            XCTAssertEqual(client.tanks[0].minesRemaining, count)
            simulation.restoreState(from: host)
            var input = TankArenaInputState.idle; input.dropMine = true
            simulation.setInput(for: 1, input: input); simulation.advanceTick()
            XCTAssertEqual(simulation.snapshot().tanks[0].minesRemaining, count - 1)
        }
        XCTAssertEqual(TankArenaNetworkLimits.mineInventory(12, carryCap: 0), 12)
        XCTAssertEqual(TankArenaNetworkLimits.mineInventory(-1, carryCap: 0), 0)
    }

    func testMineExpiresBeforeDetonatingWhetherArmedOrNot() throws {
        for armTicks in [0, 10] {
            let simulation = try field(); var state = simulation.snapshot()
            state.mines = [.init(id: 101, ownerPlayerIndex: 2, position: state.tanks[0].position,
                armTicksRemaining: armTicks, lifeTicksRemaining: 1)]
            simulation.restoreState(from: state); simulation.advanceTick()
            XCTAssertTrue(simulation.snapshot().mines.isEmpty)
            XCTAssertEqual(simulation.snapshot().tanks[0].health, state.tanks[0].health)
        }
        let simulation = try field(); var state = simulation.snapshot()
        state.mines = [.init(id: 102, ownerPlayerIndex: 1, position: .init(x: 20.5, y: 20.5),
            armTicksRemaining: 0, lifeTicksRemaining: 2)]
        simulation.restoreState(from: state); simulation.advanceTick()
        XCTAssertEqual(simulation.snapshot().mines.first?.lifeTicksRemaining, 1)
        simulation.advanceTick(); XCTAssertTrue(simulation.snapshot().mines.isEmpty)
    }

    func testMinePassCannotResurrectOrDetonateDeadOwnersOtherMines() throws {
        for reversed in [false, true] {
            let simulation = try field(); var state = simulation.snapshot()
            state.tanks[0].health = 1
            let owned = TankArenaMineState(id: 101, ownerPlayerIndex: 1, position: .init(x: 20.5, y: 20.5), armTicksRemaining: 0, lifeTicksRemaining: 100)
            let lethal = TankArenaMineState(id: 102, ownerPlayerIndex: 2, position: state.tanks[0].position, armTicksRemaining: 0, lifeTicksRemaining: 100)
            state.mines = reversed ? [lethal, owned] : [owned, lethal]
            simulation.restoreState(from: state); simulation.advanceTick()
            XCTAssertEqual(simulation.snapshot().tanks[0].health, 0)
            XCTAssertTrue(simulation.snapshot().mines.isEmpty)
        }
    }

    func testInvalidCombatTuningFailsBeforeSimulationConstruction() throws {
        try TankArenaV1Config.v1.validate(); try Incursion2Battlefield.config.validate()
        for value in [Double.nan, .infinity, Double.greatestFiniteMagnitude, 0, -1] {
            var config = Incursion2Battlefield.config; config.physics.maximumShellRangeTiles = value
            XCTAssertThrowsError(try TankArenaSimulation(config: config))
            config = Incursion2Battlefield.config; config.classTuning[.medium]?.reloadSeconds = value
            XCTAssertThrowsError(try config.validate())
            config = Incursion2Battlefield.config; config.classTuning[.medium]?.accelerationTilesPerSecondSquared = value
            XCTAssertThrowsError(try config.validate())
        }
    }

    func testGroundTargetedArtilleryUsesRequestedPointAndRejectsOutOfRange() throws {
        for target in [TankArenaVector2(x: 12.5, y: 10.5), .init(x: 60, y: 60), .init(x: -1, y: 8), .init(x: .nan, y: 8)] {
            let simulation = try field(); var state = simulation.snapshot()
            state.tanks[0].tankClass = .heavy; simulation.restoreState(from: state)
            var input = TankArenaInputState.idle; input.abilityActivated = true; input.abilityTarget = target
            simulation.setInput(for: 1, input: input); simulation.advanceTick()
            if target.x == 12.5 {
                XCTAssertEqual(simulation.snapshot().artilleryStrikes.first?.targetPosition, target)
                XCTAssertGreaterThan(simulation.snapshot().tanks[0].abilityCooldownTicksRemaining, 0)
            } else {
                XCTAssertTrue(simulation.snapshot().artilleryStrikes.isEmpty)
                XCTAssertEqual(simulation.snapshot().tanks[0].abilityCooldownTicksRemaining, 0)
            }
        }
    }

    private func field() throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(terrain: Array(repeating: .groundA, count: 4096), width: 64, height: 64,
            spawnPoints: [.init(x: 8.5, y: 8.5), .init(x: 45.5, y: 8.5), .init(x: 45.5, y: 45.5), .init(x: 8.5, y: 45.5)],
            pickupSpawnPoints: [], pillboxSpawnPoints: [])
        let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, humanPlayerIndices: [1, 2, 3, 4], battlefield: map)
        var state = simulation.snapshot()
        for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
        simulation.restoreState(from: state)
        return simulation
    }
}
