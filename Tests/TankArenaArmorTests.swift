import XCTest
@testable import Incursion2

final class TankArenaArmorTests: XCTestCase {
    private let origin = TankArenaVector2(x: 32.5, y: 32.5)
    private let headings: [Double] = [-.pi / 2, 0, .pi / 2, .pi]

    private func range(shooter: TankClass = .medium, target: TankClass = .medium, gap: Double = 3,
                       heading: Double = -.pi / 2, aspect: Double, swivel: Double = 0,
                       offset: Double = 0) throws -> TankArenaSimulation {
        let forward = TankArenaVector2(x: -sin(heading), y: cos(heading))
        let map = TankArenaMapGenerator.GeneratedMap(terrain: Array(repeating: .groundA, count: 4096),
            width: 64, height: 64, spawnPoints: [origin, origin + forward * gap, .init(x: 6.5, y: 6.5),
                .init(x: 55.5, y: 55.5)], pickupSpawnPoints: [], pillboxSpawnPoints: [])
        let sim = try TankArenaSimulation(config: TankArenaMapSelection.riverValley.config,
            humanPlayerCount: 4, arenaWidthTiles: 64, arenaHeightTiles: 64,
            classSelections: [1: shooter, 2: target, 3: .light, 4: .heavy], battlefield: map)
        var state = sim.snapshot()
        state.tanks[0].position.y += offset
        state.tanks[0].bodyAngle = heading
        state.tanks[0].turretAngle = heading
        state.tanks[1].bodyAngle = heading + aspect
        state.tanks[1].turretAngle = heading + aspect + swivel
        for i in state.tanks.indices { state.tanks[i].invulnerabilityTicksRemaining = 0 }
        sim.restoreState(from: state)
        return sim
    }

    private func shoot(_ sim: TankArenaSimulation) throws -> TankArenaDamageEvent {
        let before = sim.snapshot().tanks[1].health
        var tap = TankArenaInputState.idle
        tap.firing = true
        sim.setInput(for: 1, input: tap)
        for _ in 0..<90 {
            sim.advanceTick()
            let after = sim.snapshot()
            if let hit = after.damageEvents.first {
                XCTAssertEqual(after.damageEvents.count, 1)
                XCTAssertEqual(hit.targetPlayerIndex, 2)
                XCTAssertEqual(hit.sourcePlayerIndex, 1)
                XCTAssertEqual(hit.damage, before - after.tanks[1].health)
                XCTAssertTrue(sim.playerSnapshot(forPlayerIndex: 1).damageEvents.isEmpty)
                XCTAssertEqual(sim.playerSnapshot(forPlayerIndex: 2).damageEvents.count, 1)
                return hit
            }
        }
        throw RangeFailure.noImpact
    }

    private enum RangeFailure: Error { case noImpact }

