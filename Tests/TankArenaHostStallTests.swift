import XCTest
import GameKit
@testable import Incursion2

final class TankArenaHostStallTests: XCTestCase {
    @MainActor
    func testLongSoloPauseKeepsTheFirstFreshTapAndNeverAdvancesPausedTime() throws {
        for loseFocus in [false, true] {
            var now = 0.0
            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
                classSelections: nil, humanPlayerIndices: [1], randomSeed: 206, clock: { now })
            defer { driver.stop() }
            driver.ready = true
            driver.advance(at: now)
            driver.setRendererActivity(focused: !loseFocus, paused: !loseFocus)
            // Inactive timer callbacks may be many seconds apart.
            now = 5
            driver.advance(at: now)
            XCTAssertEqual(driver.latest?.tick, 0)
            now = 40
            driver.setRendererActivity(focused: true, paused: false)
            driver.setRendererInput(.idle, generation: 0,
                tap: .init(id: 1, kind: .fire, observedTick: 0, life: 0))
            now += 1.0 / 30
            driver.advance(at: now)
            XCTAssertEqual(driver.latest?.tick, 1)
            XCTAssertEqual(driver.latest?.actionReceipts?.first?.result, .accepted)
        }
    }

    @MainActor
    func testDuplicateWindowActivationPreservesTapButFocusLossAndPauseCancelIt() throws {
        var time = 0.0
        let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
            classSelections: nil, humanPlayerIndices: [1], randomSeed: 205, clock: { time })
        defer { driver.stop() }
        driver.ready = true
        driver.advance(at: time)
        driver.setRendererInput(.idle, generation: 0,
            tap: .init(id: 1, kind: .fire, observedTick: 0, life: 0))
        XCTAssertFalse(driver.setRendererActivity(focused: true, paused: false))
        time += 1.0 / 30
        driver.advance(at: time)
        XCTAssertEqual(driver.latest?.actionReceipts?.first?.result, .accepted)
        for id in [2, 3] {
            driver.setRendererInput(.idle, generation: 0,
                tap: .init(id: id, kind: .mine, observedTick: try XCTUnwrap(driver.latest?.tick), life: 0))
            XCTAssertTrue(driver.setRendererActivity(focused: id == 3, paused: id == 3))
            XCTAssertTrue(driver.setRendererActivity(focused: true, paused: false))
            time += 1.0 / 30
            driver.advance(at: time)
            XCTAssertTrue(try XCTUnwrap(driver.latest?.mines).isEmpty)
            XCTAssertEqual(driver.latest?.actionReceipts?.map(\.id), [1])
        }
    }

    @MainActor
    func testNativeClockActivityTracksPlayAndNeverOutlivesTheMatch() throws {
        for solo in [true, false] {
            let mode = solo ? TankArenaSceneMode.solo : .host(TankArenaNetworkSession(match: GKMatch()))
            let driver = try TankArenaMatchDriver(mode: mode, localPlayerIndex: 1,
                classSelections: nil, humanPlayerIndices: [1, 2], randomSeed: 1)
            driver.start()
            driver.advance(at: 0)
            XCTAssertFalse(driver.hasMatchActivity)
            driver.ready = true
            driver.advance(at: 0.05)
            XCTAssertTrue(driver.hasMatchActivity)
            driver.focused = false
            driver.advance(at: 0.10)
            XCTAssertEqual(driver.hasMatchActivity, !solo)
            driver.focused = true
            driver.paused = true
            driver.advance(at: 0.15)
            XCTAssertEqual(driver.hasMatchActivity, !solo)
            driver.paused = false
            driver.advance(at: 0.20)
            XCTAssertTrue(driver.hasMatchActivity)
            driver.stop()
            XCTAssertFalse(driver.hasMatchActivity)
        }
    }

    @MainActor
    func testSnapshotBlackholeDiscardsInputAndRecoversOnlyOnProgress() throws {
        var now = 0.0
        let session = TankArenaNetworkSession(match: GKMatch())
        let driver = try TankArenaMatchDriver(mode: .client(session), localPlayerIndex: 1,
            classSelections: nil, humanPlayerIndices: nil, randomSeed: 1, clock: { now })
        defer { driver.stop() }
        let source = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
            classSelections: nil, humanPlayerIndices: nil, randomSeed: 1)
        var snapshot = try XCTUnwrap(source.latest)
        var states: [Bool] = []
        var commands: [TankArenaInputMessage] = []
        driver.onRemoteHostStalled = { states.append($0) }
        driver.onClientInputSent = { commands.append($0) }
        driver.ready = true; driver.advance(at: now)
        session.onFullSnapshotReceived?(snapshot)
        var fire = TankArenaInputState.idle
        fire.firing = true; fire.dropMine = true; fire.abilityActivated = true; fire.throttle = 1
        now = 2.99; driver.setInput(fire, at: now)
        XCTAssertFalse(driver.remoteHostStalled)
        now = 3; driver.advance(at: now)
        XCTAssertTrue(driver.remoteHostStalled)
        XCTAssertTrue(commands.isEmpty)
        // Repeated renderer input is healthy local traffic, never host progress.
        for second in 4...10 {
            now = Double(second); driver.setInput(fire, at: now)
            session.onFullSnapshotReceived?(snapshot) // Duplicate snapshots must not refresh age.
            driver.advance(at: now)
        }
        XCTAssertEqual(states, [true]); XCTAssertTrue(commands.isEmpty)
        snapshot.tick = 60
        session.onFullSnapshotReceived?(snapshot)
        XCTAssertFalse(driver.remoteHostStalled)
        // A renderer command queued before the stall cannot cross recovery.
        driver.setRendererInput(fire, generation: 0)
        driver.setRendererInput(fire, generation: 1)
        now += 1.0 / 30; driver.advance(at: now)
        XCTAssertEqual(states, [true, false])
        let recovered = try XCTUnwrap(commands.last)
        XCTAssertFalse(recovered.input.firing)
        XCTAssertFalse(recovered.input.abilityActivated)
        XCTAssertFalse(recovered.input.dropMine)
        XCTAssertEqual(recovered.input.throttle, 0)
        XCTAssertLessThanOrEqual(recovered.tick, snapshot.tick + 3)
        driver.setRendererInput(fire, generation: driver.inputGeneration)
        now += 1.0 / 30; driver.advance(at: now)
        XCTAssertTrue(try XCTUnwrap(commands.last).input.firing)
        now += 3; driver.advance(at: now)
        XCTAssertTrue(driver.remoteHostStalled)
    }

    @MainActor
    func testInitialSnapshotTimeoutAndSoloTrainingExemption() throws {
        let session = TankArenaNetworkSession(match: GKMatch())
        let client = try TankArenaMatchDriver(mode: .client(session), localPlayerIndex: 1,
            classSelections: nil, humanPlayerIndices: nil, randomSeed: 1)
        client.ready = true; client.advance(at: 0); client.advance(at: 3)
        XCTAssertTrue(client.remoteHostStalled); client.stop()
        for map in [TankArenaMapSelection.riverValley, .trainingGround] {
            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
                classSelections: nil, humanPlayerIndices: nil, randomSeed: 1, map: map)
            driver.ready = true; driver.advance(at: 0); driver.advance(at: 100)
            XCTAssertFalse(driver.remoteHostStalled); driver.stop()
        }
    }
}
