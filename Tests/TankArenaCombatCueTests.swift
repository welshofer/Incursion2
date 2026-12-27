import XCTest
import GameKit
@testable import Incursion2

final class TankArenaCombatCueTests: XCTestCase {
    private func arena(cover: TankArenaTileType? = nil, obscured: Bool = false,
                       shield: Bool = false, shells: Int = 1, fatal: Bool = false) throws -> TankArenaSimulation {
        var terrain = Array(repeating: TankArenaTileType.groundA, count: 4096)
        if let cover { terrain[10 * 64 + 13] = cover }
        let map = TankArenaMapGenerator.GeneratedMap(terrain: terrain, width: 64, height: 64,
            spawnPoints: [.init(x: 10.5, y: 10.5), .init(x: 16.5, y: 10.5),
                .init(x: 48.5, y: 48.5), .init(x: 48.5, y: 12.5)],
            pickupSpawnPoints: [], pillboxSpawnPoints: [])
        var config = TankArenaMapSelection.riverValley.config
        config.rules.respawnDelaySeconds = 0.4
        let sim = try TankArenaSimulation(config: config, humanPlayerCount: 4, arenaWidthTiles: 64,
            arenaHeightTiles: 64, classSelections: [1: .medium, 2: .medium], battlefield: map)
        var state = sim.snapshot()
        for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
        state.tanks[0].turretAngle = -.pi / 2
        state.tanks[1].bodyAngle = 0
        if shield { state.tanks[1].invulnerabilityTicksRemaining = 60 }
        if fatal { state.tanks[1].health = 1 }
        if obscured {
            state.smokeClouds = [.init(id: 100, ownerPlayerIndex: 2, position: .init(x: 13.5, y: 10.5),
                                       radiusTiles: 1.5, lifeTicksRemaining: 3)]
        }
        state.projectiles = (0..<shells).map { i in
            TankArenaProjectileState(id: 100 + i, ownerPlayerIndex: 1,
                position: .init(x: 10.5, y: cover == nil ? (i == 0 ? 9.9 : 11.1) : 10.5), velocity: .init(x: 7, y: 0),
                damage: 32, impactType: .bullet, lifeTicksRemaining: 5, bouncesRemaining: 0)
        }
        sim.restoreState(from: state)
        return sim
    }

    private func packet<T: Codable>(_ value: T, _ type: TankArenaMessageType) throws -> T {
        let data = try XCTUnwrap(TankArenaMessageSerializer.encode(value, type: type, matchID: 8))
        let decoded = try XCTUnwrap(TankArenaMessageSerializer.decode(data: data))
        XCTAssertEqual(decoded.matchID, 8)
        return try XCTUnwrap(TankArenaMessageSerializer.decodePayload(T.self, from: decoded.payload))
    }

    @MainActor
    func testTwoHitsSurviveLostSnapshotsAndOutOfOrderRealClientDelivery() throws {
        let sim = try arena(shells: 2)
        let link = TankArenaNetworkSession(match: GKMatch())
        let guest = try TankArenaMatchDriver(mode: .client(link), localPlayerIndex: 2, classSelections: [:],
            humanPlayerIndices: [1, 2, 3, 4], randomSeed: 12)
        defer { guest.stop() }
        link.onFullSnapshotReceived?(try packet(sim.playerSnapshot(forPlayerIndex: 2), .fullSnapshot))
        sim.advanceTick()
        let first = sim.dynamicSnapshot(forPlayerIndex: 2)
        let shots = try XCTUnwrap(sim.playerSnapshot(forPlayerIndex: 1).combatCues)
        XCTAssertEqual(shots.map(\.kind), [.strike, .strike])
        XCTAssertEqual(shots.map(\.zone), [.rear, .front])
        XCTAssertTrue(shots.allSatisfy { $0.bearing == nil })
        let hits = try XCTUnwrap(first.combatCues)
        XCTAssertEqual(hits.map(\.id), [1, 2])
        XCTAssertEqual(hits.map(\.zone), shots.map(\.zone))
        XCTAssertTrue(hits.allSatisfy { $0.kind == .hit && $0.bearing != nil })
        for _ in 0..<8 { sim.advanceTick() }
        let late = try packet(sim.dynamicSnapshot(forPlayerIndex: 2), .dynamicState)
        XCTAssertTrue(late.damageEvents.isEmpty)
        link.onDynamicSnapshotReceived?(late)
        link.onDynamicSnapshotReceived?(late)
        link.onDynamicSnapshotReceived?(try packet(first, .dynamicState))
        XCTAssertEqual(guest.latest?.tick, 9)
        XCTAssertEqual(guest.latest?.combatCues, hits)
        XCTAssertEqual(guest.latest?.tanks, sim.playerSnapshot(forPlayerIndex: 2).tanks)
        XCTAssertEqual(guest.latest?.tanks.first { $0.playerIndex == 2 }?.health, sim.snapshot().tanks[1].health)
        for _ in 0..<16 { sim.advanceTick() }
        link.onDynamicSnapshotReceived?(try packet(sim.dynamicSnapshot(forPlayerIndex: 2), .dynamicState))
        XCTAssertNil(guest.latest?.combatCues)
        link.onDynamicSnapshotReceived?(first)
        XCTAssertNil(guest.latest?.combatCues)
    }

