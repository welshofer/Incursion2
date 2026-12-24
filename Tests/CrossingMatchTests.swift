import Foundation
import XCTest
@testable import Incursion2

final class CrossingMatchTests: XCTestCase {
    private func battle(_ region: TankArenaMapSelection, vehicle: TankClass = .medium) throws -> TankArenaSimulation {
        try TankArenaSimulation(config: region.config, humanPlayerCount: 4, arenaWidthTiles: 64, arenaHeightTiles: 64,
            humanPlayerIndices: [1, 2, 3, 4], classSelections: [1: vehicle, 2: .heavy, 3: .light, 4: .medium],
            battlefield: region.makeMap(), trainingMode: region.isTraining)
    }

    @MainActor
    func testColdStartOpensPlayableCrossingAndLobbyReturnsToTheSameMap() throws {
        let lobby = TankArenaLobbyState.opening()
        XCTAssertEqual(lobby.phase, .inMatch)
        XCTAssertEqual(lobby.matchMap, .riverValley)
        XCTAssertEqual(lobby.crossingDeployment, "river/1/vanguard/range")
        let code = try XCTUnwrap(lobby.crossingDeployment)
        let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: lobby.matchLocalPlayerIndex,
            classSelections: lobby.matchClassSelections, humanPlayerIndices: lobby.matchHumanPlayerIndices,
            randomSeed: lobby.matchRandomSeed, map: lobby.matchMap)
        let soloTerrain = try XCTUnwrap(driver.latest?.terrain)
        try driver.stageCrossing(XCTUnwrap(Crossing.Deployment(code)))
        let scene = try XCTUnwrap(driver.latest)
        XCTAssertEqual(scene.terrain, soloTerrain)
        XCTAssertEqual(scene.tanks.first?.position, try Crossing.read().tanks[0].point)
        XCTAssertEqual(scene.tanks.first?.tankClass, .medium)
        XCTAssertEqual(scene.tanks.map(\.playerIndex), [1])
        XCTAssertTrue(scene.pickups.contains { $0.type == .shield })
        XCTAssertEqual(scene.tanks.first?.minesRemaining, 3)
        driver.ready = true
        driver.advance(at: 0)
        var input = TankArenaInputState.idle
        input.throttle = 1
        input.dropMine = true
        driver.setInput(input, at: 0)
        driver.advance(at: 0.2)
        XCTAssertEqual(driver.latest?.mines.count, 1)
        XCTAssertGreaterThan(try XCTUnwrap(driver.latest?.tanks.first?.position.x), scene.tanks[0].position.x)
        try driver.stageCrossing(XCTUnwrap(Crossing.Deployment("canyon/1/scout/duel")))
        XCTAssertEqual(driver.latest?.tanks.first?.tankClass, .light)
        XCTAssertEqual(driver.latest?.tanks.map(\.playerIndex), [1])
        XCTAssertEqual(driver.latest?.mines.count, 0)
        XCTAssertEqual(driver.latest?.terrain, try TankArenaMapSelection.canyonPass.makeMap().terrain)
        driver.stop()
        lobby.leaveMatch()
        XCTAssertEqual(lobby.phase, .idle)
        lobby.selectedClass = .light
        lobby.startCrossing()
        XCTAssertEqual(lobby.crossingDeployment, "river/1/scout/range")
        lobby.leaveMatch()
        lobby.startSoloMatch()
        XCTAssertNil(lobby.crossingDeployment)
        XCTAssertEqual(lobby.matchClassSelections[1], .light)
    }

    private func checkOpening(_ simulation: TankArenaSimulation, field: Crossing.Field,
                              separation: Double, context: String) {
        let state = simulation.snapshot()
        let config = field.base.config
        XCTAssertEqual(state.tanks.count, field.playerCount, context)
        for (index, tank) in state.tanks.enumerated() {
            let view = simulation.playerSnapshot(forPlayerIndex: tank.playerIndex)
            XCTAssertEqual(view.tanks.map(\.playerIndex), [tank.playerIndex], context)
            XCTAssertTrue(view.lastKnownEnemyPositions.isEmpty, context)
            XCTAssertTrue(view.audibleEngines?.isEmpty == true, context)
            for opponent in state.tanks.dropFirst(index + 1) {
                XCTAssertGreaterThanOrEqual((opponent.position - tank.position).length, separation,
                    "\(context) players \(tank.playerIndex) and \(opponent.playerIndex)")
            }
            for gun in state.pillboxes {
                XCTAssertGreaterThan((gun.position - tank.position).length, config.pillbox.rangeTiles, context)
            }
            for supply in state.pickups {
                XCTAssertGreaterThan((supply.position - tank.position).length, config.physics.pickupConsumeRadius, context)
            }
            // Leave room to turn the largest hull and drive out along its initial heading.
            let forward = TankArenaVector2(x: -sin(tank.bodyAngle), y: cos(tank.bodyAngle))
            for step in 0...8 {
                let point = tank.position + forward * (Double(step) / 2)
                XCTAssertFalse(TankArenaCollision.isBlocked(point, radius: TankArenaCollision.hullRadius(for: .heavy),
                    width: 64, height: 64, terrain: state.terrain), "\(context) player \(tank.playerIndex) at \(point)")
            }
        }
    }

    func testSoloAndGameCenterDeployAllFourPlayersOnSeparateApproaches() throws {
        for field in [Crossing.Field.river, .canyon] {
            let map = try field.base.makeMap()
            for humans in 1...4 {
                let sim = try TankArenaSimulation(config: field.base.config, humanPlayerCount: humans,
                    arenaWidthTiles: map.width, arenaHeightTiles: map.height,
                    humanPlayerIndices: Set(1...humans), battlefield: map)
                checkOpening(sim, field: field, separation: 40, context: "\(field) with \(humans) humans")
                for player in 1...humans {
                    let full = try roundTrip(sim.playerSnapshot(forPlayerIndex: player), as: .fullSnapshot)
                    let delta = try roundTrip(sim.dynamicSnapshot(forPlayerIndex: player), as: .dynamicState)
                    XCTAssertEqual(full.tanks.map(\.playerIndex), [player])
                    XCTAssertEqual(delta.tanks, full.tanks)
                }
            }
        }
    }

    func testEvenFourJuggernautsCanDriveOutBeforeComingUnderFire() throws {
        for region in TankArenaMapSelection.battlefields {
            let sim = try TankArenaSimulation(config: region.config, humanPlayerCount: 4,
                arenaWidthTiles: 64, arenaHeightTiles: 64, humanPlayerIndices: [1, 2, 3, 4],
                classSelections: [1: .heavy, 2: .heavy, 3: .heavy, 4: .heavy], battlefield: region.makeMap())
            let start = sim.snapshot()
            var forward = TankArenaInputState.idle
            forward.throttle = 1
            for _ in 0..<(10 * TankArenaSimulation.ticksPerSecond) {
                for tank in start.tanks { sim.setInput(for: tank.playerIndex, input: forward) }
                sim.advanceTick()
                guard sim.snapshot().projectiles.isEmpty else {
                    return XCTFail("A turret fired on the opening approach in \(region)")
                }
            }
            for (before, after) in zip(start.tanks, sim.snapshot().tanks) {
                XCTAssertEqual(after.health, before.health)
                XCTAssertGreaterThan((after.position - before.position).length, 8, "\(region) player \(after.playerIndex)")
                XCTAssertEqual(sim.playerSnapshot(forPlayerIndex: after.playerIndex).tanks.map(\.playerIndex), [after.playerIndex])
            }
        }
    }

    func testEveryRouteStartsClearOfOpponentsAndNeutralTurrets() throws {
        let layout = try Crossing.read()
        for field in Crossing.Field.allCases {
            let physics = field.base.config.physics
            let beyondCannon = (physics.maximumShellRangeTiles ?? 22) + physics.tankHitRadius
            for lane in try Crossing.Site.read(field).routes.indices {
                for vehicle in TankClass.allCases {
                    for duel in [false, true] {
                        let sim = try layout.simulation(heavy: vehicle == .heavy, duel: duel,
                            field: field, lane: lane, scout: vehicle == .light, equipped: true)
                        let context = "\(field) lane \(lane) \(vehicle) duel=\(duel)"
                        checkOpening(sim, field: field, separation: duel ? max(25, beyondCannon) : 12, context: context)
                    }
                }
            }
        }
    }

    @MainActor
    func testRestartAfterContactRestoresAnEmptyApproach() throws {
        let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1, classSelections: nil,
            humanPlayerIndices: [1], randomSeed: 9)
        defer { driver.stop() }
        let deployment = try XCTUnwrap(Crossing.Deployment("river/1/vanguard/duel"))
        try driver.stageCrossing(deployment)
        let opening = try XCTUnwrap(driver.latest)
        XCTAssertEqual(opening.tanks.map(\.playerIndex), [1])
        driver.ready = true
        driver.advance(at: 0)
        var drive = TankArenaInputState.idle
        drive.throttle = 1
        for step in 1...150 {
            let time = Double(step) / 10
            driver.setInput(drive, at: time)
            driver.advance(at: time)
            if driver.latest?.tanks.count ?? 0 > 1 { break }
        }
        XCTAssertGreaterThan(try XCTUnwrap(driver.latest?.tanks.count), 1, "The bridge should still see combat")
        try driver.stageCrossing(deployment)
        let restart = try XCTUnwrap(driver.latest)
        XCTAssertEqual(restart.tanks, opening.tanks)
        XCTAssertTrue(restart.lastKnownEnemyPositions.isEmpty)
        XCTAssertEqual(restart.audibleEngines, opening.audibleEngines)
    }

    func testAllBridgeRoutesUseTheBiggerMapsWithEquipmentAndDistinctReloads() throws {
        let layout = try Crossing.read()
        for region in Crossing.Field.allCases {
            for lane in 0..<(region == .crossing ? 1 : 3) {
                for (vehicle, seconds) in [(TankClass.light, 5.0), (.medium, 7.5), (.heavy, 10.0)] {
                    let simulation = try layout.simulation(heavy: vehicle == .heavy, duel: false,
                        field: region, lane: lane, scout: vehicle == .light, equipped: true)
                    let state = simulation.snapshot()
                    XCTAssertEqual(state.pillboxes.count, region == .crossing ? 2 : 4)
                    XCTAssertEqual(state.pickups.count, region == .crossing ? 6 : 12)
                    XCTAssertEqual(Set(state.pickups.map(\.type)), Set(TankPickupType.allCases))
                    XCTAssertEqual(state.tanks.first?.tankClass, vehicle)
                    if region != .crossing {
                        for tank in state.tanks {
                            XCTAssertTrue(state.pillboxes.allSatisfy { ($0.position - tank.position).length > 10 })
                        }
                    }
                    var input = TankArenaInputState.idle
                    input.firing = true
                    simulation.setInput(for: 1, input: input)
                    simulation.advanceTick()
                    XCTAssertEqual(simulation.snapshot().tanks[0].reloadTicksRemaining, Int(30 * seconds))
                }
            }
        }
    }

    func testWorkingTurretsFireAndCanBeCapturedOnBothBattlefields() throws {
        for region in TankArenaMapSelection.battlefields {
            let simulation = try battle(region)
            var state = simulation.snapshot()
            let gun = state.pillboxes[0]
            state.tanks[0].position = .init(x: gun.position.x, y: gun.position.y + 3)
            state.tanks[0].invulnerabilityTicksRemaining = 0
            state.pillboxes[0].reloadTicksRemaining = 0
            state.pillboxes[0].turretAngle = 0.45
            simulation.restoreState(from: state)
            var fired = false
            for _ in 0..<60 {
                simulation.advanceTick()
                if simulation.snapshot().projectiles.contains(where: { $0.ownerPlayerIndex == 0 }) { fired = true }
            }
            XCTAssertTrue(fired, "Autonomous gun failed to fire on \(region)")
            XCTAssertLessThan(simulation.snapshot().tanks[0].health, state.tanks[0].health)
            state = simulation.snapshot()
            state.pillboxes[0].health = 1
            state.tanks[0].turretAngle = .pi
            simulation.restoreState(from: state)
            var fire = TankArenaInputState.idle
            fire.firing = true
            simulation.setInput(for: 1, input: fire)
            for _ in 0..<20 { simulation.advanceTick() }
            let captured = simulation.snapshot().pillboxes[0]
            XCTAssertEqual(captured.ownerPlayerIndex, 1)
            XCTAssertEqual(captured.health, 0)
            for _ in 0...captured.respawnTicksRemaining { simulation.advanceTick() }
            XCTAssertEqual(simulation.snapshot().pillboxes[0].ownerPlayerIndex, 1)
            XCTAssertGreaterThan(simulation.snapshot().pillboxes[0].health, 0)
        }
    }

    func testFullStrengthNeutralTurretCanBeTakenAndDefendsItsNewOwner() throws {
        let layout = try Crossing.read()
        for field in [Crossing.Field.river, .canyon] {
            for drive in [false, true] {
                let test = "\(field) \(drive ? "Free Drive" : "battle")"
                let sim = try drive
                    ? layout.simulation(heavy: true, duel: false, field: field, lane: 1, equipped: true)
                    : battle(field.base, vehicle: .heavy)
                var state = sim.snapshot()
                let pad = state.pillboxes[0]
                XCTAssertEqual(pad.health, 200)
                XCTAssertEqual(pad.ownerPlayerIndex, 0)
                // Start in line of sight and face the enemy with the thickest armor.
                // No health, damage, projectile, reload or respawn overrides.
                state.tanks[0].position = .init(x: pad.position.x, y: pad.position.y + 3)
                state.tanks[0].turretAngle = .pi
                state.tanks[0].bodyAngle = .pi
                sim.restoreState(from: state)
                var shells = 0
                var returnFire = false
                var fire = TankArenaInputState.idle
                fire.firing = true
                for tick in 0..<950 {
                    if tick.isMultiple(of: 300) {
                        sim.setInput(for: 1, input: fire)
                        shells += 1
                    }
                    sim.advanceTick()
                    let shot = sim.snapshot()
                    if shot.damageEvents.contains(where: { $0.sourcePlayerIndex == 0 && $0.targetPlayerIndex == 1 }) {
                        returnFire = true
                    }
                    if shot.pillboxes[0].ownerPlayerIndex == 1 { break }
                }
                let wreck = sim.snapshot().pillboxes[0]
                XCTAssertTrue(returnFire, test)
                XCTAssertEqual(shells, 4, test)
                XCTAssertEqual(wreck.health, 0, test)
                XCTAssertEqual(wreck.ownerPlayerIndex, 1, test)
                XCTAssertEqual(wreck.respawnTicksRemaining, 150, test)
                XCTAssertTrue(sim.snapshot().tanks[0].isAlive, test)
                for _ in 0..<150 { sim.advanceTick() }
                state = sim.snapshot()
                XCTAssertEqual(state.pillboxes[0].ownerPlayerIndex, 1, test)
                XCTAssertEqual(state.pillboxes[0].health, 200, test)
                // The new owner stays closer than the hostile tank. The gun must
                // pass over its owner, track the new target and actually land a hit.
                if field == .river {
                    // The orchard south of the battery blocks sight. No shot should
                    // pierce it just because the turret has changed owners.
                    state.tanks[1].position = .init(x: pad.position.x, y: pad.position.y - 4)
                    sim.restoreState(from: state)
                    for _ in 0..<240 { sim.advanceTick() }
                    XCTAssertEqual(sim.snapshot().tanks[1].health, state.tanks[1].health)
                    XCTAssertEqual(sim.snapshot().tanks[0].health, state.tanks[0].health)
                    state = sim.snapshot()
                }
                state.tanks[1].position = .init(x: pad.position.x + 4, y: pad.position.y)
                let ownerHealth = state.tanks[0].health
                let enemyHealth = state.tanks[1].health
                sim.restoreState(from: state)
                var credited = false
                var turned = false
                for _ in 0..<265 {
                    sim.advanceTick()
                    let frame = sim.snapshot()
                    if abs(frame.pillboxes[0].turretAngle) > 1.4 { turned = true }
                    if frame.damageEvents.contains(where: { $0.sourcePlayerIndex == 1 && $0.targetPlayerIndex == 2 }) {
                        credited = true
                        break
                    }
                }
                XCTAssertTrue(turned, test)
                XCTAssertTrue(credited, test)
                XCTAssertLessThan(sim.snapshot().tanks[1].health, enemyHealth, test)
                XCTAssertEqual(sim.snapshot().tanks[0].health, ownerHealth, test)
                print("Capture \(test): \(shells) rounds, rebuilt at \(wreck.respawnTicksRemaining) ticks, owner \(ownerHealth), enemy \(enemyHealth) -> \(sim.snapshot().tanks[1].health)")
            }
        }
    }

    func testActualSupplyPadsAndArmedMinesRespectPlayerVisibility() throws {
        for region in TankArenaMapSelection.battlefields {
            let sim = try battle(region)
            var state = sim.snapshot()
            let pad = try XCTUnwrap(state.pickups.first { $0.type == .shield })
            state.tanks[0].position = pad.position
            state.tanks[0].invulnerabilityTicksRemaining = 0
            state.tanks[0].bodyAngle = .pi
            sim.restoreState(from: state)
            var input = TankArenaInputState.idle
            input.dropMine = true
            sim.setInput(for: 1, input: input)
            sim.advanceTick()
            let local = sim.playerSnapshot(forPlayerIndex: 1)
            XCTAssertEqual(local.tanks.first?.minesRemaining, 2)
            XCTAssertEqual(local.tanks.first?.invulnerabilityTicksRemaining, 60)
            XCTAssertEqual(local.pickups.first { $0.id == pad.id }?.collection?.durationTicks, 60)
            XCTAssertEqual(local.mines.count, 1)
            XCTAssertGreaterThan(try XCTUnwrap(local.mines.first?.armTicksRemaining), 0)
            for _ in 0..<12 { sim.advanceTick() }
            state = sim.snapshot()
            let armed = try XCTUnwrap(state.mines.first)
            XCTAssertEqual(armed.armTicksRemaining, 0)
            state.tanks[0].position = try region.makeMap().spawnPoints[0]
            state.tanks[1].position = armed.position
            state.tanks[1].invulnerabilityTicksRemaining = 0
            sim.restoreState(from: state)
            XCTAssertTrue(sim.playerSnapshot(forPlayerIndex: 2).mines.isEmpty)
            sim.advanceTick()
            XCTAssertTrue(sim.snapshot().mines.isEmpty)
            XCTAssertTrue(sim.snapshot().impacts.contains { $0.type == .mineDetonation })
            XCTAssertLessThan(sim.snapshot().tanks[1].health, state.tanks[1].health)
        }
    }
}

