import XCTest
@testable import Incursion2

final class TankArenaDefenseTests: XCTestCase {
    private func defenseExercise() throws -> TankArenaSimulation {
        let region = TankArenaMapSelection.riverValley
        let sim = try TankArenaSimulation(config: region.config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, randomSeed: 8, battlefield: region.makeMap())
        var start = sim.snapshot()
        start.terrain = Array(repeating: .road, count: 4096)
        start.pickups = []
        start.pillboxes = [start.pillboxes[0]]
        start.pillboxes[0].position = .init(x: 31.5, y: 31.5)
        start.pillboxes[0].ownerPlayerIndex = 1
        start.pillboxes[0].reloadTicksRemaining = 9000
        start.tanks[0].position = .init(x: 31.5, y: 34.5)
        start.tanks[0].turretAngle = .pi
        sim.restoreState(from: start)
        return sim
    }

    func testARebuiltGunEarnsOneSeparateDefenseOnlyAfterThirtySeconds() throws {
        let sim = try defenseExercise()
        var snapshot = sim.snapshot()
        snapshot.pillboxes[0].respawnTicksRemaining = 150
        snapshot.pillboxes[0].health = 0
        sim.restoreState(from: snapshot)
        for _ in 1..<150 { sim.advanceTick() }
        XCTAssertNil(sim.snapshot().pillboxes[0].defense)
        for _ in 0..<899 { sim.advanceTick() }
        let before = sim.playerSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(before.pillboxes.first?.defense?.ticks, 899)
        XCTAssertNil(before.scores[0].defenses)
        sim.advanceTick()
        let award = sim.dynamicSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(award.pillboxes.first?.defense?.status, .secured)
        XCTAssertEqual(award.scores[0].defenses, 1)
        XCTAssertEqual(award.scores[0].kills, 0)
        XCTAssertNil(award.winnerPlayerIndex)
        sim.restoreState(from: sim.snapshot())
        for _ in 0..<60 { sim.advanceTick() }
        XCTAssertEqual(sim.snapshot().scores[0].defenses, 1)
        XCTAssertEqual(sim.snapshot().pillboxes[0].defense?.ticks, 900)
    }

    func testDefensePausesAwayOrContestedAndDoesNotRevealHiddenPlayers() throws {
        let sim = try defenseExercise()
        sim.advanceTick()
        var state = sim.snapshot()
        let home = state.tanks[0].position
        state.tanks[0].position.y += 3
        sim.restoreState(from: state)
        for _ in 0..<12 { sim.advanceTick() }
        state = sim.snapshot()
        XCTAssertEqual(state.pillboxes[0].defense?.ticks, 1)
        XCTAssertEqual(state.pillboxes[0].defense?.status, .away)
        state.tanks[0].position = home
        state.tanks[1].position = .init(x: 34.5, y: 31.5)
        sim.restoreState(from: state)
        for _ in 0..<12 { sim.advanceTick() }
        state = sim.snapshot()
        XCTAssertEqual(state.pillboxes[0].defense?.ticks, 1)
        XCTAssertEqual(state.pillboxes[0].defense?.status, .contested)
        let enemy = sim.dynamicSnapshot(forPlayerIndex: 2)
        XCTAssertFalse(enemy.pillboxes.isEmpty)
        XCTAssertNil(enemy.pillboxes[0].defense)
        state.smokeClouds = [.init(id: 77, ownerPlayerIndex: 2, position: state.tanks[1].position,
                                   radiusTiles: 1, lifeTicksRemaining: 60)]
        sim.restoreState(from: state)
        sim.advanceTick()
        let owner = sim.playerSnapshot(forPlayerIndex: 1)
        XCTAssertFalse(owner.tanks.contains { $0.playerIndex == 2 })
        XCTAssertEqual(owner.pillboxes.first?.defense?.ticks, 2)
        XCTAssertEqual(owner.pillboxes.first?.defense?.status, .holding)
        state = sim.snapshot()
        state.tanks[0].health = 0
        state.tanks[0].respawnTicksRemaining = 30
        sim.restoreState(from: state)
        sim.advanceTick()
        XCTAssertEqual(sim.snapshot().pillboxes[0].defense?.ticks, 2)
    }

