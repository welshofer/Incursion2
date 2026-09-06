import XCTest
@testable import Incursion2

final class TankArenaRevivalTests: XCTestCase {
    private func arena() throws -> TankArenaSimulation {
        try TankArenaSimulation(config: .arcade, humanPlayerCount: 4, arenaWidthTiles: 32,
                                arenaHeightTiles: 24, randomSeed: 42, usesCanalArena: true)
    }

    func testCanalMapConnectsEverySpawnAndObjective() {
        let map = TankArenaCanalMap.generate()
        XCTAssertEqual(map.terrain.count, map.width * map.height)
        let start = Int(map.spawnPoints[0].y) * map.width + Int(map.spawnPoints[0].x)
        var visited: Set<Int> = [start]
        var queue = [start]
        var cursor = 0
        while cursor < queue.count {
            let index = queue[cursor]; cursor += 1
            let x = index % map.width, y = index / map.width
            for (dx, dy) in [(0, 1), (0, -1), (1, 0), (-1, 0)] {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < map.width, ny < map.height else { continue }
                let next = ny * map.width + nx
                if map.terrain[next].isPassable && visited.insert(next).inserted { queue.append(next) }
            }
        }
        for point in map.spawnPoints + map.pickupSpawnPoints + map.pillboxSpawnPoints {
            XCTAssertTrue(visited.contains(Int(point.y) * map.width + Int(point.x)), "Unreachable objective at \(point)")
        }
        XCTAssertEqual(map.terrain[12 * map.width + 15], .water)
        XCTAssertEqual(map.terrain[7 * map.width + 15], .bridge)
        XCTAssertEqual(map.terrain[16 * map.width + 16], .bridge)
        XCTAssertThrowsError(try TankArenaSimulation(usesCanalArena: true))
    }

    func testMouseAimTurnsTurretWithoutTurningHullAndFiresTowardAim() throws {
        let simulation = try arena()
        let initial = try XCTUnwrap(simulation.snapshot().tanks.first { $0.playerIndex == 1 })
        var input = TankArenaInputState.idle
        input.aim = .init(x: 1, y: 0)
        simulation.setInput(for: 1, input: input)
        for _ in 0..<90 { simulation.setInput(for: 1, input: input); simulation.advanceTick() }
        let tank = try XCTUnwrap(simulation.snapshot().tanks.first { $0.playerIndex == 1 })
        XCTAssertEqual(tank.bodyAngle, initial.bodyAngle, accuracy: 0.001)
        XCTAssertEqual(-sin(tank.turretAngle), 1, accuracy: 0.001)
        XCTAssertEqual(cos(tank.turretAngle), 0, accuracy: 0.001)
        input.firing = true
        simulation.setInput(for: 1, input: input)
        simulation.advanceTick()
        let shell = try XCTUnwrap(simulation.snapshot().projectiles.first { $0.ownerPlayerIndex == 1 })
        XCTAssertGreaterThan(shell.velocity.x, 0)
        XCTAssertGreaterThan(shell.velocity.normalized().dot(input.aim), 0.99)
    }

    func testReverseReleaseBrakesWithoutJumpingForward() throws {
        let simulation = try arena()
        var input = TankArenaInputState.idle
        input.throttle = -1
        simulation.setInput(for: 1, input: input)
        for _ in 0..<8 { simulation.setInput(for: 1, input: input); simulation.advanceTick() }
        let before = try XCTUnwrap(simulation.snapshot().tanks.first { $0.playerIndex == 1 })
        simulation.setInput(for: 1, input: .idle)
        simulation.advanceTick()
        let after = try XCTUnwrap(simulation.snapshot().tanks.first { $0.playerIndex == 1 })
        XCTAssertLessThan(before.currentSpeed, 0)
        XCTAssertGreaterThan(after.currentSpeed, before.currentSpeed)
        XCTAssertLessThanOrEqual(after.currentSpeed, 0)
        XCTAssertLessThanOrEqual((after.position - before.position).length, abs(before.currentSpeed) / 30 + 0.001)
    }

    func testInterpolationPreservesAuthoritativeHealthAndUsesShortAnglePath() throws {
        let from = try arena().snapshot()
        var to = from
        to.tanks[0].position.x += 1
        to.tanks[0].health -= 20
        let rendered = TankArenaSnapshotInterpolation.blend(from, to, fraction: 0.5)
        XCTAssertEqual(rendered.tanks[0].position.x, from.tanks[0].position.x + 0.5, accuracy: 0.0001)
        XCTAssertEqual(rendered.tanks[0].health, to.tanks[0].health)
        XCTAssertEqual(from.tanks[0].health, to.tanks[0].health + 20)
        let midpoint = TankArenaSnapshotInterpolation.angle(.pi - 0.1, -.pi + 0.1, fraction: 0.5)
        XCTAssertEqual(abs(midpoint), .pi, accuracy: 0.0001)
        XCTAssertEqual(TankArenaSnapshotInterpolation.blend(from, from, fraction: 0), from)
        to.tanks[0].position.x += 10
        XCTAssertEqual(TankArenaSnapshotInterpolation.blend(from, to, fraction: 0.5).tanks[0].position, to.tanks[0].position)
    }