// Exercise the actual objectives with two drivers and the same restricted packets
// used by the Game Center host. No live Game Center account is needed for these tests.
extension CrossingMatchTests {
    private func fieldMatch(_ field: Crossing.Field) throws -> TankArenaSimulation {
        let map = try Crossing.read().battlefield(for: field, lane: field.center)
        var config = field.base.config
        config.rules.maxPlayers = field.playerCount
        config.pillbox.count = map.pillboxSpawnPoints.count
        config.pickups.spawnPointCount = map.pickupSpawnPoints.count
        return try TankArenaSimulation(config: config, humanPlayerCount: field.playerCount,
            arenaWidthTiles: map.width, arenaHeightTiles: map.height,
            humanPlayerIndices: Set(1...field.playerCount),
            classSelections: [1: .heavy, 2: .heavy, 3: .medium, 4: .light], battlefield: map)
    }

    private func roundTrip<T: Codable>(_ value: T, as type: TankArenaMessageType) throws -> T {
        let packet = try XCTUnwrap(TankArenaMessageSerializer.encode(value, type: type))
        let decoded = try XCTUnwrap(TankArenaMessageSerializer.decode(data: packet))
        return try XCTUnwrap(TankArenaMessageSerializer.decodePayload(T.self, from: decoded.payload))
    }

