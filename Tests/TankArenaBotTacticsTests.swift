import XCTest
@testable import Incursion2

final class TankArenaBotTacticsTests: XCTestCase {
    private let config = TankArenaMapSelection.riverValley.config
    private let plain = Array(repeating: TankArenaTileType.groundA, count: 4096)

    private func arena(_ kind: TankClass) throws -> TankArenaSimulation {
        let sim = try TankArenaSimulation(config: config, humanPlayerCount: 3,
            arenaWidthTiles: 64, arenaHeightTiles: 64, randomSeed: 5, humanPlayerIndices: [2, 3, 4],
            classSelections: [1: kind, 2: .medium, 3: .heavy, 4: .light],
            battlefield: TankArenaMapSelection.riverValley.makeMap())
        var state = sim.snapshot()
        state.terrain = plain
        state.pickups = []
        state.pillboxes = []
        state.tanks[0].position = .init(x: 30.5, y: 30.5)
        state.tanks[1].position = .init(x: 36.5, y: 30.5)
        state.tanks[0].bodyAngle = -.pi / 2
        state.tanks[0].turretAngle = -.pi / 2
        state.tanks[1].bodyAngle = .pi / 2
        for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
        sim.restoreState(from: state)
        return sim
    }

    private func gun(owner: Int = 0) -> TankArenaPillboxState {
        .init(id: 55, position: .init(x: 36.5, y: 32), turretAngle: .pi / 2,
              health: 200, maxHealth: 200, reloadTicksRemaining: 1200, ownerPlayerIndex: owner,
              respawnTicksRemaining: 0)
    }

    func testScoutWaitsForReactionFiresThenSmokesAndFlanksLastSeenHull() throws {
        let sim = try arena(.light)
        var state = sim.snapshot()
        state.tanks[1].turretAngle = .pi / 2
        sim.restoreState(from: state)
        for _ in 0..<7 { sim.advanceTick() }
        XCTAssertTrue(sim.snapshot().projectiles.isEmpty)
        XCTAssertTrue(sim.snapshot().smokeClouds.isEmpty)
        for _ in 0..<5 { sim.advanceTick() }
        let after = sim.snapshot()
        XCTAssertGreaterThan(after.tanks[0].reloadTicksRemaining, 130)
        XCTAssertEqual(after.smokeClouds.map(\.ownerPlayerIndex), [1])
        XCTAssertFalse(sim.playerSnapshot(forPlayerIndex: 1).tanks.contains { $0.playerIndex == 2 })
        for _ in 0..<100 { sim.advanceTick() }
        XCTAssertGreaterThan(abs(sim.snapshot().tanks[0].position.y - 30.5), 0.45)
        let field = TankArenaBotField(terrain: plain, width: 64, height: 64, radius: 0.7)
        let flank = try XCTUnwrap(field.flank(after.tanks[1], from: after.tanks[0].position))
        XCTAssertGreaterThan(abs(flank.y - after.tanks[1].position.y), 2)
    }

    func testScoutPreservesSmokeWhenAlreadyBehindAnUnawareRival() throws {
        let sim = try arena(.light)
        var state = sim.snapshot()
        state.tanks[1].bodyAngle = -.pi / 2
        state.tanks[1].turretAngle = -.pi / 2
        sim.restoreState(from: state)
        for _ in 0..<42 { sim.advanceTick() }
        XCTAssertTrue(sim.snapshot().smokeClouds.isEmpty)
        XCTAssertEqual(sim.snapshot().tanks[0].abilityCooldownTicksRemaining, 0)
        XCTAssertLessThan(sim.snapshot().tanks[1].health, state.tanks[1].health)
    }

    func testScoutPrefersExposedRearAndLeadsOnlyObservedMotion() throws {
        let state = try arena(.light).snapshot()
        var scout = state.tanks[0]
        let front = state.tanks[1]
        var exposed = state.tanks[2]
        exposed.position = .init(x: 38.5, y: 30.5)
        exposed.bodyAngle = -.pi / 2
        let target = TankArenaBotAI.preferredEnemy(for: scout, among: [front, exposed], current: nil)
        XCTAssertEqual(target?.playerIndex, exposed.playerIndex)
        exposed.bodyAngle = 0
        // Centerline passes just below row 31. Only a forward lead enters it.
        scout.position.y = 30.95
        exposed.position.y = scout.position.y
        func aim(_ terrain: [TankArenaTileType]) -> TankArenaVector2 {
            let field = TankArenaBotField(terrain: terrain, width: 64, height: 64, radius: 0.7)
            return TankArenaBotAI.scoutSight(from: scout.position, at: exposed, field: field, config: config)
        }
        // A stationary broadside should be hit on the engine side of center.
        exposed.currentSpeed = 0
        let stationary = aim(plain).y
        XCTAssertLessThan(stationary, -0.02)
        exposed.currentSpeed = -1
        XCTAssertLessThan(aim(plain).y, stationary)
        exposed.currentSpeed = 1.65
        XCTAssertGreaterThan(aim(plain).y, 0)
        var blocked = plain
        blocked[31 * 64 + 37] = .rock
        XCTAssertEqual(aim(blocked).y, 0, accuracy: 0.0001)
    }

