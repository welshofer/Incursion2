import XCTest
@testable import Incursion2

@MainActor
final class TankArenaAbilityTrainingTests: XCTestCase {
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