    func testMovingTankDropsPrivateMineAndPursuerTriggersIt() throws {
        for field in Crossing.Field.allCases {
            let sim = try fieldMatch(field)
            var start = sim.snapshot()
            // Both tanks face east through the center of the map. From here on
            // they move entirely via throttle, including the collision with the mine.
            for index in [0, 1] {
                start.tanks[index].position = .init(x: index == 0 ? 32.82 : 28.4, y: 32.5)
                start.tanks[index].bodyAngle = -.pi / 2
                start.tanks[index].turretAngle = -.pi / 2
            }
            sim.restoreState(from: start)
            var drive = TankArenaInputState.idle
            drive.throttle = 1
            for tick in 1...90 {
                drive.dropMine = tick < 10  // repeated requests during cooldown spend only one
                sim.setInput(for: 1, input: drive)
                sim.advanceTick()
                if tick == 9 || tick == 10 {
                    XCTAssertEqual(sim.snapshot().mines.first?.armTicksRemaining, 10 - tick, field.rawValue)
                }
            }
            let trail = sim.snapshot()
            let mine = try XCTUnwrap(trail.mines.first)
            XCTAssertEqual(trail.tanks[0].minesRemaining, 2)
            XCTAssertGreaterThan(trail.tanks[0].position.x - mine.position.x, 1.5)
            for player in 1...field.playerCount {
                let full = try roundTrip(sim.playerSnapshot(forPlayerIndex: player), as: .fullSnapshot)
                let delta = try roundTrip(sim.dynamicSnapshot(forPlayerIndex: player), as: .dynamicState)
                let expected = player == 1 ? [mine] : []
                XCTAssertEqual(full.mines, expected)
                XCTAssertEqual(delta.mines, expected)
                if player == 2 { XCTAssertTrue(full.tanks.contains { $0.playerIndex == 1 }) }
            }
            for _ in 0..<260 {
                sim.setInput(for: 2, input: drive)
                sim.advanceTick()
                if sim.snapshot().mines.isEmpty { break }
            }
            let hit = sim.snapshot()
            XCTAssertTrue(hit.mines.isEmpty, field.rawValue)
            XCTAssertTrue(hit.impacts.contains { $0.type == .mineDetonation })
            XCTAssertTrue(hit.damageEvents.contains { $0.sourcePlayerIndex == 1 && $0.targetPlayerIndex == 2 })
            XCTAssertEqual(hit.tanks[0].health, start.tanks[0].health)
            XCTAssertEqual(start.tanks[1].health - hit.tanks[1].health, 40)
        }
    }

