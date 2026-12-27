import XCTest
@testable import Incursion2

@MainActor
final class TankArenaAbilityTrainingTests: XCTestCase {
    func testAuthoredLaneTeachesBlockedFrontRearAndBlindFireWithActualShots() throws {
        let selection = TankArenaMapSelection.trainingGround
        let map = try selection.makeMap()
        for kind in TankClass.allCases {
            let sim = try TankArenaSimulation(config: selection.config, humanPlayerCount: 4, arenaWidthTiles: 64,
                arenaHeightTiles: 64, classSelections: [1: kind, 2: .heavy, 3: .medium, 4: .medium],
                battlefield: map, trainingMode: true)
            var lesson = TankArenaTrainingProgress()
            lesson.observe(sim.snapshot(), player: 1)
            var damage = [String: Int]()
            for (key, point) in [("blocked", TankArenaVector2(x: 6.5, y: 32.5)), ("front", map.spawnPoints[3]),
                                 ("rear", map.spawnPoints[2]), ("blind", map.spawnPoints[1])] {
                let aim = (point - map.spawnPoints[0]).normalized()
                for _ in 0..<470 {
                    let tank = sim.snapshot().tanks[0]
                    var input = TankArenaInputState.idle
                    input.aim = aim
                    input.firing = TankArenaVector2(x: -sin(tank.turretAngle), y: cos(tank.turretAngle)).dot(aim) > 0.99999
                    sim.setInput(for: 1, input: input)
                    sim.advanceTick()
                    let frame = sim.snapshot()
                    lesson.observe(frame, player: 1)
                    if lesson.completed.contains(key) {
                        if key == "blind" {
                            XCTAssertTrue(frame.damageEvents.isEmpty)
                            XCTAssertNil(sim.playerSnapshot(forPlayerIndex: 1).combatCues)
                        }
                        damage[key] = frame.damageEvents.first?.damage
                        break
                    }
                }
                XCTAssertTrue(lesson.completed.contains(key), "\(kind) could not complete \(key)")
            }
            XCTAssertGreaterThan(try XCTUnwrap(damage["rear"]), try XCTUnwrap(damage["front"]))
        }
    }

    func testEveryClassRequiresRealEffectThenActualCooldownRecovery() throws {
        for tankClass in TankClass.allCases {
            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
                classSelections: [1: tankClass], humanPlayerIndices: [1], randomSeed: 9, map: .trainingGround)
            defer { driver.stop() }
            driver.ready = true; driver.advance(at: 0); driver.advance(at: 1.0 / 30)
            let key = tankClass == .light ? "smoke" : tankClass == .medium ? "radar" : "artillery"
            XCTAssertFalse(driver.training.completed.contains(key))
            driver.observeTrainingLesson("artilleryConfirm", generation: 0)
            XCTAssertFalse(driver.training.completed.contains("artilleryConfirm"), "Untrusted telemetry cannot confirm a strike")
            if tankClass == .heavy {
                driver.observeTrainingLesson("artilleryCancel", generation: 0)
                XCTAssertFalse(driver.training.completed.contains("artilleryCancel"))
                driver.observeTrainingLesson("artilleryPreview", generation: 0)
                driver.observeTrainingLesson("artilleryCancel", generation: 0)
                XCTAssertTrue(driver.training.completed.contains("artilleryCancel"))
                XCTAssertEqual(driver.latest?.tanks.first(where: { $0.playerIndex == 1 })?.abilityCooldownTicksRemaining, 0)
                driver.observeTrainingLesson("artilleryPreview", generation: 0)
                var invalid = TankArenaInputState.idle; invalid.abilityActivated = true
                invalid.abilityTarget = .init(x: -10, y: -10)
                driver.setInput(invalid, at: 2.0 / 30); driver.advance(at: 2.0 / 30)
                XCTAssertFalse(driver.training.completed.contains("artilleryConfirm"))
                XCTAssertFalse(driver.training.completed.contains("artillery"))
            }
            let position = try XCTUnwrap(driver.latest?.tanks.first(where: { $0.playerIndex == 1 })?.position)
            var command = TankArenaInputState.idle; command.abilityActivated = true
            command.abilityTarget = .init(x: position.x + 6, y: position.y)
            driver.setInput(command, at: 3.0 / 30); driver.advance(at: 3.0 / 30)
            XCTAssertTrue(driver.training.completed.contains(key), "No real \(key) effect observed")
            if tankClass == .heavy { XCTAssertTrue(driver.training.completed.contains("artilleryConfirm")) }
            XCTAssertFalse(driver.training.completed.contains("abilityCooldown"))
            let cooldown = try XCTUnwrap(driver.latest?.tanks.first(where: { $0.playerIndex == 1 })?.abilityCooldownTicksRemaining)
            XCTAssertGreaterThan(cooldown, 0)
            for tick in 4...(cooldown + 4) { driver.advance(at: Double(tick) / 30) }
            XCTAssertTrue(driver.training.completed.contains("abilityCooldown"))
            let encoded = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(driver.training)) as? [String: Any])
            XCTAssertEqual(Set(encoded.keys), ["completed"], "Training must not serialize hidden targets or internal observation state")
        }
    }

    func testNormalMatchesAndStaleOrPausedTelemetryDoNotProgress() throws {
        for map in [TankArenaMapSelection.riverValley, .trainingGround] {
            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
                classSelections: [1: .heavy], humanPlayerIndices: [1], randomSeed: 9, map: map)
            defer { driver.stop() }
            driver.ready = true; driver.advance(at: 0)
            driver.observeTrainingLesson("artilleryPreview", generation: -1)
            driver.paused = true; driver.observeTrainingLesson("artilleryPreview", generation: 0)
            XCTAssertFalse(driver.training.completed.contains("artilleryPreview"))
            driver.paused = false
            if !map.isTraining {
                driver.observeTrainingLesson("artilleryPreview", generation: 0)
                var input = TankArenaInputState.idle; input.abilityActivated = true
                driver.setInput(input, at: 1.0 / 30); driver.advance(at: 1.0 / 30)
                XCTAssertTrue(driver.training.completed.isEmpty)
            }
        }
    }
}