    func testArcadeMatchCompletesAndRestartHasFreshState() throws {
        let simulation = try TankArenaSimulation(config: .arcade, arenaWidthTiles: 32,
                                                 arenaHeightTiles: 24, randomSeed: 42, usesCanalArena: true)
        simulation.convertPlayerToBot(1)
        for _ in 0..<7_201 { simulation.advanceTick() }
        let result = simulation.snapshot()
        XCTAssertNotNil(result.winnerPlayerIndex)
        XCTAssertLessThanOrEqual(result.elapsedSeconds, 241)
        let fresh = try arena().snapshot()
        XCTAssertNil(fresh.winnerPlayerIndex)
        XCTAssertEqual(fresh.tick, 0)
        XCTAssertTrue(fresh.tanks.allSatisfy { $0.kills == 0 && $0.deaths == 0 })
    }

    func testHullClearsCornerAndSlidesAlongWallWithoutCrossingIt() {
        var terrain = Array(repeating: TankArenaTileType.groundA, count: 100)
        for y in 4...7 { terrain[y * 10 + 5] = .wall }
        // A square collision box incorrectly blocks this clear diagonal corner.
        let corner = TankArenaVector2(x: 4.65, y: 3.65)
        XCTAssertFalse(TankArenaCollision.isBlocked(corner, radius: 0.46, width: 10, height: 10, terrain: terrain))
        var point = TankArenaVector2(x: 4.5, y: 3.5)
        for _ in 0..<70 {
            point = TankArenaCollision.resolve(from: point, to: point + .init(x: 0.04, y: 0.06),
                                                radius: 0.46, width: 10, height: 10, terrain: terrain)
            XCTAssertFalse(TankArenaCollision.isBlocked(point, radius: 0.46, width: 10, height: 10, terrain: terrain))
            XCTAssertLessThan(point.x, 5)
        }
        XCTAssertGreaterThan(point.y, 7.3, "Glancing contact should keep making progress along the wall")
    }

    func testRematchPacketsCarryDistinctMatchIdentifiers() throws {
        let snapshot = try arena().snapshot()
        let first = try XCTUnwrap(TankArenaMessageSerializer.encode(snapshot, type: .fullSnapshot, matchID: 41))
        let second = try XCTUnwrap(TankArenaMessageSerializer.encode(snapshot, type: .fullSnapshot, matchID: 42))
        XCTAssertEqual(TankArenaMessageSerializer.decode(data: first)?.matchID, 41)
        XCTAssertEqual(TankArenaMessageSerializer.decode(data: second)?.matchID, 42)
        var obsolete = first
        obsolete[0] = 2
        XCTAssertNil(TankArenaMessageSerializer.decode(data: obsolete))
    }

    func testTurretTraverseAndAccelerationRespectTankClass() throws {
        let simulation = try TankArenaSimulation(config: .arcade, humanPlayerCount: 4, arenaWidthTiles: 32,
            arenaHeightTiles: 24, classSelections: [1: .light, 2: .medium, 3: .heavy], usesCanalArena: true)
        let start = simulation.snapshot()
        for index in 1...3 {
            var input = TankArenaInputState.idle
            input.aim = .init(x: 1, y: 0)
            input.throttle = 1
            simulation.setInput(for: index, input: input)
        }
        simulation.advanceTick()
        let moved = simulation.snapshot()
        for index in 1...3 {
            let original = try XCTUnwrap(start.tanks.first { $0.playerIndex == index })
            let tank = try XCTUnwrap(moved.tanks.first { $0.playerIndex == index })
            let tuning = try XCTUnwrap(TankArenaV1Config.arcade.classTuning[tank.tankClass])
            let arc = abs(atan2(sin(tank.turretAngle - original.turretAngle), cos(tank.turretAngle - original.turretAngle)))
            XCTAssertLessThanOrEqual(arc, tuning.turretTraverseDegreesPerSecond * .pi / 180 / 30 + 0.00001)
            XCTAssertEqual(tank.currentSpeed, tuning.accelerationTilesPerSecondSquared / 30, accuracy: 0.00001)
        }
    }

    func testMainGunCannotFireBeforeClassReloadCompletes() throws {
        for tankClass in TankClass.allCases {
            let simulation = try TankArenaSimulation(config: .arcade, humanPlayerCount: 4,
                arenaWidthTiles: 32, arenaHeightTiles: 24, classSelections: [1: tankClass], usesCanalArena: true)
            var input = TankArenaInputState.idle
            input.firing = true
            simulation.setInput(for: 1, input: input)
            simulation.advanceTick()
            let cycle = Int(round((TankArenaV1Config.arcade.classTuning[tankClass]?.reloadSeconds ?? 0) * 30))
            XCTAssertEqual(simulation.snapshot().tanks.first { $0.playerIndex == 1 }?.reloadTicksRemaining, cycle)
            for elapsed in 1..<cycle {
                simulation.setInput(for: 1, input: input)
                simulation.advanceTick()
                XCTAssertEqual(simulation.snapshot().tanks.first { $0.playerIndex == 1 }?.reloadTicksRemaining, cycle - elapsed)
            }
            simulation.setInput(for: 1, input: input)
            simulation.advanceTick()
            XCTAssertEqual(simulation.snapshot().tanks.first { $0.playerIndex == 1 }?.reloadTicksRemaining, cycle)
        }
    }

