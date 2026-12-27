import XCTest
@testable import Incursion2

final class TankArenaBotRecoveryTests: XCTestCase {
    private let config = TankArenaMapSelection.riverValley.config

    private func arena(_ kind: TankClass = .light) throws -> TankArenaSimulation {
        let sim = try TankArenaSimulation(config: config, humanPlayerCount: 3,
            arenaWidthTiles: 64, arenaHeightTiles: 64, randomSeed: 1, humanPlayerIndices: [1, 2, 4],
            classSelections: [1: .medium, 2: .heavy, 3: kind, 4: .medium],
            battlefield: TankArenaMapSelection.riverValley.makeMap(swapApproaches: true))
        var state = sim.snapshot()
        state.pickups = []
        state.pillboxes = []
        state.tanks[2].position = .init(x: 62.5, y: 42.2)
        state.tanks[2].bodyAngle = -.pi / 2
        state.tanks[2].health = 15
        for id in [0, 1, 3] { state.tanks[id].position = .init(x: 8.5, y: Double(id * 10 + 9)) }
        sim.restoreState(from: state)
        return sim
    }

    func testWoundedScoutAtEastEdgeAndLargerHullsLeaveWithoutRepairsOrTeleporting() throws {
        for kind in TankClass.allCases {
            let sim = try arena(kind)
            var previous = sim.snapshot().tanks[2].position
            var west = previous.x
            for _ in 0..<900 {
                sim.advanceTick()
                let position = sim.snapshot().tanks[2].position
                XCTAssertLessThan((position - previous).length, 0.11, "\(kind) moved without driving")
                west = min(west, position.x)
                previous = position
            }
            XCTAssertLessThan(west, 58, "\(kind) remained at the east edge")
        }
    }

    func testVisibleRivalAcrossRiverValleyCornerDoesNotCauseAStandoff() throws {
        // River Valley, swapped starts, seed 1. Both tanks could see a hull
        // but the exact projectile segment clipped the corner of the farm.
        let west = TankArenaVector2(x: 19.56, y: 29.69)
        let east = TankArenaVector2(x: 28.03, y: 30.42)
        for kind in TankClass.allCases {
            for (start, target) in [(west, east), (east, west)] {
                let sim = try arena(kind)
                var state = sim.snapshot()
                state.tanks[2].position = start
                state.tanks[2].health = state.tanks[2].maxHealth
                state.tanks[2].bodyAngle = start.x < target.x ? -.pi / 2 : .pi / 2
                state.tanks[2].turretAngle = state.tanks[2].bodyAngle
                state.tanks[1].position = target
                for id in state.tanks.indices { state.tanks[id].invulnerabilityTicksRemaining = 0 }
                sim.restoreState(from: state)
                XCTAssertTrue(sim.playerSnapshot(forPlayerIndex: 3).tanks.contains { $0.playerIndex == 2 })
                XCTAssertNotNil(TankArenaCollision.firstShellObstacle(from: start, to: target,
                    width: 64, height: 64, terrain: state.terrain))
                var fired = false
                for _ in 0..<450 {
                    sim.advanceTick()
                    let tank = sim.snapshot().tanks[2]
                    if tank.reloadTicksRemaining > 0 {
                        XCTAssertGreaterThan((tank.position - start).length, 0.05)
                        fired = true
                        break
                    }
                }
                XCTAssertTrue(fired, "\(kind) should change firing position from \(start) within 15 seconds")
            }
        }
    }

    func testBlockedPatrolSkipsFailedRouteAndRejectsOffMapBeforeSearch() throws {
        let tank = try arena().snapshot().tanks[2]
        let terrain = Array(repeating: TankArenaTileType.groundA, count: 4096)
        var memory = TankArenaBotMemory(), rng: UInt64 = 4
        var requested: [TankArenaVector2] = []
        func input(_ tick: Int) -> TankArenaInputState {
            TankArenaBotAI.computeBotInput(botTank: tank, memory: &memory, allTanks: [3: tank],
                pickups: [], terrain: terrain, arenaWidth: 64, arenaHeight: 64, tick: tick, visionRange: 10,
                config: config, hasLineOfSight: { _, _ in false },
                findPath: { _, target in requested.append(target); return nil }, rng: &rng)
        }
        XCTAssertEqual(input(0).move, .zero)
        XCTAssertEqual(input(4).move, .zero)
        XCTAssertEqual(requested.count, 1)
        XCTAssertEqual(input(30).move, .zero)
        XCTAssertEqual(requested.count, 2)
        XCTAssertNotEqual(requested.first, requested.last)
        let invalid = TankArenaBotAI.navigateToward(botTank: tank, target: .init(x: 69, y: 42), memory: &memory,
            terrain: terrain, arenaWidth: 64, arenaHeight: 64, tick: 70, firing: false,
            findPath: { _, _ in XCTFail("off-map search"); return nil }, rng: &rng)
        XCTAssertEqual(invalid.move, .zero)
    }