    func testOccludedTargetNeverReplaysEvenWhenSmokeClearsBeforeExpiry() throws {
        let sim = try arena(obscured: true)
        for tick in 1...10 {
            sim.advanceTick()
            let shooter = sim.playerSnapshot(forPlayerIndex: 1)
            XCTAssertNil(shooter.combatCues)
            XCTAssertTrue(shooter.impacts.isEmpty)
            XCTAssertNil(sim.dynamicSnapshot(forPlayerIndex: 3).combatCues)
            if tick == 1 {
                let victim = sim.playerSnapshot(forPlayerIndex: 2)
                XCTAssertEqual(victim.combatCues?.first?.kind, .hit)
                XCTAssertEqual(victim.damageEvents.first?.sourcePlayerIndex, 0)
                XCTAssertEqual(victim.damageEvents.first?.sourcePosition, victim.tanks.first?.position)
                XCTAssertFalse(shooter.tanks.contains { $0.playerIndex == 2 })
            }
            if tick > 3 { XCTAssertTrue(shooter.tanks.contains { $0.playerIndex == 2 }) }
        }
    }

    func testShieldCoverAndFatalHitNeverCrossIntoANewLife() throws {
        let shield = try arena(shield: true)
        shield.advanceTick()
        XCTAssertEqual(shield.playerSnapshot(forPlayerIndex: 1).combatCues?.first?.kind, .protected)
        XCTAssertEqual(shield.playerSnapshot(forPlayerIndex: 2).combatCues?.first?.kind, .shield)
        XCTAssertEqual(shield.snapshot().impacts.first?.material, .shield)
        XCTAssertTrue(shield.snapshot().damageEvents.isEmpty)
        let cover = try arena(cover: .rock)
        cover.advanceTick()
        XCTAssertEqual(cover.playerSnapshot(forPlayerIndex: 1).combatCues?.first?.kind, .blocked)
        XCTAssertNil(cover.playerSnapshot(forPlayerIndex: 2).combatCues)
        let fatal = try arena(fatal: true)
        fatal.advanceTick()
        XCTAssertEqual(fatal.playerSnapshot(forPlayerIndex: 2).combatCues?.first?.kind, .hit)
        for _ in 0..<14 { fatal.advanceTick() }
        XCTAssertTrue(fatal.snapshot().tanks[1].isAlive)
        XCTAssertNil(fatal.dynamicSnapshot(forPlayerIndex: 2).combatCues)
    }

    func testMineBlastHasNoDirectionalLabelOwnerOrPlacementAndNoRemoteConfirmation() throws {
        let sim = try arena(shells: 0)
        var state = sim.snapshot()
        let position = state.tanks[1].position + TankArenaVector2(x: 0.37, y: 0.12)
        state.mines = [.init(id: 33, ownerPlayerIndex: 3, position: position, armTicksRemaining: 0, lifeTicksRemaining: 22)]
        sim.restoreState(from: state)
        sim.advanceTick()
        let victim = sim.playerSnapshot(forPlayerIndex: 2)
        let cue = try XCTUnwrap(victim.combatCues?.first)
        XCTAssertEqual(cue.kind, .blast)
        XCTAssertNil(cue.zone)
        XCTAssertNil(cue.bearing)
        XCTAssertEqual(victim.damageEvents.first?.sourcePlayerIndex, 0)
        XCTAssertEqual(victim.damageEvents.first?.sourcePosition, state.tanks[1].position)
        XCTAssertEqual(victim.impacts.first?.position, state.tanks[1].position)
        XCTAssertNil(sim.playerSnapshot(forPlayerIndex: 3).combatCues)
        XCTAssertTrue(sim.playerSnapshot(forPlayerIndex: 3).impacts.isEmpty)
    }