    func testVanguardChoosesWoundedVisibleEnemyAndScansOnlyWhenContactBreaks() throws {
        let sim = try arena(.medium)
        var state = sim.snapshot()
        var far = state.tanks[2]
        far.position = .init(x: 39.5, y: 30.5)
        far.health = 5
        XCTAssertEqual(TankArenaBotAI.preferredEnemy(for: state.tanks[0], among: [state.tanks[1], far],
            current: nil)?.playerIndex, 3)
        for _ in 0..<12 { sim.advanceTick() }
        state = sim.snapshot()
        XCTAssertTrue(state.radarPings.isEmpty)
        state.tanks[1].position = .init(x: 43.5, y: 30.5)
        sim.restoreState(from: state)
        sim.advanceTick()
        XCTAssertEqual(sim.snapshot().radarPings.map(\.ownerPlayerIndex), [1])
        XCTAssertTrue(sim.playerSnapshot(forPlayerIndex: 1).tanks.contains { $0.playerIndex == 2 })
        XCTAssertTrue(sim.playerSnapshot(forPlayerIndex: 2).radarPings.isEmpty)
        sim.advanceTick()
        XCTAssertEqual(sim.snapshot().radarPings.count, 1)
    }

    func testJuggernautCallsVisibleWarningAndBacksUpFacingDefender() throws {
        let sim = try arena(.heavy)
        var state = sim.snapshot()
        state.tanks[0].reloadTicksRemaining = 250
        state.pillboxes = [gun(owner: 2)]
        // Already contesting, so the heavy can back into cover.
        state.tanks[0].position.x = 32.5
        sim.restoreState(from: state)
        for _ in 0..<24 { sim.advanceTick() }
        let after = sim.snapshot()
        let strike = try XCTUnwrap(sim.playerSnapshot(forPlayerIndex: 2).artilleryStrikes.first)
        XCTAssertEqual(strike.ownerPlayerIndex, 1)
        XCTAssertEqual(strike.targetPosition, state.tanks[1].position)
        XCTAssertGreaterThan(strike.delayTicksRemaining, 25)
        XCTAssertLessThan(after.tanks[0].currentSpeed, 0)
        XCTAssertEqual(after.tanks[0].bodyAngle, -.pi / 2, accuracy: 0.12)
        XCTAssertGreaterThan(after.tanks[0].abilityCooldownTicksRemaining, 0)
    }

    func testBarrageRequiresVisibleWarningAndReactionTimeAndHonorsMomentum() throws {
        var tank = try arena(.light).snapshot().tanks[0]
        tank.currentSpeed = 1.75
        var memory = TankArenaBotMemory(), rng: UInt64 = 11
        let danger = TankArenaArtilleryStrikeState(id: 61, ownerPlayerIndex: 2,
            targetPosition: tank.position, radiusTiles: 3, delayTicksRemaining: 60, damage: 138)
        func request(_ tick: Int, warnings: [TankArenaArtilleryStrikeState]) -> TankArenaInputState {
            TankArenaBotAI.computeBotInput(botTank: tank, memory: &memory, allTanks: [1: tank], pickups: [],
                warnings: warnings, terrain: plain, arenaWidth: 64, arenaHeight: 64,
                tick: tick, visionRange: 10, config: config, hasLineOfSight: { _, _ in true },
                findPath: { _, _ in nil }, rng: &rng)
        }
        _ = request(1, warnings: [danger])
        XCTAssertEqual(memory.warnedStrike, 61)
        XCTAssertGreaterThan(memory.evadeAfter, 1)
        _ = request(6, warnings: [])
        XCTAssertNil(memory.warnedStrike)
        _ = request(8, warnings: [danger])
        let deadline = memory.evadeAfter
        XCTAssertGreaterThan(deadline, 8)
        let order = request(deadline, warnings: [danger])
        XCTAssertEqual(order.move.x, 1, accuracy: 0.001)
        XCTAssertEqual(order.throttle, 1)
        var blocked = plain
        blocked[30 * 64 + 32] = .rock
        let field = TankArenaBotField(terrain: blocked, width: 64, height: 64, radius: 0.7)
        let escape = try XCTUnwrap(TankArenaBotAI.evade(tank, strike: danger, field: field, occupied: []))
        XCTAssertLessThan(escape.move.x, 0.95)
        tank.invulnerabilityTicksRemaining = 70
        _ = request(deadline + 1, warnings: [danger])
        XCTAssertNil(memory.warnedStrike)
    }