    func testRecaptureClearsProgressAndPracticeHasNoSideScore() throws {
        let sim = try defenseExercise()
        sim.advanceTick()
        var state = sim.snapshot()
        state.pillboxes[0].health = 1
        state.tanks[1].position = .init(x: 31.5, y: 28.5)
        state.tanks[1].turretAngle = 0
        sim.restoreState(from: state)
        sim.submit(.init(id: 1, kind: .fire, observedTick: 1, life: 0), for: 2)
        for _ in 0..<12 { sim.advanceTick() }
        XCTAssertEqual(sim.snapshot().pillboxes[0].ownerPlayerIndex, 2)
        XCTAssertNil(sim.snapshot().pillboxes[0].defense)
        XCTAssertTrue(sim.snapshot().scores.allSatisfy { $0.defenses == nil })
        let crossing = try Crossing.read()
        XCTAssertNil(try crossing.simulation(heavy: false, duel: false, equipped: true).matchRules.turretDefenseSeconds)
        XCTAssertEqual(try crossing.simulation(heavy: false, duel: true, equipped: true).matchRules.turretDefenseSeconds, 30)
        XCTAssertNil(TankArenaMapSelection.trainingGround.config.rules.turretDefenseSeconds)
    }

    @MainActor
    func testRematchesSwapOppositeAuthoredStartsAndKeepTankClasses() throws {
        let lobby = TankArenaLobbyState()
        for map in TankArenaMapSelection.battlefields {
            lobby.selectMap(map)
            lobby.startSoloMatch()
            let original = try map.makeMap()
            for swap in [false, true, false] {
                XCTAssertEqual(lobby.swapApproaches, swap)
                let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1, classSelections: [1: .heavy],
                    humanPlayerIndices: [1, 2], randomSeed: lobby.matchRandomSeed, map: map,
                    swapApproaches: lobby.swapApproaches)
                let tank = try XCTUnwrap(driver.latest?.tanks.first)
                let spawn = swap ? 1 : 0
                XCTAssertEqual(tank.position, original.spawnPoints[spawn])
                XCTAssertEqual(tank.turretAngle, original.facing[spawn].turret)
                XCTAssertEqual(tank.tankClass, .heavy)
                XCTAssertEqual(driver.latest?.tanks.count, 1)
                let starts = try map.makeMap(swapApproaches: swap)
                for slot in 0..<4 {
                    XCTAssertEqual(starts.spawnPoints[slot], original.spawnPoints[swap ? slot ^ 1 : slot])
                    for other in starts.spawnPoints.dropFirst(slot + 1) {
                        XCTAssertGreaterThan((other - starts.spawnPoints[slot]).length, 15)
                    }
                }
                var end = try XCTUnwrap(driver.latest)
                end.winnerPlayerIndex = 1
                end.scores[0].defenses = 2
                lobby.matchEnded(end)
                XCTAssertEqual(lobby.matchPlayerStats[1]?.defenses, 2)
                driver.stop()
                lobby.startSoloMatch()
            }
            lobby.leaveMatch()
        }
        let crossing = try Crossing.read()
        let left = try crossing.simulation(heavy: true, duel: true, equipped: true).snapshot().tanks
        let right = try crossing.simulation(heavy: true, duel: true, equipped: true, swapApproaches: true).snapshot().tanks
        XCTAssertEqual(left[0].position, right[1].position)
        XCTAssertEqual(left[1].position, right[0].position)
        XCTAssertGreaterThan((right[1].position - right[0].position).length, 15)
        XCTAssertEqual(left.map(\.tankClass), right.map(\.tankClass))
    }
}