    func testAStoppedHullGetsAReachableDetourAroundAnotherTank() throws {
        for kind in TankClass.allCases {
            var tank = try arena(kind).snapshot().tanks[2]
            tank.position = .init(x: 30.5, y: 30.5)
            let terrain = Array(repeating: TankArenaTileType.road, count: 4096)
            var memory = TankArenaBotMemory(), rng: UInt64 = 44
            let blocker = TankArenaVector2(x: 32.3, y: 30.5)
            memory.occupied = [blocker]
            let goal = TankArenaVector2(x: 45, y: 30.5)
            let radius = TankArenaCollision.hullRadius(for: kind)
            for tick in stride(from: 0, to: 110, by: 4) {
                _ = TankArenaBotAI.navigateToward(botTank: tank, target: goal, memory: &memory, terrain: terrain,
                    arenaWidth: 64, arenaHeight: 64, tick: tick, firing: false,
                    findPath: { a,b in TankArenaPathfinder.findPath(from: a, to: b, terrain: terrain,
                        width: 64, height: 64, currentTick: tick, hullRadius: radius) }, rng: &rng)
            }
            let escape = try XCTUnwrap(memory.escape)
            XCTAssertGreaterThan((escape - blocker).length, 1.8)
            XCTAssertTrue(TankArenaPathfinder.hasHullClearance(from: tank.position, to: escape, radius: radius,
                terrain: terrain, width: 64, height: 64))
        }
    }

    func testDeliberateAmbushExpiresEvenAtFifteenHealth() throws {
        let tank = try arena().snapshot().tanks[2]
        let ground = Array(repeating: TankArenaTileType.groundA, count: 4096)
        var memory = TankArenaBotMemory(), rng: UInt64 = 1
        memory.state = .retreat
        memory.threat = .init(x: 57, y: 42)
        func input(_ tick: Int) -> TankArenaInputState {
            TankArenaBotAI.computeBotInput(botTank: tank, memory: &memory, allTanks: [3: tank],
                pickups: [], terrain: ground, arenaWidth: 64, arenaHeight: 64, tick: tick, visionRange: 10,
                config: config, hasLineOfSight: { _, _ in false }, findPath: { a,b in
                    TankArenaPathfinder.findPath(from: a, to: b, terrain: ground, width: 64, height: 64,
                                                 currentTick: tick, hullRadius: 0.8)
                }, rng: &rng)
        }
        XCTAssertEqual(input(30).move, .zero)
        XCTAssertEqual(memory.state, .ambush)
        XCTAssertLessThan(input(88).aim.x, 0)
        XCTAssertEqual(memory.recoveryCount, 0)
        XCTAssertNotEqual(input(110).move, .zero)
        XCTAssertEqual(memory.state, .patrol)
        XCTAssertNil(memory.threat)
    }

    func testCanyonPassSeedSevenCanLeaveAndReenterTheShelterBetweenRockFaces() throws {
        let map = try TankArenaMapSelection.canyonPass.makeMap(swapApproaches: true)
        let pocket = TankArenaVector2(x: 44.0527064883, y: 23.620725427)
        let road = TankArenaVector2(x: 32, y: 34)
        let radius = TankArenaCollision.hullRadius(for: .medium)
        for (start, end) in [(pocket, road), (road, pocket)] {
            let route = try XCTUnwrap(TankArenaPathfinder.findPath(from: start, to: end,
                terrain: map.terrain, width: 64, height: 64, currentTick: 12720,
                hullRadius: radius, expansionBudget: 3072))
            XCTAssertEqual(route.waypoints.first, start)
            XCTAssertEqual(route.waypoints.last, end)
            for (a, b) in zip(route.waypoints, route.waypoints.dropFirst()) {
                XCTAssertTrue(TankArenaPathfinder.hasHullClearance(from: a, to: b, radius: radius,
                    terrain: map.terrain, width: 64, height: 64))
            }
        }
    }

    func testOpeningRoutesSpanAllThreeCrossingsAndSuccessfulSearchAfterBarricadeBreak() throws {
        for region in [TankArenaMapSelection.riverValley, .canyonPass] {
            for swap in [false, true] {
                let map = try region.makeMap(swapApproaches: swap)
                let field = TankArenaBotField(terrain: map.terrain, width: 64, height: 64, radius: 0.897)
                for middle in 1...4 {
                    let rows = map.spawnPoints.enumerated().compactMap {
                        field.patrol(from: $0.element, player: $0.offset + 1, middlePatrol: middle).first?.y
                    }
                    XCTAssertEqual(Set(rows).count, 3, "\(region) \(swap) \(rows)")
                    let retries = (0..<3).compactMap {
                        field.patrol(from: map.spawnPoints[2], player: 3, middlePatrol: middle, deaths: $0).first?.y
                    }
                    XCTAssertEqual(Set(retries).count, 3)
                }
            }
        }
        var terrain = Array(repeating: TankArenaTileType.road, count: 4096)
        for y in 0..<64 { terrain[y * 64 + 32] = .barricade }
        let sim = try arena()
        let from = TankArenaVector2(x: 12, y: 30.5), to = TankArenaVector2(x: 58, y: 30.5)
        var state = sim.snapshot()
        state.terrain = terrain
        sim.restoreState(from: state)
        XCTAssertNil(sim.cachedFindPath(from: from, to: to, tankClass: .heavy))
        for y in 29...31 { state.terrain[y * 64 + 32] = .road }
        sim.restoreState(from: state)
        XCTAssertNotNil(sim.cachedFindPath(from: from, to: to, tankClass: .heavy))
    }
}