    func testPickupChoiceValuesAllSixToolsAndPassesWastefulOrRiskyCases() throws {
        let state = try arena(.medium).snapshot()
        var tank = state.tanks[0]
        var rival = state.tanks[1]
        func choice(_ kind: TankPickupType, at distance: Double = 2, rivals: [TankArenaTankState] = []) -> TankPickupType? {
            let item = TankArenaPickupState(id: 9, type: kind, position: tank.position + .init(x: distance, y: 0),
                                           isActive: true, respawnTicksRemaining: 0)
            return TankArenaBotAI.preferredPickup(for: tank, pickups: [item], visible: rivals, gun: nil,
                memory: .init(), tick: 1, config: config)?.type
        }
        XCTAssertNil(choice(.health))
        XCTAssertNil(choice(.nuke))
        XCTAssertNil(choice(.ammo))
        tank.health = 42
        tank.reloadTicksRemaining = 140
        for kind in TankPickupType.allCases {
            let visible = kind == .nuke ? [rival] : []
            XCTAssertEqual(choice(kind, rivals: visible), kind)
        }
        tank.reloadTicksRemaining = 12
        XCTAssertNil(choice(.ammo, at: 5))
        tank.speedBoostTicksRemaining = 90
        tank.attackBoostTicksRemaining = 90
        tank.invulnerabilityTicksRemaining = 90
        XCTAssertNil(choice(.shield))
        XCTAssertNil(choice(.speed))
        XCTAssertNil(choice(.attackBoost))
        rival.position.x = 39
        XCTAssertNil(choice(.health, at: 11, rivals: [rival]))
    }

    func testMineRequiresPursuitInventoryClearRearAndForwardEscape() throws {
        let state = try arena(.medium).snapshot()
        var tank = state.tanks[0], enemy = state.tanks[1]
        tank.currentSpeed = 1.2
        enemy.position.x = 25
        enemy.bodyAngle = -.pi / 2
        enemy.currentSpeed = 1.4
        var terrain = plain
        func drops() -> Bool {
            var input = TankArenaInputState.idle
            input.move = .init(x: 1, y: 0)
            input.throttle = 1
            var memory = TankArenaBotMemory()
            let field = TankArenaBotField(terrain: terrain, width: 64, height: 64, radius: 0.78)
            TankArenaBotAI.useEquipment(&input, tank: tank, enemy: enemy, memory: &memory, field: field, config: config)
            return input.dropMine
        }
        XCTAssertTrue(drops())
        tank.minesRemaining = 0
        XCTAssertFalse(drops())
        tank.minesRemaining = 2
        tank.mineCooldownTicksRemaining = 1
        XCTAssertFalse(drops())
        tank.mineCooldownTicksRemaining = 0
        terrain[30 * 64 + 32] = .rock
        XCTAssertFalse(drops())
        terrain = plain
        terrain[30 * 64 + 29] = .water
        XCTAssertFalse(drops())
        terrain = plain
        enemy.currentSpeed = -0.6
        XCTAssertFalse(drops())
    }