    func testEveryTurretCanChangeHandsTwiceAndReplicatesItsOwner() throws {
        for field in Crossing.Field.allCases {
            let map = try Crossing.read().battlefield(for: field, lane: field.center)
            for (index, pad) in map.pillboxSpawnPoints.enumerated() {
                let sim = try fieldMatch(field)
                let site = "\(field) turret \(index + 1)"
                // Find an unobstructed firing line without changing any terrain.
                let directions = [(0, 1), (0, -1), (1, 0), (-1, 0)]
                let (dx, dy) = try XCTUnwrap(directions.first { dx, dy in
                    (1...3).allSatisfy { distance in
                        let x = Int(pad.x) + dx * distance
                        let y = Int(pad.y) + dy * distance
                        guard (0..<map.width).contains(x), (0..<map.height).contains(y) else { return false }
                        let tile = map.terrain[y * map.width + x]
                        return tile.isPassable && tile != .forest
                    }
                }, site)
                let heading = atan2(Double(dx), -Double(dy))
                for player in [1, 2] {
                    var state = sim.snapshot()
                    XCTAssertEqual(state.pillboxes[index].health, 200, site)
                    XCTAssertEqual(state.pillboxes[index].ownerPlayerIndex, player - 1, site)
                    if player == 2 { state.tanks[0].position = map.spawnPoints[0] }
                    state.tanks[player - 1].position = .init(x: pad.x + 3 * Double(dx), y: pad.y + 3 * Double(dy))
                    state.tanks[player - 1].bodyAngle = heading
                    state.tanks[player - 1].turretAngle = heading
                    sim.restoreState(from: state)
                    var shot = TankArenaInputState.idle
                    shot.firing = true
                    for tick in 0..<950 {
                        if tick.isMultiple(of: 300) { sim.setInput(for: player, input: shot) }
                        sim.advanceTick()
                        if sim.snapshot().pillboxes[index].ownerPlayerIndex == player { break }
                    }
                    let id = state.pillboxes[index].id
                    let full = try roundTrip(sim.playerSnapshot(forPlayerIndex: player), as: .fullSnapshot)
                    let wreck = try XCTUnwrap(full.pillboxes.first { $0.id == id }, site)
                    XCTAssertEqual(wreck.ownerPlayerIndex, player, site)
                    XCTAssertEqual(wreck.health, 0, site)
                    XCTAssertEqual(wreck.respawnTicksRemaining, 150, site)
                    for _ in 0..<150 { sim.advanceTick() }
                    let delta = try roundTrip(sim.dynamicSnapshot(forPlayerIndex: player), as: .dynamicState)
                    let rebuilt = try XCTUnwrap(delta.pillboxes.first { $0.id == id }, site)
                    XCTAssertEqual(rebuilt.ownerPlayerIndex, player, site)
                    XCTAssertEqual(rebuilt.health, 200, site)
                    XCTAssertTrue(sim.snapshot().tanks[player - 1].isAlive, site)
                }
            }
        }
    }
}

