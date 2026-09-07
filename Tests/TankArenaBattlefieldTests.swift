import XCTest
@testable import Incursion2

final class TankArenaBattlefieldTests: XCTestCase {
    private func openField() throws -> TankArenaSimulation {
        let map = TankArenaMapGenerator.GeneratedMap(
            terrain: Array(repeating: .groundA, count: 64 * 64), width: 64, height: 64,
            spawnPoints: [.init(x: 8.5, y: 8.5), .init(x: 16.5, y: 8.5), .init(x: 45.5, y: 45.5), .init(x: 54.5, y: 54.5)],
            pickupSpawnPoints: [.init(x: 10.5, y: 8.5), .init(x: 40.5, y: 40.5)],
            pillboxSpawnPoints: [.init(x: 9.5, y: 10.5), .init(x: 41.5, y: 41.5)])
        return try TankArenaSimulation(config: .battlefield, humanPlayerCount: 4,
                                       arenaWidthTiles: 64, arenaHeightTiles: 64, battlefield: map)
    }

    func testRiverValleyHasThreeCrossingsAndReachableObjectivesWithHullClearance() throws {
        let map = TankArenaRiverValleyMap.generate()
        XCTAssertEqual(map.width, 64)
        XCTAssertEqual(map.height, 64)
        XCTAssertEqual(map.terrain.count, 4_096)
        let start = Int(map.spawnPoints[0].y) * map.width + Int(map.spawnPoints[0].x)
        var reached: Set<Int> = [start]
        var queue = [start]
        var cursor = 0
        while cursor < queue.count {
            let index = queue[cursor]; cursor += 1
            for (dx, dy) in [(0, 1), (0, -1), (1, 0), (-1, 0)] {
                let x = index % map.width + dx, y = index / map.width + dy
                guard x >= 0, y >= 0, x < map.width, y < map.height else { continue }
                let next = y * map.width + x
                guard !reached.contains(next), !TankArenaCollision.isBlocked(.init(x: Double(x) + 0.5, y: Double(y) + 0.5),
                    radius: 0.46, width: map.width, height: map.height, terrain: map.terrain) else { continue }
                reached.insert(next); queue.append(next)
            }
        }
        for point in map.spawnPoints + map.pickupSpawnPoints + map.pillboxSpawnPoints {
            XCTAssertTrue(reached.contains(Int(point.y) * map.width + Int(point.x)), "Unreachable position: \(point)")
        }
        let bridgeRows = Set(map.terrain.indices.filter { map.terrain[$0] == .bridge }.map { $0 / map.width })
        XCTAssertEqual(bridgeRows, Set(Array(12...15) + Array(30...33) + Array(48...51)))
        let simulation = try TankArenaSimulation(config: .battlefield, arenaWidthTiles: 64, arenaHeightTiles: 64, battlefield: map)
        XCTAssertEqual(simulation.snapshot().matchTimerSeconds, 720)
        XCTAssertEqual(simulation.snapshot().tanks.map(\.position), map.spawnPoints)
    }

    func testPlayerAndNetworkViewsHideEnemiesBehindCoverAndKeepPublicScores() throws {
        let simulation = try openField()
        XCTAssertTrue(simulation.playerSnapshot(forPlayerIndex: 1).tanks.contains { $0.playerIndex == 2 })
        var state = simulation.snapshot()
        for y in 0..<24 { state.terrain[y * 64 + 12] = .wall }
        simulation.restoreState(from: state)
        let view = simulation.playerSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(view.tanks.map(\.playerIndex), [1])
        XCTAssertEqual(view.scores.count, 4)
        XCTAssertEqual(view.pickups.count, 1)
        XCTAssertEqual(view.pillboxes.count, 1)
        XCTAssertEqual(Set(view.visibleTileIndicesByPlayer.keys), [1])
        XCTAssertTrue(view.visibleTileIndicesByPlayer[1]?.contains(8 * 64 + 12) == true, "The wall face is visible")
        XCTAssertFalse(view.visibleTileIndicesByPlayer[1]?.contains(8 * 64 + 13) == true, "The wall occludes terrain behind it")
        let dynamic = simulation.dynamicSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(dynamic.tanks, view.tanks)
        XCTAssertEqual(dynamic.scores, view.scores)
        let encoded = try XCTUnwrap(TankArenaMessageSerializer.encode(dynamic, type: .dynamicState))
        let packet = try XCTUnwrap(TankArenaMessageSerializer.decode(data: encoded))
        let decoded = try XCTUnwrap(TankArenaMessageSerializer.decodePayload(TankArenaDynamicSnapshot.self, from: packet.payload))
        XCTAssertEqual(decoded, dynamic)
    }

