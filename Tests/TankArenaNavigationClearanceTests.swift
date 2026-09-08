import XCTest
@testable import Incursion2

final class TankArenaNavigationClearanceTests: XCTestCase {
    private let width = 64
    private let start = TankArenaVector2(x: 8.5, y: 8.5)
    private let goal = TankArenaVector2(x: 42.5, y: 29.5)

    private func bendTerrain() -> [TankArenaTileType] {
        var terrain = Array(repeating: TankArenaTileType.wall, count: width * width)
        for row in 7...9 { for col in 7...25 { terrain[row * width + col] = .groundA } }
        for row in 7...30 { for col in 23...25 { terrain[row * width + col] = .groundA } }
        for row in 28...30 { for col in 23...44 { terrain[row * width + col] = .groundA } }
        // Other players stay well outside the navigation fixture.
        for row in 45...60 { for col in 7...60 { terrain[row * width + col] = .groundA } }
        return terrain
    }

    private func simulation(terrain: [TankArenaTileType]) throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(terrain: terrain, width: width, height: width,
            spawnPoints: [start, .init(x: 12.5, y: 52.5), .init(x: 32.5, y: 52.5), .init(x: 52.5, y: 52.5)],
            pickupSpawnPoints: [], pillboxSpawnPoints: [])
        return try TankArenaSimulation(config: Incursion2Battlefield.config, humanPlayerCount: 4,
            arenaWidthTiles: width, arenaHeightTiles: width, humanPlayerIndices: [1, 2, 3, 4], battlefield: map)
    }

    func testEachClassDrivesRuntimeSmoothedPathThroughTwoTightBends() throws {
        let terrain = bendTerrain()
        for tankClass in TankClass.allCases {
            let simulation = try simulation(terrain: terrain)
            var state = simulation.snapshot()
            state.tanks[0].tankClass = tankClass
            state.tanks[0].bodyAngle = -.pi / 2
            simulation.restoreState(from: state)
            let path = try XCTUnwrap(simulation.cachedFindPath(from: start, to: goal, tankClass: tankClass))
            XCTAssertGreaterThan(path.waypoints.count, 2)
            // Independently sample the swept route with the movement collision predicate.
            for (a, b) in zip(path.waypoints, path.waypoints.dropFirst()) {
                for sample in 0...500 {
                    let point = a + (b - a) * (Double(sample) / 500)
                    XCTAssertFalse(TankArenaCollision.isBlocked(point, radius: path.hullRadius,
                        width: width, height: width, terrain: terrain), "\(tankClass): \(point)")
                }
            }
            var memory = TankArenaBotMemory()
            var rng: UInt64 = 123
            var arrived = false
            let tuning = try XCTUnwrap(Incursion2Battlefield.config.classTuning[tankClass])
            for tick in 0..<2400 {
                let tank = simulation.snapshot().tanks[0]
                if (tank.position - goal).length < 0.8 { arrived = true; break }
                var input = TankArenaBotAI.navigateToward(botTank: tank, target: goal, memory: &memory,
                    terrain: terrain, arenaWidth: width, arenaHeight: width, tick: tick, firing: false,
                    findPath: { simulation.cachedFindPath(from: $0, to: $1, tankClass: tankClass) }, rng: &rng)
                // Use the runtime bot heading-to-track conversion, driving real acceleration/collision.
                var error = atan2(input.move.y, input.move.x) - (.pi * 0.5) - tank.bodyAngle
                while error > .pi { error -= 2 * .pi }
                while error < -.pi { error += 2 * .pi }
                let turnStep = tuning.turnRateDegreesPerSecond * (.pi / 180) / 30
                input.hullTurn = min(1, max(-1, error / turnStep))
                input.throttle = abs(error) < 1.1 ? max(0.2, cos(error)) : 0
                simulation.setInput(for: 1, input: input)
                simulation.advanceTick()
                let moved = simulation.snapshot().tanks[0]
                XCTAssertFalse(TankArenaCollision.isBlocked(moved.position,
                    radius: Incursion2Battlefield.config.physics.tankCollisionRadius,
                    width: width, height: width, terrain: terrain))
            }
            XCTAssertTrue(arrived, "\(tankClass) stalled at \(simulation.snapshot().tanks[0].position)")
        }
    }

    func testDirectAndSmoothedPathsRejectCornerGrazingAndBlockedEndpoints() throws {
        var terrain = Array(repeating: TankArenaTileType.groundA, count: 100)
        terrain[4 * 10 + 4] = .wall
        let from = TankArenaVector2(x: 2.5, y: 4.6)
        let to = TankArenaVector2(x: 4.6, y: 2.5)
        for tankClass in TankClass.allCases {
            let radius = TankArenaCollision.hullRadius(for: tankClass)
            let path = try XCTUnwrap(TankArenaPathfinder.findPath(from: from, to: to,
                terrain: terrain, width: 10, height: 10, currentTick: 0, hullRadius: radius))
            XCTAssertGreaterThan(path.waypoints.count, 2, "Cell-only line of sight grazes the corner")
            XCTAssertNil(TankArenaPathfinder.findPath(from: .init(x: 3.9, y: 4.5), to: from,
                terrain: terrain, width: 10, height: 10, currentTick: 0, hullRadius: radius))
            XCTAssertNil(TankArenaPathfinder.findPath(from: from, to: .init(x: 3.9, y: 4.5),
                terrain: terrain, width: 10, height: 10, currentTick: 0, hullRadius: radius))
        }
    }

    func testSameTileCannotBypassSweptClearance() {
        var terrain = Array(repeating: TankArenaTileType.groundA, count: 100)
        terrain[4 * 10 + 4] = .wall
        let a = TankArenaVector2(x: 3.05, y: 3.95)
        let b = TankArenaVector2(x: 3.95, y: 3.05)
        let radius = TankArenaCollision.hullRadius(for: .heavy)
        XCTAssertFalse(TankArenaCollision.isBlocked(a, radius: radius, width: 10, height: 10, terrain: terrain))
        XCTAssertFalse(TankArenaCollision.isBlocked(b, radius: radius, width: 10, height: 10, terrain: terrain))
        XCTAssertNil(TankArenaPathfinder.findPath(from: a, to: b, terrain: terrain,
            width: 10, height: 10, currentTick: 0, hullRadius: radius))
    }

    func testCacheSeparatesHullSizesSubTileEndpointsAndTerrainChanges() throws {
        let terrain = bendTerrain()
        let simulation = try simulation(terrain: terrain)
        let light = try XCTUnwrap(simulation.cachedFindPath(from: start, to: goal, tankClass: .light))
        let heavy = try XCTUnwrap(simulation.cachedFindPath(from: start, to: goal, tankClass: .heavy))
        XCTAssertGreaterThan(heavy.hullRadius, light.hullRadius)
        let offset = start + .init(x: 0.1, y: 0.1)
        XCTAssertEqual(simulation.cachedFindPath(from: offset, to: goal, tankClass: .light)?.waypoints.first, offset)
        var state = simulation.snapshot()
        for col in 23...25 { state.terrain[20 * width + col] = .wall }
        simulation.restoreState(from: state)
        XCTAssertNil(simulation.cachedFindPath(from: start, to: goal, tankClass: .light))
    }
}
