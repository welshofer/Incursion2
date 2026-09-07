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