    func testCenteredShotsAllClassesRangesHullDirectionsAndTurretOffsets() throws {
        let hp: [TankClass: [[Int]]] = [
            .light: [[17,22,28], [15,20,25], [11,15,19]],
            .medium: [[24,32,40], [22,29,36], [17,22,28]],
            .heavy: [[41,55,69], [38,50,63], [29,38,48]]
        ]
        let aspects: [(Double, TankArenaHitZone, Int)] = [(.pi,.front,0), (.pi/2,.side,1), (-.pi/2,.side,1), (0,.rear,2)]
        var tested = 0
        for kind in TankClass.allCases {
            for target in TankClass.allCases {
                for (band, gap) in [3.0, 8.0, 18.0].enumerated() {
                    for heading in headings {
                        for swivel: Double in [0, .pi / 2] {
                            for (angle, zone, column) in aspects {
                                let sim = try range(shooter: kind, target: target, gap: gap, heading: heading,
                                                    aspect: angle, swivel: swivel)
                                let hit = try shoot(sim)
                                XCTAssertEqual(hit.hitZone, zone)
                                XCTAssertEqual(hit.damage, hp[kind]?[band][column])
                                if gap == 18 {
                                    XCTAssertEqual(sim.playerSnapshot(forPlayerIndex: 1).tanks.count, 1)
                                    XCTAssertEqual(sim.playerSnapshot(forPlayerIndex: 2).tanks.count, 1)
                                }
                                tested += 1
                            }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(tested, 864)
    }

    func testSameBearingAtThreePointsAlongTheHull() throws {
        let hits = try [0.60, 0, -0.60].map { try shoot(range(aspect: .pi / 2, offset: $0)) }
        XCTAssertEqual(hits.map(\.damage), [25, 32, 39])
        XCTAssertEqual(hits.map(\.hitZone), [.front, .side, .rear])
        let mirrored = try [0.60, 0, -0.60].map { try shoot(range(aspect: -.pi / 2, offset: $0)) }
        XCTAssertEqual(mirrored.map(\.damage), [39, 32, 25])
    }

    func testUnassistedVanguardVolleysSaveTwoReloadsAtTheRear() throws {
        for (angle, count) in [(Double.pi,5), (.pi/2,4), (-.pi/2,4), (0,3)] {
            let sim = try range(aspect: angle)
            var held = TankArenaInputState.idle
            held.firing = true
            var ticks = [Int]()
            for _ in 1...1200 {
                sim.setInput(for: 1, input: held)
                sim.advanceTick()
                let state = sim.snapshot()
                if let hit = state.damageEvents.first { ticks.append(hit.tick) }
                if state.tanks[1].deaths == 1 { break }
            }
            XCTAssertEqual(sim.snapshot().tanks[0].kills, 1)
            XCTAssertEqual(ticks.count, count)
            XCTAssertTrue(zip(ticks, ticks.dropFirst()).allSatisfy { $1 - $0 == 225 })
        }
    }

    func testGlancingHitsVaryContinuouslyThroughEveryLabelAndRespectConfiguredArmor() {
        var physics = TankArenaPhysicsConfig.v1
        physics.frontArmorMultiplier = 0.6
        physics.sideArmorMultiplier = 0.9
        physics.rearArmorMultiplier = 1.4
        for angle in stride(from: -Double.pi, to: .pi, by: .pi / 11) {
            let forward = TankArenaVector2(x: -sin(angle), y: cos(angle))
            let across = TankArenaVector2(x: -forward.y, y: forward.x)
            for j in -100...100 {
                let ratio = Double(j) / 100
                let expected = 0.9 + abs(ratio) * (ratio < 0 ? 0.5 : -0.3)
                for sign in [-1.0, 1.0] {
                    let offset = forward * ratio + across * (sign * sqrt(1 - ratio * ratio))
                    let result = TankArenaCombat.armorHit(contact: origin + offset * physics.tankHitRadius,
                        center: origin, bodyAngle: angle, physics: physics)
                    XCTAssertEqual(result.multiplier, expected, accuracy: 0.000001)
                    XCTAssertEqual(cos(result.bearing), ratio, accuracy: 0.000001)
                }
            }
        }
    }

    func testReversingAndRotatingTargetUsesItsHullAtContactAfterBoostAndFalloff() throws {
        let sim = try range(gap: 8, aspect: .pi / 2)
        var state = sim.snapshot()
        state.tanks[0].attackBoostTicksRemaining = 300
        state.tanks[1].currentSpeed = -0.48
        sim.restoreState(from: state)
        var reverse = TankArenaInputState.idle
        reverse.throttle = -1
        reverse.hullTurn = 0.5
        reverse.turretTurn = -1
        sim.setInput(for: 2, input: reverse)
        let event = try shoot(sim)
        let result = sim.snapshot()
        let target = result.tanks[1]
        XCTAssertLessThan(target.currentSpeed, 0)
        XCTAssertNotEqual(target.bodyAngle, state.tanks[1].bodyAngle)
        let contact = try XCTUnwrap(result.impacts.first).position
        let config = TankArenaMapSelection.riverValley.config
        let boosted = Int(round(32 * config.pickupEffects.attackBoostMultiplier))
        let base = TankArenaCombat.damageWithFalloff(baseDamage: boosted, distance: (contact - origin).length,
            maxRange: 22, physics: config.physics)
        let nose = TankArenaVector2(x: -sin(target.bodyAngle), y: cos(target.bodyAngle))
        let ratio = (contact - target.position).dot(nose) / 0.68
        XCTAssertEqual(event.damage, Int(round(Double(base) * (1 - 0.25 * ratio))))
    }

    func testGunProjectilesUseIdenticalContactAndRespectProtection() throws {
        for protected in [false, true] {
            let sim = try range(aspect: .pi / 2)
            var state = sim.snapshot()
            state.tanks[0].position.x -= 5
            state.tanks[1].invulnerabilityTicksRemaining = protected ? 15 : 0
            state.projectiles = [.init(id: 90, ownerPlayerIndex: 0, position: origin + .init(x: 0, y: -0.6),
                velocity: .init(x: 4, y: 0), damage: 32, impactType: .bullet, lifeTicksRemaining: 10,
                bouncesRemaining: 0)]
            sim.restoreState(from: state)
            sim.advanceTick()
            let result = sim.snapshot()
            XCTAssertEqual(result.tanks[1].health, state.tanks[1].health - (protected ? 0 : 39))
            XCTAssertEqual(result.damageEvents.first?.hitZone, protected ? nil : .rear)
        }
    }
}