    func testHiddenBarricadeBreachAndVisibleSightUseOnlyKnownCover() throws {
        // Three 32 HP shells deal 8 each after wall splash falloff.
        let sim = try arena(cover: .barricade, shells: 3)
        let before = sim.snapshot()
        let tile = 10 * 64 + 13
        let local = before.tanks[0]
        var terrain = before.terrain
        terrain[10 * 64 + 19] = .rock
        func mark(_ seen: Set<Int>) -> TankArenaVector2? {
            GodotFrame.firstVisibleCover(tank: local, terrain: terrain, arena: before.arenaSize, visible: seen)
        }
        XCTAssertNil(mark([]))
        XCTAssertEqual(try XCTUnwrap(mark([tile, tile + 6])).x, 13, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(mark([tile + 6])).x, 19, accuracy: 0.0001)
        sim.advanceTick()
        XCTAssertFalse(sim.snapshot().terrain[tile].stopsShells)
        XCTAssertFalse(sim.playerSnapshot(forPlayerIndex: 1).terrain[tile].stopsShells)
        XCTAssertEqual(sim.playerSnapshot(forPlayerIndex: 3).terrain[tile], .barricade)
        XCTAssertTrue(sim.dynamicSnapshot(forPlayerIndex: 3).terrainChanges.isEmpty)
        XCTAssertEqual(TankArenaPublication(for: 1, in: sim), .full)
        XCTAssertNil(TankArenaPublication(for: 3, in: sim))
        sim.advanceTick()
        // A newer unreliable snapshot can arrive before the reliable reveal.
        XCTAssertEqual(TankArenaPublication(for: 1, in: sim), .dynamic)
        XCTAssertEqual(TankArenaPublication(for: 3, in: sim), .dynamic)
        XCTAssertEqual(sim.dynamicSnapshot(forPlayerIndex: 1).terrainChanges.map(\.tileIndex), [tile])
        XCTAssertTrue(sim.dynamicSnapshot(forPlayerIndex: 3).terrainChanges.isEmpty)
        for _ in 0..<28 { sim.advanceTick() }
        XCTAssertEqual(TankArenaPublication(for: 1, in: sim), .full)
        XCTAssertEqual(TankArenaPublication(for: 3, in: sim), .full)
        sim.advanceTick()
        XCTAssertTrue(sim.dynamicSnapshot(forPlayerIndex: 1).terrainChanges.isEmpty)
        XCTAssertNil(TankArenaPublication(for: 1, in: sim))
    }

    func testOnlyTheActorGetsAnExtraPacketForAPrivatePress() throws {
        let sim = try arena(shells: 0)
        sim.submit(.init(id: 1, kind: .mine, observedTick: 0, life: 0), for: 3)
        sim.advanceTick()
        XCTAssertEqual(sim.playerSnapshot(forPlayerIndex: 3).actionReceipts?.first?.result, .accepted)
        XCTAssertEqual(TankArenaPublication(for: 3, in: sim), .dynamic)
        for observer in [1, 2, 4] {
            XCTAssertNil(TankArenaPublication(for: observer, in: sim))
            XCTAssertTrue(sim.playerSnapshot(forPlayerIndex: observer).mines.isEmpty)
        }
    }

    func testPeerIDsDoNotCountTheHostsUnseenActionsAndSurviveBriefOcclusion() throws {
        let sim = try arena(shells: 0)
        var first = sim.playerSnapshot(forPlayerIndex: 1)
        let pos = first.tanks[0].position
        first.mines = [.init(id: 58, ownerPlayerIndex: 1, position: pos, armTicksRemaining: 0,
                             lifeTicksRemaining: 15)]
        first.impacts = [.init(id: 58, type: .cannon, position: pos, lifeTicksRemaining: 6)]
        var peer = TankArenaPeerIDs()
        peer.assign(to: &first)
        XCTAssertEqual(first.impacts.map(\.id), [1])
        XCTAssertEqual(first.mines.map(\.id), [2])
        var missing = sim.dynamicSnapshot(forPlayerIndex: 1)
        missing.tick = 2
        peer.assign(to: &missing)
        XCTAssertEqual(peer.count, 2)
        var again = sim.dynamicSnapshot(forPlayerIndex: 1)
        again.tick = 4
        again.impacts = [58, 87].map { .init(id: $0, type: .cannon, position: pos, lifeTicksRemaining: 2) }
        peer.assign(to: &again)
        XCTAssertEqual(again.impacts.map(\.id), [1, 3])
        missing.tick = 16
        peer.assign(to: &missing)
        XCTAssertEqual(peer.count, 0)
    }

    func testValidationDropsMalformedDuplicateFutureAndStaleMetadata() throws {
        let tank = try arena().snapshot().tanks[0]
        let valid = TankArenaCombatCue(id: 1, tick: 42, life: 0, kind: .strike, zone: .rear, bearing: nil)
        let values: [TankArenaCombatCue] = [valid, valid,
            .init(id: 0, tick: 42, life: 0, kind: .strike, zone: .front, bearing: nil),
            .init(id: 2, tick: 0, life: 0, kind: .hit, zone: .side, bearing: 1),
            .init(id: 3, tick: 45, life: 0, kind: .hit, zone: .side, bearing: 1),
            .init(id: 4, tick: 42, life: 1, kind: .hit, zone: .side, bearing: 1),
            .init(id: 5, tick: 42, life: 0, kind: .blast, zone: .side, bearing: nil),
            .init(id: 6, tick: 42, life: 0, kind: .hit, zone: .side, bearing: .nan)]
        XCTAssertEqual(TankArenaCombatCue.validated(values, through: 42, for: tank), [valid])
        XCTAssertNil(TankArenaCombatCue.validated(Array(repeating: valid, count: 17), through: 42, for: tank))
    }
}
