import GameKit
import XCTest
@testable import Incursion2

final class TankArenaTerminalDeliveryTests: XCTestCase {
    @MainActor
    func testClientDeliversAnEarlyResultOnceWhenTheEndObserverBinds() throws {
        let source = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 2,
            classSelections: nil, humanPlayerIndices: [1, 2], randomSeed: 9)
        let session = TankArenaNetworkSession(match: GKMatch())
        for winner in [0, 1] {
            let client = try TankArenaMatchDriver(mode: .client(session), localPlayerIndex: 2,
                classSelections: nil, humanPlayerIndices: [1, 2], randomSeed: UInt64(10 + winner))
            defer { client.stop() }
            var end = try XCTUnwrap(source.latest)
            end.tick = 900
            end.winnerPlayerIndex = winner
            end.scores[0].kills = winner == 0 ? 0 : 10
            let deliver = try XCTUnwrap(session.onFullSnapshotReceived)
            deliver(end)
            XCTAssertEqual(client.latest, end)
            var results: [TankArenaSnapshot] = []
            client.onMatchEnded = { results.append($0) }
            XCTAssertEqual(results, [end])
            client.onMatchEnded = { _ in XCTFail("Replacing an observer replayed a delivered result") }
            deliver(end)
            client.onClientInputSent = { _ in XCTFail("Finished client sent input") }
            client.ready = true
            client.advance(at: 0); client.advance(at: 1)
            XCTAssertEqual(results, [end])
        }
    }

    @MainActor
    func testClientEndingBeforeBattlefieldStartSkipsLaunchAndAllowsRematch() throws {
        let session = TankArenaNetworkSession(match: GKMatch())
        let source = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 2,
            classSelections: nil, humanPlayerIndices: [1, 2], randomSeed: 9)
        let live = try XCTUnwrap(source.latest)
        var end = live
        end.tick = 60; end.winnerPlayerIndex = 1
        var results: [TankArenaSnapshot] = []
        let bridge = try GodotMatchBridge(mode: .client(session), localPlayerIndex: 2,
            classSelections: nil, humanPlayerIndices: [1, 2], randomSeed: 9,
            onMatchEnded: { results.append($0) })
        defer { bridge.stop() }
        session.onFullSnapshotReceived?(end)
        XCTAssertFalse(try bridge.start(headless: true))
        XCTAssertEqual(results, [end])
        XCTAssertNil(session.onFullSnapshotReceived, "An already-ended session must tear down instead of starting the helper")

        let rematch = try TankArenaMatchDriver(mode: .client(session), localPlayerIndex: 2,
            classSelections: nil, humanPlayerIndices: [1, 2], randomSeed: 10)
        defer { rematch.stop() }
        session.onFullSnapshotReceived?(live)
        rematch.onMatchEnded = { results.append($0) }
        var inputs = 0
        rematch.onClientInputSent = { _ in inputs += 1 }
        rematch.ready = true
        rematch.advance(at: 0); rematch.advance(at: 1.0 / 30)
        XCTAssertEqual(inputs, 1)
        XCTAssertEqual(results, [end])
        session.onFullSnapshotReceived?(end)
        XCTAssertEqual(results, [end, end])
    }

    @MainActor
    func testOddAndEvenWinningTicksWaitForTerminalDeliveryBeforeTeardown() throws {
        for tick in [61, 62] {
            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
                classSelections: nil, humanPlayerIndices: [1, 2], randomSeed: 9)
            var snapshot = try XCTUnwrap(driver.latest)
            snapshot.tick = tick; snapshot.winnerPlayerIndex = 1
            var terminalCount = 0, liveCount = 0, endedCount = 0
            var delivered: (() -> Void)?
            driver.onMatchEnded = { _ in endedCount += 1; driver.stop() }
            driver.handleAuthoritativeSnapshot(snapshot, sendTerminal: {
                terminalCount += 1; delivered = $0
            }, sendLive: { liveCount += 1 })
            XCTAssertEqual(terminalCount, 1); XCTAssertEqual(liveCount, 0)
            XCTAssertEqual(endedCount, 0)
            driver.ready = true; driver.advance(at: 0); driver.advance(at: 1)
            XCTAssertEqual(driver.latest?.tick, tick, "Simulation must freeze while awaiting the final delivery.")
            delivered?(); delivered?()
            XCTAssertEqual(endedCount, 1)
        }
    }

    @MainActor
    func testInitialSendErrorRetriesAndWaitsForEveryPeer() async throws {
        let delivery = TankArenaTerminalDelivery(retryDelay: .milliseconds(1), acknowledgmentDelay: .seconds(2))
        let retried = expectation(description: "Initial send error was retried")
        var sends: [String: Int] = [:]
        var result: Set<String>?
        delivery.begin(tick: 61, peers: ["a", "b"], send: { peer in
            sends[peer, default: 0] += 1
            if peer == "a", sends[peer] == 1 { throw CocoaError(.fileWriteUnknown) }
            if peer == "a", sends[peer] == 2 { retried.fulfill() }
        }, completion: { result = $0 })
        await fulfillment(of: [retried], timeout: 1)
        XCTAssertEqual(sends["a"], 2)
        delivery.acknowledge(tick: 60, peer: "a")
        delivery.acknowledge(tick: 61, peer: "unknown")
        XCTAssertNil(result)
        delivery.acknowledge(tick: 61, peer: "a")
        delivery.acknowledge(tick: 61, peer: "a")
        XCTAssertNil(result)
        delivery.acknowledge(tick: 61, peer: "b")
        XCTAssertEqual(result, [])
        let counts = sends
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(sends, counts)
    }

    @MainActor
    func testLostAcknowledgmentResendsDuplicateWithoutApplyingTwice() async throws {
        let host = TankArenaTerminalDelivery(retryDelay: .milliseconds(1), acknowledgmentDelay: .milliseconds(10))
        let client = TankArenaTerminalDelivery()
        var sends = 0, applies = 0, acknowledgments = 0, completions = 0
        host.begin(tick: 62, peers: ["guest"], send: { _ in
            sends += 1
            client.receive(tick: 62, acknowledge: {
                acknowledgments += 1
                if acknowledgments > 1 { host.acknowledge(tick: 62, peer: "guest") }
            }, apply: { applies += 1 })
        }, completion: { missing in XCTAssertTrue(missing.isEmpty); completions += 1 })
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(sends, 2); XCTAssertEqual(acknowledgments, 2)
        XCTAssertEqual(applies, 1); XCTAssertEqual(completions, 1)
    }

    @MainActor
    func testPeerNeverAcknowledgingHasBoundedDeadlineAndReportsMissingPeer() async throws {
        let delivery = TankArenaTerminalDelivery(retryDelay: .milliseconds(1), acknowledgmentDelay: .milliseconds(10))
        var sends = 0, completions = 0
        var missing: Set<String>?
        delivery.begin(tick: 61, peers: ["silent"], send: { _ in sends += 1 }, completion: {
            missing = $0; completions += 1
        })
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(sends, 3); XCTAssertEqual(missing, ["silent"]); XCTAssertEqual(completions, 1)
        delivery.acknowledge(tick: 61, peer: "silent")
        XCTAssertEqual(completions, 1)
    }

    @MainActor
    func testPersistentSendErrorsAreBoundedAndResetAllowsNewResult() async throws {
        let delivery = TankArenaTerminalDelivery(retryDelay: .milliseconds(1), acknowledgmentDelay: .milliseconds(15))
        var sends = 0
        var missing: Set<String>?
        delivery.begin(tick: 61, peers: ["offline"], send: { _ in
            sends += 1; throw CocoaError(.fileWriteUnknown)
        }, completion: { missing = $0 })
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(sends, 9); XCTAssertEqual(missing, ["offline"])
        var applies = 0
        delivery.receive(tick: 61, acknowledge: {}, apply: { applies += 1 })
        delivery.reset()
        delivery.receive(tick: 12, acknowledge: {}, apply: { applies += 1 })
        XCTAssertEqual(applies, 2)
    }

    func testTerminalWireTypesRoundTripWithMatchIdentity() throws {
        let data = try XCTUnwrap(TankArenaMessageSerializer.encode(
            TankArenaTerminalAcknowledgment(tick: 61), type: .terminalAcknowledgment, matchID: 99))
        let decoded = try XCTUnwrap(TankArenaMessageSerializer.decode(data: data))
        XCTAssertEqual(decoded.type, .terminalAcknowledgment); XCTAssertEqual(decoded.matchID, 99)
        XCTAssertEqual(TankArenaMessageSerializer.decodePayload(
            TankArenaTerminalAcknowledgment.self, from: decoded.payload)?.tick, 61)
    }
}
