import XCTest
@testable import Incursion2

final class TankArenaPickupFeedbackTests: XCTestCase {
    private func collect(_ type: TankPickupType, health: Int = 50, reload: Int = 60) throws -> TankArenaSimulation {
        let simulation = try TankArenaSimulation(config: Incursion2Battlefield.config,
            humanPlayerCount: 4, arenaWidthTiles: 64, arenaHeightTiles: 64,
            humanPlayerIndices: [1, 2, 3, 4], battlefield: Incursion2Battlefield.generate())
        var state = simulation.snapshot()
        state.tanks[0].health = health
        state.tanks[0].reloadTicksRemaining = reload
        state.tanks[0].invulnerabilityTicksRemaining = 0
        state.pickups = [.init(id: 901, type: type, position: state.tanks[0].position,
                               isActive: true, respawnTicksRemaining: 0)]
        simulation.restoreState(from: state); simulation.advanceTick()
        return simulation
    }

    func testAllPickupTypesReportRealBenefitsAndSurviveSerialization() throws {
        for type in TankPickupType.allCases {
            let simulation = try collect(type)
            let snapshot = simulation.playerSnapshot(forPlayerIndex: 1)
            let pickup = try XCTUnwrap(snapshot.pickups.first)
            let event = try XCTUnwrap(pickup.collection)
            XCTAssertFalse(pickup.isActive)
            XCTAssertEqual(event.playerIndex, 1); XCTAssertEqual(event.tick, snapshot.tick)
            let tank = try XCTUnwrap(snapshot.tanks.first { $0.playerIndex == 1 })
            switch type {
            case .health: XCTAssertEqual(event.healthRestored, 40); XCTAssertEqual(tank.health, 90)
            case .ammo: XCTAssertEqual(event.reloadTicksRemoved, 24); XCTAssertEqual(tank.reloadTicksRemaining, 35)
            case .shield: XCTAssertEqual(event.durationTicks, 60); XCTAssertEqual(tank.invulnerabilityTicksRemaining, 60)
            case .speed: XCTAssertEqual(event.durationTicks, 120); XCTAssertEqual(tank.speedBoostTicksRemaining, 120)
            case .attackBoost: XCTAssertEqual(event.durationTicks, 120); XCTAssertEqual(tank.attackBoostTicksRemaining, 120)
            case .nuke: XCTAssertTrue(snapshot.impacts.contains { $0.type == .nuke })
            }
            let decoded = try JSONDecoder().decode(TankArenaPickupState.self, from: JSONEncoder().encode(pickup))
            XCTAssertEqual(decoded.collection, event)
            for _ in 0..<5 { simulation.advanceTick() }
            XCTAssertEqual(simulation.playerSnapshot(forPlayerIndex: 1).pickups.first?.collection, event)
        }
    }

    func testAlreadyFullHealthAndReadyCannonReportNoBenefit() throws {
        XCTAssertEqual(try collect(.health, health: 120).snapshot().pickups.first?.collection?.healthRestored, 0)
        XCTAssertEqual(try collect(.ammo, reload: 0).snapshot().pickups.first?.collection?.reloadTicksRemoved, 0)
    }

    private func blastMatch(rewards: Bool = true) throws -> TankArenaSimulation {
        var config = TankArenaMapSelection.riverValley.config
        config.rules.spawnInvulnerabilitySeconds = 0
        config.killRewards.enabled = rewards
        config.pickups.enabled = [.nuke]
        let center = TankArenaVector2(x: 20.5, y: 20.5)
        let map = TankArenaMapGenerator.GeneratedMap(
            terrain: Array(repeating: .road, count: 4096), width: 64, height: 64,
            spawnPoints: [center, .init(x: 22.5, y: 20.5), .init(x: 18.5, y: 20.5), .init(x: 26.5, y: 20.5)],
            pickupSpawnPoints: [center], pillboxSpawnPoints: [])
        return try TankArenaSimulation(config: config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, classSelections: [1: .medium], battlefield: map)
    }

    func testBlastAwardsWinningKillUnlessTargetIsShielded() throws {
        for shielded in [false, true] {
            let simulation = try blastMatch()
            var state = simulation.snapshot()
            state.tanks[0].health = 60
            state.tanks[0].kills = 9
            state.tanks[1].health = 1
            state.tanks[1].invulnerabilityTicksRemaining = shielded ? 30 : 0
            simulation.restoreState(from: state)
            simulation.advanceTick()

            let result = simulation.snapshot()
            let collector = result.tanks[0]
            XCTAssertEqual(result.tanks[1].deaths, shielded ? 0 : 1)
            XCTAssertEqual(collector.kills, shielded ? 9 : 10)
            XCTAssertEqual(collector.health, shielded ? 60 : 84)
            XCTAssertEqual(collector.minesRemaining, shielded ? 3 : 4)
            XCTAssertEqual(result.winnerPlayerIndex, shielded ? nil : 1)
            XCTAssertEqual(result.scores[0].kills, collector.kills)
            let local = simulation.playerSnapshot(forPlayerIndex: 1)
            let peer = simulation.dynamicSnapshot(forPlayerIndex: 4)
            XCTAssertEqual(local.scores, result.scores)
            XCTAssertEqual(peer.scores, result.scores)
            XCTAssertEqual(local.winnerPlayerIndex, result.winnerPlayerIndex)
            XCTAssertEqual(peer.winnerPlayerIndex, result.winnerPlayerIndex)
            XCTAssertEqual(local.pickups.first?.collection?.playerIndex, 1)
            XCTAssertNil(try XCTUnwrap(peer.pickups.first).collection)
            simulation.advanceTick()
            XCTAssertEqual(simulation.snapshot().scores, result.scores)
        }
    }

    func testBlastCreditsEachKillAndRespectsRewardCapsAndDisabledRewards() throws {
        for rewards in [true, false] {
            let simulation = try blastMatch(rewards: rewards)
            var state = simulation.snapshot()
            state.tanks[0].health = 90
            state.tanks[0].minesRemaining = 5
            for index in 1...3 { state.tanks[index].health = 1 }
            simulation.restoreState(from: state)
            simulation.advanceTick()

            let result = simulation.snapshot()
            XCTAssertEqual(result.tanks.map(\.deaths), [0, 1, 1, 0])
            XCTAssertEqual(result.tanks[3].health, 1)
            XCTAssertEqual(result.tanks[0].kills, 2)
            XCTAssertEqual(result.tanks[0].health, rewards ? 120 : 90)
            XCTAssertEqual(result.tanks[0].minesRemaining, rewards ? 6 : 5)
        }
    }

    func testCollectionFeedbackIsPrivateToCollectorAndOlderSnapshotsDecode() throws {
        let simulation = try collect(.health)
        var state = simulation.snapshot(); state.tanks[1].position = state.tanks[0].position
        simulation.restoreState(from: state); simulation.advanceTick()
        let other = try XCTUnwrap(simulation.playerSnapshot(forPlayerIndex: 2).pickups.first)
        XCTAssertNil(other.collection)
        let oldJSON = Data(#"{"id":1,"type":"health","position":{"x":2,"y":2},"isActive":true,"respawnTicksRemaining":0}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(TankArenaPickupState.self, from: oldJSON).collection)
    }
}
