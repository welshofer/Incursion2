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
        XCTAssertEqual(hits.map(\.damage), [32, 32, 32])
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
}