    func testSmokeConcealsEnemiesAndRadarTemporarilyRevealsThem() throws {
        let simulation = try openField()
        var state = simulation.snapshot()
        state.smokeClouds = [.init(id: 1, ownerPlayerIndex: 2, position: .init(x: 12.5, y: 8.5), radiusTiles: 2, lifeTicksRemaining: 300)]
        simulation.restoreState(from: state)
        XCTAssertFalse(simulation.playerSnapshot(forPlayerIndex: 1).tanks.contains { $0.playerIndex == 2 })
        // A remote radar center must reveal its own circle, even outside the observer's normal range.
        state.radarPings = [.init(id: 2, ownerPlayerIndex: 1, position: .init(x: 16.5, y: 8.5), radiusTiles: 15, lifeTicksRemaining: 1)]
        simulation.restoreState(from: state)
        let radar = simulation.playerSnapshot(forPlayerIndex: 1)
        XCTAssertTrue(radar.tanks.contains { $0.playerIndex == 2 })
        XCTAssertTrue(radar.visibleTileIndicesByPlayer[1]?.contains(8 * 64 + 30) == true)
        simulation.advanceTick()
        XCTAssertFalse(simulation.playerSnapshot(forPlayerIndex: 1).tanks.contains { $0.playerIndex == 2 })
    }