    @MainActor func testTerrainSubtexturesStayInsideTheirOwnAtlasCell() {
        for type: TankArenaTileType in [.water, .groundC, .mud, .bridge] {
            let cell = TankArenaArt.terrain(type).textureRect().insetBy(dx: -0.00001, dy: -0.00001)
            for y in 0..<3 {
                for x in 0..<3 {
                    XCTAssertTrue(cell.contains(TankArenaArt.surface(type, x: x, y: y).textureRect()), "\(type) sampled another material")
                }
            }
        }
    }

    func testCoverConcealmentAndWaterHaveDifferentGameplayEffects() throws {
        XCTAssertTrue(TankArenaTileType.barricade.stopsShells)
        XCTAssertFalse(TankArenaTileType.barricade.blocksSight)
        XCTAssertTrue(TankArenaTileType.forest.isPassable)
        XCTAssertTrue(TankArenaTileType.forest.blocksSight)
        XCTAssertFalse(TankArenaTileType.forest.stopsShells)
        XCTAssertFalse(TankArenaTileType.rock.isPassable)
        XCTAssertTrue(TankArenaTileType.rock.stopsShells)
        XCTAssertTrue(TankArenaTileType.rock.blocksSight)
        XCTAssertFalse(TankArenaTileType.rock.isDestructible)
        XCTAssertFalse(TankArenaTileType.water.isPassable)
        XCTAssertFalse(TankArenaTileType.water.stopsShells)
        let simulation = try arena()
        XCTAssertTrue(simulation.hasLineOfSight(from: .init(x: 14.5, y: 9.5), to: .init(x: 17.5, y: 9.5)))
        XCTAssertFalse(simulation.hasLineOfSight(from: .init(x: 3.5, y: 12.5), to: .init(x: 6.5, y: 12.5)))
        XCTAssertTrue(simulation.hasLineOfSight(from: .init(x: 4.5, y: 9.5), to: .init(x: 7.5, y: 9.5)))
    }

    func testShellCrossesCanalWhileTankRemainsOnBank() throws {
        let simulation = try arena()
        var state = simulation.snapshot()
        state.tanks[0].position = .init(x: 14.4, y: 9.5)
        state.tanks[0].bodyAngle = -.pi / 2
        state.tanks[0].turretAngle = -.pi / 2
        simulation.restoreState(from: state)
        var input = TankArenaInputState.idle
        input.firing = true
        input.throttle = 1
        var crossed = false
        for _ in 0..<60 {
            simulation.setInput(for: 1, input: input)
            simulation.advanceTick()
            let current = simulation.snapshot()
            crossed = crossed || current.projectiles.contains { $0.ownerPlayerIndex == 1 && $0.position.x > 17 }
            XCTAssertLessThan(current.tanks[0].position.x, 15)
        }
        XCTAssertTrue(crossed)
    }

    func testTreadMotionRunsForwardBackwardAndCounterRotatesDuringPivot() {
        var straight = TankArenaTrackMotion()
        straight.advance(speed: 1, angularVelocity: 0, delta: 1)
        XCTAssertEqual(straight.leftDistance, straight.rightDistance)
        XCTAssertGreaterThan(straight.leftDistance, 0)
        straight.advance(speed: -1, angularVelocity: 0, delta: 1)
        XCTAssertEqual(straight.leftDistance, 0, accuracy: 0.0001)
        var pivot = TankArenaTrackMotion()
        pivot.advance(speed: 0, angularVelocity: 1, delta: 1)
        XCTAssertLessThan(pivot.leftDistance, 0)
        XCTAssertGreaterThan(pivot.rightDistance, 0)
        let stopped = pivot.leftDistance
        pivot.advance(speed: 0, angularVelocity: 0, delta: 1)
        XCTAssertEqual(pivot.leftDistance, stopped)
    }

    func testNetworkSnapshotRoundTrip() throws {
        let snapshot = try arena().snapshot(forPlayerIndex: 2)
        let data = try XCTUnwrap(TankArenaMessageSerializer.encode(snapshot, type: .fullSnapshot))
        let decoded = try XCTUnwrap(TankArenaMessageSerializer.decode(data: data))
        let received = try XCTUnwrap(TankArenaMessageSerializer.decodePayload(TankArenaSnapshot.self, from: decoded.payload))
        XCTAssertEqual(received, snapshot)
        XCTAssertEqual(decoded.type, .fullSnapshot)
    }
}
