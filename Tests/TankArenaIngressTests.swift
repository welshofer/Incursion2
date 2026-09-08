import XCTest
import Synchronization
@testable import Incursion2

final class TankArenaIngressTests: XCTestCase {
    func testInvalidBurstDoesNotScheduleOrDecodeAndLobbyStillRoundTrips() throws {
        let gate = TankArenaIngress()
        gate.update(.init(peers: ["host"], hostID: "host", isHost: false, matchID: 42))
        let stale = try XCTUnwrap(TankArenaMessageSerializer.encode([1], type: .fullSnapshot, matchID: 41))
        let wrongRole = try XCTUnwrap(TankArenaMessageSerializer.encode([1], type: .input, matchID: 42))
        let oversized = Data(repeating: 0, count: 300_001)
        var scheduled = 0, decoded = 0
        for _ in 0..<10_000 {
            for frame in [Data([4, 255]), stale, wrongRole, oversized] {
                gate.enqueue(data: frame, from: "host", now: 0) { ticket in
                    scheduled += 1
                    if TankArenaMessageSerializer.decode(data: frame) != nil { decoded += 1 }
                    gate.finish(ticket)
                }
            }
        }
        XCTAssertEqual(scheduled, 0); XCTAssertEqual(decoded, 0)
        let message = TankArenaLobbyUpdateMessage(players: [], hostGamePlayerID: "host")
        let valid = try XCTUnwrap(TankArenaMessageSerializer.encode(message, type: .lobbyUpdate))
        gate.enqueue(data: valid, from: "host", now: 0) { ticket in
            scheduled += 1
            let packet = TankArenaMessageSerializer.decode(data: valid)
            XCTAssertEqual(packet.flatMap { TankArenaMessageSerializer.decodePayload(
                TankArenaLobbyUpdateMessage.self, from: $0.payload)?.hostGamePlayerID }, "host")
            decoded += 1; gate.finish(ticket)
        }
        XCTAssertEqual(scheduled, 1); XCTAssertEqual(decoded, 1)
    }

    func testConcurrentFloodBoundsActorReservationsAndProtectsControlLane() throws {
        let gate = TankArenaIngress()
        gate.update(.init(peers: ["guest"], hostID: "local", isHost: true, matchID: 42))
        let frame = try XCTUnwrap(TankArenaMessageSerializer.encode([1], type: .input, matchID: 42))
        let tickets = Mutex<[TankArenaIngress.Ticket]>([])
        DispatchQueue.concurrentPerform(iterations: 10_000) { _ in
            gate.enqueue(data: frame, from: "guest", now: 0) { ticket in tickets.withLock { $0.append(ticket) } }
        }
        XCTAssertEqual(tickets.withLock { $0.count }, 8)
        let ack = try XCTUnwrap(TankArenaMessageSerializer.encode(
            TankArenaTerminalAcknowledgment(tick: 61), type: .terminalAcknowledgment, matchID: 42))
        var receivedTick: Int?
        gate.enqueue(data: ack, from: "guest", now: 0) { ticket in
            receivedTick = TankArenaMessageSerializer.decode(data: ack).flatMap {
                TankArenaMessageSerializer.decodePayload(TankArenaTerminalAcknowledgment.self, from: $0.payload)?.tick
            }
            gate.finish(ticket)
        }
        XCTAssertEqual(receivedTick, 61, "Final ACK remains admitted after gameplay/renderer ends.")
        let pending = tickets.withLock { $0 }
        gate.update(.init(peers: ["guest"], hostID: "local", isHost: true, matchID: 43))
        for ticket in pending { XCTAssertFalse(gate.isCurrent(ticket)); gate.finish(ticket) }
    }

    func testPacketAndByteWindowsBoundDecodeAttemptsAndRecover() throws {
        let gate = TankArenaIngress()
        gate.update(.init(peers: ["host"], hostID: "host", isHost: false, matchID: 42))
        // Valid envelope with deliberately corrupt compressed payload. Count actual
        // decode attempts, even failures, and release each completed actor reservation.
        var frame = Data([4, TankArenaMessageType.fullSnapshot.rawValue, 42, 0, 0, 0, 0, 0, 0, 0])
        frame.append(Data(repeating: 255, count: 279_000))
        var attempts = 0
        for _ in 0..<10_000 {
            gate.enqueue(data: frame, from: "host", now: 0) { ticket in
                attempts += 1; XCTAssertNil(TankArenaMessageSerializer.decode(data: frame)); gate.finish(ticket)
            }
        }
        XCTAssertEqual(attempts, 4, "Byte budget binds before the 12 packet limit.")
        let small = try XCTUnwrap(TankArenaMessageSerializer.encode([1], type: .fullSnapshot, matchID: 42))
        var smallAttempts = 0
        for _ in 0..<10_000 {
            gate.enqueue(data: small, from: "host", now: 1) { ticket in
                smallAttempts += 1; XCTAssertNotNil(TankArenaMessageSerializer.decode(data: small)); gate.finish(ticket)
            }
        }
        XCTAssertEqual(smallAttempts, 12)
        gate.enqueue(data: small, from: "host", now: 2) { ticket in
            smallAttempts += 1; gate.finish(ticket)
        }
        XCTAssertEqual(smallAttempts, 13)
    }

    func testLobbyStartAndTerminalFramesRespectLifecycle() throws {
        let gate = TankArenaIngress()
        gate.update(.init(peers: ["host"], hostID: "host", isHost: false))
        let start = TankArenaStartMatchMessage(randomSeed: 42, humanPlayerIndices: [1, 2],
            classSelections: [:], playerIndexByGamePlayerID: ["host": 1, "guest": 2])
        let data = try XCTUnwrap(TankArenaMessageSerializer.encode(start, type: .startMatch))
        var starts = 0
        gate.enqueue(data: data, from: "host", now: 0) { ticket in
            let decoded = TankArenaMessageSerializer.decode(data: data).flatMap {
                TankArenaMessageSerializer.decodePayload(TankArenaStartMatchMessage.self, from: $0.payload)
            }
            XCTAssertEqual(decoded?.randomSeed, 42); starts += 1; gate.finish(ticket)
        }
        XCTAssertEqual(starts, 1)
        gate.update(.init(peers: ["host"], hostID: "host", isHost: false, matchID: 42))
        var snapshot = try TankArenaSimulation(config: Incursion2Battlefield.config).snapshot()
        snapshot.tick = 61; snapshot.winnerPlayerIndex = 1
        let terminal = try XCTUnwrap(TankArenaMessageSerializer.encode(snapshot, type: .terminalResult, matchID: 42))
        var terminals = 0
        gate.enqueue(data: terminal, from: "host", now: 0) { ticket in
            let decoded = TankArenaMessageSerializer.decode(data: terminal).flatMap {
                TankArenaMessageSerializer.decodePayload(TankArenaSnapshot.self, from: $0.payload)
            }
            XCTAssertEqual(decoded?.tick, 61); XCTAssertEqual(decoded?.winnerPlayerIndex, 1)
            terminals += 1; gate.finish(ticket)
        }
        XCTAssertEqual(terminals, 1)
        gate.update(.init())
        gate.enqueue(data: terminal, from: "host", now: 2) { _ in XCTFail("Disconnected peer scheduled work") }
    }
}