    func testNearbyEngineRemainsAudibleBehindCoverWithoutRevealingEnemyState() throws {
        let simulation = try openField()
        var state = simulation.snapshot()
        for y in 0..<24 { state.terrain[y * 64 + 12] = .wall }
        simulation.restoreState(from: state)
        let view = simulation.playerSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(view.tanks.map(\.playerIndex), [1])
        let sounds = try XCTUnwrap(view.audibleEngines)
        let sound = try XCTUnwrap(sounds.first)
        XCTAssertEqual(sounds.count, 1); XCTAssertEqual(sound.bearing, 0)
        XCTAssertGreaterThan(sound.intensity, 0); XCTAssertEqual(sound.load, 0)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(sound)) as? [String: Any])
        XCTAssertEqual(Set(json.keys), ["bearing", "intensity", "load"])
        let dynamic = simulation.dynamicSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(dynamic.audibleEngines, sounds)
        XCTAssertEqual(try JSONDecoder().decode(TankArenaDynamicSnapshot.self,
            from: JSONEncoder().encode(dynamic)).audibleEngines, sounds)
        // Older peers did not provide engine contacts.
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(view)) as? [String: Any])
        old.removeValue(forKey: "audibleEngines")
        XCTAssertNil(try JSONDecoder().decode(TankArenaSnapshot.self,
            from: JSONSerialization.data(withJSONObject: old)).audibleEngines)
    }

    func testEngineSoundFadesWithDistanceAndStopsForDestroyedTanks() throws {
        let simulation = try openField()
        var state = simulation.snapshot()
        func sound(distance: Double, speed: Double = 0) throws -> TankArenaEngineSound? {
            state.tanks[1].position = state.tanks[0].position + .init(x: distance, y: 0)
            state.tanks[1].currentSpeed = speed
            simulation.restoreState(from: state)
            return simulation.playerSnapshot(forPlayerIndex: 1).audibleEngines?.first
        }
        let near = try XCTUnwrap(sound(distance: 4))
        let far = try XCTUnwrap(sound(distance: 11))
        XCTAssertGreaterThan(near.intensity, far.intensity)
        XCTAssertGreaterThan(far.intensity, 0, "An enemy just outside sight can still be heard")
        XCTAssertEqual(simulation.playerSnapshot(forPlayerIndex: 1).tanks.map(\.playerIndex), [1])
        let moving = try XCTUnwrap(sound(distance: 4, speed: 1))
        XCTAssertGreaterThan(moving.intensity, near.intensity); XCTAssertGreaterThan(moving.load, near.load)
        XCTAssertNil(try sound(distance: 12))
        state.tanks[1].health = 0
        XCTAssertNil(try sound(distance: 4))
        state.tanks[1].health = 100; state.tanks[0].health = 0
        XCTAssertNil(try sound(distance: 4))
    }

    func testFoliageFaceIsVisibleWithoutRevealingTankConcealedInside() throws {
        let simulation = try openField()
        var state = simulation.snapshot()
        state.terrain[8 * 64 + 16] = .forest
        simulation.restoreState(from: state)
        let view = simulation.playerSnapshot(forPlayerIndex: 1)
        XCTAssertTrue(view.visibleTileIndicesByPlayer[1]?.contains(8 * 64 + 16) == true)
        XCTAssertFalse(view.tanks.contains { $0.playerIndex == 2 })
    }

    func testExploredTerrainAndPillboxMemoryRemainAtLastObservedState() throws {
        var state = try openField().snapshot()
        let index = 8 * 64 + 12
        state.terrain[index] = .wall
        state.visibleTileIndicesByPlayer = [1: [index, 10 * 64 + 9]]
        var fog = TankArenaFogOfWarModel()
        fog.ingest(state, playerIndex: 1)
        let pillbox = try XCTUnwrap(fog.rememberedPillboxes.values.first)
        state.tick = 1
        state.terrain[index] = .groundA
        state.pillboxes[0].ownerPlayerIndex = 2
        state.visibleTileIndicesByPlayer = [1: []]
        fog.ingest(state, playerIndex: 1)
        XCTAssertEqual(fog.rememberedTerrain[index], .wall)
        XCTAssertEqual(fog.rememberedPillboxes[pillbox.id]?.ownerPlayerIndex, pillbox.ownerPlayerIndex)
        XCTAssertEqual(fog.state(for: index), .discovered)
        state.tick = 2
        state.visibleTileIndicesByPlayer = [1: [index, 10 * 64 + 9]]
        fog.ingest(state, playerIndex: 1)
        XCTAssertEqual(fog.rememberedTerrain[index], .groundA)
        XCTAssertEqual(fog.rememberedPillboxes[pillbox.id]?.ownerPlayerIndex, 2)
        state.tick = 300; fog.ingest(state, playerIndex: 1)
        state.tick = 0; state.visibleTileIndicesByPlayer = [1: []]; fog.ingest(state, playerIndex: 1)
        XCTAssertTrue(fog.discoveredTileIndices.isEmpty)
        XCTAssertTrue(fog.rememberedPillboxes.isEmpty)
    }

    func testFogMaskBlacksOutUnknownTerrainAndDimsExploredTerrain() {
        var fog = TankArenaFogOfWarModel()
        fog.ingestVisibleTileIndices(Set(0..<9), tileCount: 25)
        fog.ingestVisibleTileIndices(Set(10..<25), tileCount: 25)
        let pixels = fog.maskRGBA(width: 5, height: 5)
        func alpha(x: Int, y: Int, px: Int = 2, py: Int = 2) -> UInt8 {
            pixels[((19 - (y * 4 + py)) * 20 + x * 4 + px) * 4 + 3]
        }
        for py in 0..<4 { for px in 0..<4 { XCTAssertEqual(alpha(x: 4, y: 1, px: px, py: py), 255) } }
        XCTAssertGreaterThanOrEqual(alpha(x: 2, y: 1), 174)
        XCTAssertEqual(alpha(x: 2, y: 3), 0)
    }

    func testBotPatrolDoesNotChooseAnImpassableRiverWaypoint() throws {
        let map = TankArenaRiverValleyMap.generate()
        let simulation = try TankArenaSimulation(config: .battlefield, arenaWidthTiles: 64, arenaHeightTiles: 64, battlefield: map)
        let tank = try XCTUnwrap(simulation.snapshot().tanks.first)
        var memory = TankArenaBotMemory()
        memory.patrolWaypointIndex = 1
        var rng: UInt64 = 42
        var destination: TankArenaVector2?
        _ = TankArenaBotAI.computeBotInput(botTank: tank, memory: &memory, allTanks: [1: tank], pickups: [],
            terrain: map.terrain, arenaWidth: 64, arenaHeight: 64, tick: 0, visionRange: 10, config: .battlefield,
            hasLineOfSight: { _, _ in false }, findPath: { _, target in destination = target; return nil }, rng: &rng)
        let target = try XCTUnwrap(destination)
        XCTAssertTrue(map.terrain[Int(target.y) * map.width + Int(target.x)].isPassable)
    }
}
