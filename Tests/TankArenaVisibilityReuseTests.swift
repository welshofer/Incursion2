import XCTest
import Darwin
@testable import Incursion2

final class TankArenaVisibilityReuseTests: XCTestCase {
    private func field(reuse: Bool = true, wall: Bool = false) throws -> TankArenaSimulation {
        var terrain = Array(repeating: TankArenaTileType.groundA, count: 4096)
        if wall { terrain[8 * 64 + 10] = .wall }
        let map = TankArenaMapGenerator.GeneratedMap(terrain: terrain, width: 64, height: 64,
            spawnPoints: [.init(x: 8.5, y: 8.5), .init(x: 12.5, y: 8.5), .init(x: 45.5, y: 45.5), .init(x: 45.5, y: 8.5)],
            pickupSpawnPoints: [], pillboxSpawnPoints: [])
        let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, humanPlayerIndices: [1, 2, 3, 4], battlefield: map)
        simulation.reusesVisibilityResults = reuse
        return simulation
    }

    private func equivalent(_ cached: TankArenaSimulation, _ reference: TankArenaSimulation,
                            file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(cached.snapshot(), reference.snapshot(), file: file, line: line)
        for player in 1...4 {
            var a = cached.playerSnapshot(forPlayerIndex: player)
            var b = reference.playerSnapshot(forPlayerIndex: player)
            a.lastKnownEnemyPositions.sort { $0.playerIndex < $1.playerIndex }
            b.lastKnownEnemyPositions.sort { $0.playerIndex < $1.playerIndex }
            XCTAssertEqual(a, b, file: file, line: line)
            XCTAssertEqual(cached.dynamicSnapshot(forPlayerIndex: player), reference.dynamicSnapshot(forPlayerIndex: player), file: file, line: line)
        }
    }

    func testStationaryAndSubtileMovementMatchFullRecomputation() throws {
        let cached = try field(), reference = try field(reuse: false)
        for _ in 0..<12 { cached.advanceTick(); reference.advanceTick(); equivalent(cached, reference) }
        XCTAssertEqual(cached.visibilityRecomputationCount, 4)
        XCTAssertEqual(cached.visibilityReuseCount, 48)
        XCTAssertEqual(reference.visibilityRecomputationCount, 52)
        let before = cached.snapshot().tanks.first { $0.playerIndex == 1 }!.position
        var input = TankArenaInputState.idle
        input.throttle = 1
        cached.setInput(for: 1, input: input); reference.setInput(for: 1, input: input)
        cached.advanceTick(); reference.advanceTick(); equivalent(cached, reference)
        let after = cached.snapshot().tanks.first { $0.playerIndex == 1 }!.position
        XCTAssertNotEqual(before, after)
        XCTAssertEqual(Int(before.x), Int(after.x))
        XCTAssertEqual(cached.visibilityRecomputationCount, 5)
    }

    func testEffectExpirationTerrainDeathAndSpawnMatchReference() throws {
        let cached = try field(), reference = try field(reuse: false)
        var state = cached.snapshot()
        state.smokeClouds = [.init(id: 1, ownerPlayerIndex: 1, position: .init(x: 10, y: 8.5), radiusTiles: 2, lifeTicksRemaining: 3)]
        state.radarPings = [.init(id: 2, ownerPlayerIndex: 1, position: .init(x: 40, y: 40), radiusTiles: 5, lifeTicksRemaining: 5)]
        cached.restoreState(from: state); reference.restoreState(from: state)
        let count = cached.visibilityRecomputationCount
        for tick in 1...6 {
            cached.advanceTick(); reference.advanceTick(); equivalent(cached, reference)
            if tick == 2 { XCTAssertEqual(cached.visibilityRecomputationCount, count) }
            if tick == 3 { XCTAssertEqual(cached.visibilityRecomputationCount, count + 4) }
            if tick == 5 { XCTAssertEqual(cached.visibilityRecomputationCount, count + 5) }
        }
        for phase in 0..<4 {
            state = cached.snapshot()
            if phase == 0 { state.terrain[8 * 64 + 10] = .wall }
            if phase == 1 { state.terrain[8 * 64 + 10] = .groundA }
            if phase == 2 { state.tanks[0].health = 0 }
            if phase == 3 { state.tanks[0].health = state.tanks[0].maxHealth; state.tanks[0].position = .init(x: 20, y: 20) }
            cached.restoreState(from: state); reference.restoreState(from: state)
            equivalent(cached, reference)
            cached.advanceTick(); reference.advanceTick(); equivalent(cached, reference)
        }
    }

    func testLiveSmokeAndRadarActivation() throws {
        let cached = try field(), reference = try field(reuse: false)
        var input = TankArenaInputState.idle; input.abilityActivated = true
        let revision = cached.visibilityRevision
        for player in 1...4 {
            cached.setInput(for: player, input: input)
            reference.setInput(for: player, input: input)
        }
        cached.advanceTick(); reference.advanceTick(); equivalent(cached, reference)
        XCTAssertFalse(cached.snapshot().smokeClouds.isEmpty)
        XCTAssertFalse(cached.snapshot().radarPings.isEmpty)
        XCTAssertGreaterThan(cached.visibilityRevision, revision)
    }

    func testLiveDestructionDeathAndRespawnInvalidation() throws {
        let cached = try field(wall: true), reference = try field(reuse: false, wall: true)
        var state = cached.snapshot()
        for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
        state.artilleryStrikes = [.init(id: 50, ownerPlayerIndex: 1, targetPosition: .init(x: 11.5, y: 8.5),
            radiusTiles: 4, delayTicksRemaining: 1, damage: 10000)]
        cached.restoreState(from: state); reference.restoreState(from: state)
        let revision = cached.visibilityRevision
        cached.advanceTick(); reference.advanceTick(); equivalent(cached, reference)
        let destroyed = cached.snapshot()
        XCTAssertNotEqual(destroyed.terrain[8 * 64 + 10], .wall)
        XCTAssertFalse(destroyed.tanks.first { $0.playerIndex == 2 }!.isAlive)
        XCTAssertEqual(destroyed.visibleTileIndicesByPlayer[2], [])
        XCTAssertGreaterThan(cached.visibilityRevision, revision)
        let respawnTicks = destroyed.tanks.first { $0.playerIndex == 2 }!.respawnTicksRemaining
        XCTAssertGreaterThan(respawnTicks, 0)
        for _ in 0..<respawnTicks {
            cached.advanceTick(); reference.advanceTick(); equivalent(cached, reference)
        }
        XCTAssertTrue(cached.snapshot().tanks.first { $0.playerIndex == 2 }!.isAlive)
        XCTAssertFalse(cached.snapshot().visibleTileIndicesByPlayer[2]!.isEmpty)
    }

    func testGhostsContinueAgingWhileVisibilityIsReused() throws {
        let cached = try field(), reference = try field(reuse: false)
        // Establish current-tick sightings, then obscure the remembered location.
        for _ in 0..<4 { cached.advanceTick(); reference.advanceTick() }
        var state = cached.snapshot()
        state.smokeClouds = [.init(id: 1, ownerPlayerIndex: 1, position: .init(x: 10.5, y: 8.5), radiusTiles: 1, lifeTicksRemaining: 100)]
        cached.restoreState(from: state); reference.restoreState(from: state)
        let count = cached.visibilityRecomputationCount
        for age in 1...8 {
            cached.advanceTick(); reference.advanceTick(); equivalent(cached, reference)
            let ghost = cached.playerSnapshot(forPlayerIndex: 1).lastKnownEnemyPositions.first { $0.playerIndex == 2 }
            XCTAssertEqual(ghost?.ageTicks, age)
            XCTAssertEqual(cached.visibilityRecomputationCount, count)
        }
    }

    func testStationaryAndMovingWorkCounts() throws {
        for moving in [false, true] {
            let cached = try field(), reference = try field(reuse: false)
            var input = TankArenaInputState.idle; input.throttle = 1
            let cachedStart = cached.visibilityRecomputationCount
            let referenceStart = reference.visibilityRecomputationCount
            func run(_ simulation: TankArenaSimulation) -> Double {
                let start = clock()
                for _ in 0..<60 {
                    if moving { for p in 1...4 { simulation.setInput(for: p, input: input) } }
                    simulation.advanceTick()
                }
                return Double(clock() - start) / Double(CLOCKS_PER_SEC)
            }
            let cachedCPU = run(cached), referenceCPU = run(reference)
            equivalent(cached, reference)
            let actual = cached.visibilityRecomputationCount - cachedStart
            XCTAssertEqual(actual, moving ? 240 : 0)
            XCTAssertEqual(reference.visibilityRecomputationCount - referenceStart, 240)
            print("PERF-3 moving=\(moving) recomputations cached=\(actual) reference=240 CPU cached=\(cachedCPU) reference=\(referenceCPU)")
        }
    }
}