extension CrossingMatchTests {
    func testPackagedFieldModelsAndRealControlBindings() throws {
        let layout = try Crossing.read()
        func frame(_ state: TankArenaSnapshot, map: TankArenaMapSelection,
                   round: Int? = nil, deployment: String? = nil) -> GodotFrame {
            GodotFrame(studyVariant: deployment, studyRound: round, map: map, localPlayer: 1,
                solo: deployment != nil, snapshot: state, terrain: state.terrain,
                fog: Data(repeating: 0, count: 4096), pillboxMemory: state.pillboxes)
        }
        let river = try layout.simulation(heavy: false, duel: false, field: .river, lane: 1, equipped: true)
        let online = try battle(.riverValley)
        let opening = river.playerSnapshot(forPlayerIndex: 1)
        var input = TankArenaInputState.idle
        input.dropMine = true
        online.setInput(for: 1, input: input)
        online.advanceTick()
        var allEquipment = online.snapshot()
        allEquipment.pillboxes[0].turretAngle = 0.6
        // The omniscient fixture exercises all meshes, even outside the initial field of view.
        let frames = [
            frame(opening, map: .riverValley, round: 1, deployment: "river/1/vanguard/range"),
            frame(allEquipment, map: .riverValley, round: 2, deployment: "river/1/vanguard/duel"),
            frame(try battle(.canyonPass, vehicle: .light).snapshot(), map: .canyonPass, round: 3,
                  deployment: "canyon/1/scout/duel"),
            frame(try layout.simulation(heavy: true, duel: false, equipped: true).snapshot(),
                  map: .riverValley, round: 4, deployment: "crossing/0/juggernaut/range"),
            frame(online.playerSnapshot(forPlayerIndex: 1), map: .riverValley)
        ]
        let resources = try XCTUnwrap(Bundle.main.resourceURL)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let inputURL = dir.appendingPathComponent("frames.json")
        try JSONEncoder().encode(frames).write(to: inputURL)
        let logURL = dir.appendingPathComponent("output.txt")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: logURL)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = resources.appendingPathComponent("GodotRuntime/Godot.app/Contents/MacOS/Godot")
        process.arguments = ["--headless", "--path", resources.appendingPathComponent("GodotGame").path,
                             "--quit-after", "120", "--script", "res://tests/field_match_check.gd", "--", inputURL.path]
        var environment = ProcessInfo.processInfo.environment
        environment["HOME"] = dir.path
        environment["CFFIXED_USER_HOME"] = dir.path
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        process.waitUntilExit()
        let log = try String(contentsOf: logURL, encoding: .utf8)
        XCTAssertEqual(process.terminationStatus, 0, log)
        XCTAssertTrue(log.contains("FIELD CONTROLS:") && !log.contains("ERROR:"), log)
    }
}