    func testLastRepairIsRememberedOutOfSightAndRetiredOnAnEmptyPad() throws {
        var tank = try arena(.medium).snapshot().tanks[0]
        let repair = TankArenaPickupState(id: 4, type: .health, position: .init(x: 24, y: 30.5),
                                          isActive: true, respawnTicksRemaining: 0)
        var memory = TankArenaBotMemory(), rng: UInt64 = 16
        func choose(at tick: Int, padVisible: Bool, items: [TankArenaPickupState]) -> TankArenaInputState {
            TankArenaBotAI.computeBotInput(botTank: tank, memory: &memory, allTanks: [1: tank], pickups: items,
                terrain: plain, arenaWidth: 64, arenaHeight: 64, tick: tick, visionRange: 10, config: config,
                hasLineOfSight: { _, _ in padVisible }, findPath: { a,b in
                    TankArenaPathfinder.findPath(from: a, to: b, terrain: self.plain, width: 64, height: 64,
                                                currentTick: tick, hullRadius: 0.78)
                }, rng: &rng)
        }
        _ = choose(at: 0, padVisible: true, items: [repair])
        XCTAssertEqual(memory.repair?.id, 4)
        tank.health = 22
        XCTAssertLessThan(choose(at: 16, padVisible: false, items: []).move.x, 0)
        XCTAssertEqual(memory.state, .collectPickup)
        _ = choose(at: 20, padVisible: true, items: [])
        XCTAssertNil(memory.repair)
        XCTAssertEqual(memory.state, .patrol)
    }

    func testUnseenMineAndHiddenMotionOrHealthCannotChangeDecisions() throws {
        let clear = try arena(.light), concealed = try arena(.light)
        for sim in [clear, concealed] {
            var state = sim.snapshot()
            for y in 0..<64 { state.terrain[y * 64 + 32] = .rock }
            if sim === concealed {
                state.artilleryStrikes = [.init(id: 11, ownerPlayerIndex: 2,
                    targetPosition: .init(x: 33.6, y: 30.5), radiusTiles: 3, delayTicksRemaining: 600, damage: 138)]
                state.mines = [.init(id: 781, ownerPlayerIndex: 2, position: .init(x: 29.5, y: 34.5),
                                     armTicksRemaining: 200, lifeTicksRemaining: 900)]
                state.tanks[1].health = 1
                state.tanks[1].currentSpeed = 1.3
                state.tanks[1].position.x += 3
            }
            sim.restoreState(from: state)
        }
        for _ in 0..<140 {
            clear.advanceTick()
            concealed.advanceTick()
            XCTAssertEqual(clear.snapshot().tanks[0], concealed.snapshot().tanks[0])
            XCTAssertTrue(concealed.playerSnapshot(forPlayerIndex: 1).mines.isEmpty)
            XCTAssertTrue(concealed.playerSnapshot(forPlayerIndex: 1).artilleryStrikes.isEmpty)
        }
    }

    func testSmokeDeniesGunSightAndRadarDoesNotGiveGunOwnerVision() throws {
        let sim = try arena(.medium)
        var state = sim.snapshot()
        var turret = gun(owner: 2)
        turret.position.y = 30.5
        turret.reloadTicksRemaining = 0
        state.pillboxes = [turret]
        state.smokeClouds = [.init(id: 7, ownerPlayerIndex: 1, position: state.tanks[0].position,
                                   radiusTiles: 3, lifeTicksRemaining: 20)]
        state.radarPings = [.init(id: 9, ownerPlayerIndex: 2, position: turret.position,
                                  radiusTiles: 15, lifeTicksRemaining: 45)]
        sim.restoreState(from: state)
        for _ in 0..<20 { sim.advanceTick() }
        XCTAssertEqual(sim.snapshot().pillboxes[0].reloadTicksRemaining, 0)
        sim.advanceTick()
        XCTAssertGreaterThan(sim.snapshot().pillboxes[0].reloadTicksRemaining, 0)
    }

    func testBotCapturesRebuildsAndSecuresAFullDefenseWithoutAKill() throws {
        let sim = try arena(.medium)
        var state = sim.snapshot()
        state.tanks[1].position = .init(x: 55, y: 15)
        var target = gun()
        target.position.y = 30.5
        target.health = 1
        state.pillboxes = [target]
        sim.restoreState(from: state)
        for _ in 0..<120 { sim.advanceTick() }
        let captured = sim.snapshot().pillboxes[0]
        XCTAssertEqual(captured.ownerPlayerIndex, 1)
        XCTAssertGreaterThan(captured.respawnTicksRemaining, 0)
        XCTAssertNil(captured.defense)
        for _ in 0..<1300 { sim.advanceTick() }
        let secured = sim.snapshot()
        XCTAssertEqual(secured.pillboxes[0].defense?.status, .secured)
        XCTAssertEqual(secured.pillboxes[0].defense?.ticks, 900)
        XCTAssertEqual(secured.scores[0].defenses, 1)
        XCTAssertEqual(secured.tanks[0].kills, 0)
    }
}
