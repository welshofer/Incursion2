import XCTest
import GameKit
@testable import Incursion2

final class TankArenaActionDeliveryTests: XCTestCase {
    private func simulation(_ selection: TankClass = .medium) throws -> TankArenaSimulation {
        let map = TankArenaMapSelection.riverValley
        return try TankArenaSimulation(config: map.config, humanPlayerCount: 4,
            arenaWidthTiles: 64, arenaHeightTiles: 64, randomSeed: 17,
            classSelections: [1: selection], battlefield: map.makeMap())
    }

    private func transmit<T: Codable>(_ value: T, type: TankArenaMessageType) throws -> T {
        let data = try XCTUnwrap(TankArenaMessageSerializer.encode(value, type: type, matchID: 117))
        let decoded = try XCTUnwrap(TankArenaMessageSerializer.decode(data: data))
        XCTAssertEqual(decoded.matchID, 117)
        XCTAssertEqual(decoded.type, type)
        return try XCTUnwrap(TankArenaMessageSerializer.decodePayload(T.self, from: decoded.payload))
    }

    func testTapIDsReorderedDuplicatedPrivateAndBounded() throws {
        let sim = try simulation()
        let taps = [TankArenaAction.Kind.fire, .mine, .ability].enumerated().map {
            TankArenaAction(id: $0.offset + 1, kind: $0.element, observedTick: 0, life: 0)
        }
        for tap in taps.reversed() + taps { sim.submit(tap, for: 1) }
        sim.advanceTick()
        let first = sim.playerSnapshot(forPlayerIndex: 1)
        let receipts = try XCTUnwrap(first.actionReceipts)
        XCTAssertEqual(receipts.map(\.id).sorted(), [1, 2, 3])
        XCTAssertTrue(receipts.allSatisfy { $0.result == .accepted && $0.tick == 1 })
        XCTAssertEqual(first.tanks.first?.reloadTicksRemaining, 225)
        XCTAssertEqual(first.radarPings.count, 1)
        XCTAssertEqual(first.mines.count, 1)
        XCTAssertNil(sim.playerSnapshot(forPlayerIndex: 2).actionReceipts)
        XCTAssertNil(sim.dynamicSnapshot(forPlayerIndex: 2).actionReceipts)
        XCTAssertEqual(try transmit(first, type: .fullSnapshot).actionReceipts, receipts)
        for _ in 0..<5 {
            for tap in taps { sim.submit(tap, for: 1) }
            sim.advanceTick()
        }
        let dynamic = try transmit(sim.dynamicSnapshot(forPlayerIndex: 1), type: .dynamicState)
        XCTAssertEqual(dynamic.actionReceipts, receipts)
        XCTAssertEqual(dynamic.mines.count, 1)
        XCTAssertEqual(dynamic.radarPings.count, 1)
        XCTAssertEqual(dynamic.tanks.first?.reloadTicksRemaining, 220)
        for _ in 0..<19 { sim.advanceTick() }
        XCTAssertNil(sim.playerSnapshot(forPlayerIndex: 1).actionReceipts)
    }

    func testShortPressCannotCrossReloadOrRespawn() throws {
        for (type, interval) in [(TankClass.light, 150), (.medium, 225), (.heavy, 300)] {
            let sim = try simulation(type)
            sim.submit(.init(id: 1, kind: .fire, observedTick: 0, life: 0), for: 1)
            sim.advanceTick()
            XCTAssertEqual(sim.snapshot().tanks.first?.reloadTicksRemaining, interval)
            for _ in 0..<interval { sim.advanceTick() }
            XCTAssertEqual(sim.snapshot().tanks.first?.reloadTicksRemaining, 0)
            sim.submit(.init(id: 2, kind: .fire, observedTick: interval, life: 0), for: 1)
            sim.submit(.init(id: 3, kind: .fire, observedTick: sim.currentTick, life: 1), for: 1)
            sim.submit(.init(id: 4, kind: .fire, observedTick: 1, life: 0), for: 1)
            sim.advanceTick()
            let view = sim.playerSnapshot(forPlayerIndex: 1)
            XCTAssertEqual(view.actionReceipts?.map(\.result), [.reloading, .expired, .expired])
            XCTAssertEqual(view.tanks.first?.reloadTicksRemaining, 0)
            sim.submit(.init(id: 5, kind: .fire, observedTick: sim.currentTick, life: 0), for: 1)
            sim.advanceTick()
            XCTAssertEqual(sim.snapshot().tanks.first?.reloadTicksRemaining, interval)
        }
    }
}

extension TankArenaActionDeliveryTests {
    /// Use both real drivers, the actual binary/LZ4 envelope, restricted views
    /// and one virtual monotonic clock. Only the GameKit transport is replaced.
    @MainActor
    func testUnreliableRouteAndThreeSecondBlackout() throws {
        var routes: [TankArenaRouteMetrics] = []
        for rtt in [0, 60, 120] {
            for loss in [0, 1, 5] {
                for forced in [false, true] {
                    routes.append(try exerciseRoute(rtt: rtt, loss: loss, loseFirstPair: forced))
                }
            }
        }
        try TankArenaRouteMetrics.verify(routes)
    }

    /// A permutation of each 100 packet positions. Index each direction by
    /// packets actually sent, since most host snapshots use even ticks.
    private struct LossSchedule {
        var sent = 0
        var lost = 0
        mutating func drop(_ percent: Int) -> Bool {
            sent += 1
            guard ((sent + 85) * 37) % 100 < percent else { return false }
            lost += 1
            return true
        }
    }

    @MainActor
    private func exerciseRoute(rtt: Int, loss: Int, loseFirstPair: Bool) throws -> TankArenaRouteMetrics {
        var metrics = TankArenaRouteMetrics(rtt: rtt, loss: loss, forced: loseFirstPair)
        // Vary the local input phase over the 33.3 ms tick. Keep the guest
        // probe on the original schedule to preserve forced retry coverage.
        let hostPress = 201 + (rtt / 5 + loss * 7 + (loseFirstPair ? 16 : 0)) % 33
        var now = 0.0
        let hostLink = TankArenaNetworkSession(match: GKMatch())
        let clientLink = TankArenaNetworkSession(match: GKMatch())
        let host = try TankArenaMatchDriver(mode: .host(hostLink), localPlayerIndex: 1,
            classSelections: [2: .medium], humanPlayerIndices: [1, 2, 3, 4], randomSeed: 117, clock: { now })
        let client = try TankArenaMatchDriver(mode: .client(clientLink), localPlayerIndex: 2,
            classSelections: [2: .medium], humanPlayerIndices: [1, 2, 3, 4], randomSeed: 117, clock: { now })
        defer { host.stop(); client.stop() }
        host.ready = true
        client.ready = true
        host.advance(at: now)
        clientLink.onFullSnapshotReceived?(try transmit(XCTUnwrap(host.fullView(for: 2)), type: .fullSnapshot))
        client.advance(at: now)
        var packets: [TankArenaInputMessage] = []
        client.onClientInputSent = { packets.append($0) }
        var incoming: [Int: [TankArenaInputMessage]] = [:]
        var returning: [Int: [TankArenaDynamicSnapshot]] = [:]
        var lastTick = 0
        var attempted = 0
        var firstReply: Int?
        var firstAction: Int?
        var dropNextReply = loseFirstPair
        var upstream = LossSchedule()
        var downstream = LossSchedule()
        var received: [Int: TankArenaActionReceipt] = [:]
        var lastFire: TankArenaAction?
        let description = "\(rtt) ms RTT, \(loss)% loss, forced first losses=\(loseFirstPair)"
        var stalls: [Bool] = []
        client.onRemoteHostStalled = { stalls.append($0) }
        var lastPacket: TankArenaInputMessage?
        var lastGuestTick = 0
        for ms in 1...5200 {
            now = Double(ms) / 1000
            let interrupted = (1000..<4200).contains(ms)
            var steering = TankArenaInputState.idle
            if (100..<700).contains(ms) { steering.hullTurn = 1 }
            if ms <= 700 && ms.isMultiple(of: 25) {
                host.setRendererInput(steering, generation: host.inputGeneration)
                client.setRendererInput(steering, generation: client.inputGeneration)
            }
            if ms == hostPress {
                let tick = try XCTUnwrap(host.latest?.tick)
                for (i, kind) in [TankArenaAction.Kind.fire, .mine, .ability].enumerated() {
                    host.setRendererInput(steering, generation: host.inputGeneration,
                        tap: .init(id: 11 + i, kind: kind, observedTick: tick, life: 0))
                }
            }
            if ms == 300 || ms == 1300 {
                let tick = try XCTUnwrap(client.latest?.tick)
                var aim = steering
                aim.aim = .init(x: 1, y: 0)
                for (i, kind) in [TankArenaAction.Kind.fire, .mine, .ability].enumerated() {
                    let tap = TankArenaAction(id: (ms == 300 ? 1 : 4) + i, kind: kind, observedTick: tick, life: 0)
                    if kind == .fire && ms == 300 { lastFire = tap }
                    client.setRendererInput(aim, generation: client.inputGeneration, tap: tap)
                }
            }
            client.advance(at: now)
            for raw in packets {
                let packet = try transmit(raw, type: .input)
                if interrupted {
                    if packet.actions != nil { lastPacket = packet }
                    continue
                }
                if ms >= 4200 { XCTAssertNil(packet.actions, description) }
                let sequence = packet.tick
                let jitter = (sequence * 13) % 19 - 9
                let due = ms + max(0, rtt / 2 + jitter)
                if let actions = packet.actions {
                    attempted += 1
                    XCTAssertEqual(actions.first, lastFire, description)
                    if loseFirstPair && attempted == 1 { continue }
                    if loseFirstPair && attempted == 2 {
                        // Force a retry behind a later sequence number.
                        incoming[due + 42, default: []].append(packet)
                        incoming[due + 44, default: []].append(packet)
                        continue
                    }
                }
                if upstream.drop(loss) { continue }
                incoming[due, default: []].append(packet)
                if sequence % 5 == 0 { incoming[due + 21, default: []].append(packet) }
            }
            packets.removeAll(keepingCapacity: true)
            for packet in incoming.removeValue(forKey: ms) ?? [] where !interrupted {
                hostLink.onInputReceived?(packet)
            }
            if ms == 4200 {
                // The first reliable recovery snapshot must supersede the old
                // queue. Replay one packet from before recovery at the host.
                clientLink.onFullSnapshotReceived?(try transmit(XCTUnwrap(host.fullView(for: 2)), type: .fullSnapshot))
                hostLink.onInputReceived?(try XCTUnwrap(lastPacket))
                client.setRendererInput(.idle, generation: 0, tap: lastFire)
            }
            host.advance(at: now)
            if let current = host.latest?.tick, current != lastTick {
                lastTick = current
                let snapshot = try XCTUnwrap(host.dynamicView(for: 2))
                let local = try XCTUnwrap(host.latest)
                XCTAssertTrue(local.actionReceipts?.allSatisfy { (11...13).contains($0.id) } ?? true, description)
                try metrics.record(local, player: 1, ms: ms, press: hostPress)
                if let responses = snapshot.actionReceipts {
                    if firstAction == nil { firstAction = ms }
                    for receipt in responses {
                        if receipt.id <= 3 {
                            XCTAssertEqual(receipt.result, .accepted, description)
                            if let previous = received[receipt.id] { XCTAssertEqual(receipt, previous, description) }
                            received[receipt.id] = receipt
                        } else { XCTAssertEqual(receipt.result, .expired, description) }
                    }
                    if dropNextReply { dropNextReply = false; continue }
                }
                let decision = snapshot.actionReceipts?.last?.tick == current
                let delivery = host.publication(for: 2)
                if decision || current.isMultiple(of: 2) { XCTAssertNotNil(delivery, description) }
                if !interrupted && delivery != nil && !downstream.drop(loss) {
                    let due = ms + max(0, rtt / 2 + (current * 7) % 17 - 8)
                    let packet = try transmit(snapshot, type: .dynamicState)
                    returning[due, default: []].append(packet)
                    if current % 6 == 0 { returning[due + 80, default: []].append(packet) }
                }
            }
            for packet in returning.removeValue(forKey: ms) ?? [] where !interrupted {
                clientLink.onDynamicSnapshotReceived?(packet)
                if let latest = client.latest, latest.tick > lastGuestTick {
                    lastGuestTick = latest.tick
                    try metrics.record(latest, player: 2, ms: ms, press: 300)
                }
                if firstReply == nil && client.latest?.actionReceipts?.contains(where: { $0.id == 1 }) == true {
                    firstReply = ms
                }
            }
        }
        XCTAssertEqual(received.count, 3, description)
        XCTAssertEqual(Set(received.values.map(\.tick)).count, 1, description)
        XCTAssertGreaterThanOrEqual(attempted, loseFirstPair ? 3 : 1, description)
        XCTAssertLessThanOrEqual(attempted, 6, description)
        XCTAssertEqual(upstream.lost > 0, loss > 0, description)
        XCTAssertEqual(downstream.lost > 0, loss > 0, description)
        XCTAssertEqual(stalls, [true, false], description)
        let result = try XCTUnwrap(host.fullView(for: 2))
        XCTAssertEqual(result.mines.count, 1, description)
        XCTAssertEqual(result.tanks.first(where: { $0.playerIndex == 2 })?.minesRemaining, 2, description)
        let decision = try XCTUnwrap(firstAction) - 300
        let reply = try XCTUnwrap(firstReply) - 300
        XCTAssertLessThanOrEqual(decision, 260, description)
        XCTAssertLessThan(reply, 600, description)
        print("ACTION ROUTE \(description) attempts=\(attempted) host_ms=\(decision) ack_ms=\(reply) decisions=\(received.count)")
        return metrics
    }

    func testRemoteMovementPrefersNewSamplesAndNeverProlongsTriggers() {
        var controls = TankArenaRemoteControls()
        var input = TankArenaInputState.idle
        input.throttle = 1
        input.firing = true
        input.abilityActivated = true
        input.dropMine = true
        controls.receive(.init(playerIndex: 2, input: input, tick: 2, observedTick: 50, life: 1), at: 54)
        controls.receive(.init(playerIndex: 2, input: .idle, tick: 3, observedTick: 49, life: 1), at: 54)
        XCTAssertEqual(controls.sample(at: 54, life: 1), input)
        for t in 55...56 {
            let missing = controls.sample(at: t, life: 1)
            XCTAssertEqual(missing.throttle, 1)
            XCTAssertFalse(missing.firing || missing.abilityActivated || missing.dropMine)
        }
        XCTAssertEqual(controls.sample(at: 54, life: 2), .idle)
        XCTAssertEqual(controls.sample(at: 57, life: 1), .idle)
    }

    func testRetryMemoryAndLifetimeAreBounded() {
        var box = TankArenaActionOutbox()
        for id in 1...100 {
            box.submit(.init(id: id, kind: .fire, observedTick: 1, life: 0), at: 0)
        }
        XCTAssertEqual(box.take(at: 0, tick: 1, life: 0)?.count, TankArenaAction.capacity)
        box.acknowledge([.init(id: 1, kind: .mine, result: .accepted, tick: 2)])
        XCTAssertEqual(box.take(at: 0.03, tick: 1, life: 0)?.count, TankArenaAction.capacity)
        box.acknowledge([.init(id: 1, kind: .fire, result: .reloading, tick: 2)])
        XCTAssertEqual(box.take(at: 0.06, tick: 1, life: 0)?.count, TankArenaAction.capacity - 1)
        XCTAssertNil(box.take(at: 0.21, tick: 1, life: 0))
        box.submit(.init(id: 10, kind: .ability, observedTick: 1, life: 0), at: 0.30)
        XCTAssertNil(box.take(at: 0.31, tick: 1, life: 1))
        XCTAssertFalse(TankArenaAction(id: Int.max, kind: .mine, observedTick: 1, life: 0).isValid)
        XCTAssertFalse(TankArenaAction(id: 1, kind: .fire, observedTick: 1, life: 0, target: .zero).isValid)
    }
}

extension TankArenaActionDeliveryTests {
    func testSustainedTriggerStillUsesTheClassReloadAndOneAuthoritativeBarrel() throws {
        let sim = try simulation()
        var input = TankArenaInputState.idle
        input.aim = .init(x: -1, y: 0)
        input.firing = true
        sim.submit(.init(id: 1, kind: .fire, observedTick: 0, life: 0), for: 1)
        var discharges: [Int] = []
        for tick in 1...452 {
            sim.setInput(for: 1, input: input)
            sim.advanceTick()
            let current = sim.playerSnapshot(forPlayerIndex: 1)
            guard let tank = current.tanks.first, let shot = tank.discharge, shot.tick == tick else { continue }
            discharges.append(tick)
            if tick == 1 {
                XCTAssertGreaterThan(shot.aimError, 0.2)
                let shell = try XCTUnwrap(current.projectiles.first(where: { $0.ownerPlayerIndex == 1 }))
                let direction = shell.velocity.normalized()
                XCTAssertEqual(direction.x, -sin(shot.angle), accuracy: 1e-6)
                XCTAssertEqual(direction.y, cos(shot.angle), accuracy: 1e-6)
            }
            XCTAssertEqual(tank.turretAngle, shot.angle, accuracy: 1e-6)
        }
        XCTAssertEqual(discharges, [1, 226, 451])
    }

    @MainActor
    func testHostFreezeDiscardsInFlightCommandsBeforeCatchUpAndAcceptsFreshOnes() throws {
        var now = 0.0
        let session = TankArenaNetworkSession(match: GKMatch())
        let host = try TankArenaMatchDriver(mode: .host(session), localPlayerIndex: 1,
            classSelections: [2: .medium], humanPlayerIndices: [1, 2, 3, 4], randomSeed: 57, clock: { now })
        defer { host.stop() }
        host.ready = true
        host.advance(at: now)
        let tap = TankArenaAction(id: 1, kind: .fire, observedTick: 0, life: 0)
        host.setRendererInput(.idle, generation: 0, tap: tap)
        let old = TankArenaInputMessage(playerIndex: 2, input: .idle, tick: 2, observedTick: 0, life: 0, actions: [tap])
        session.onInputReceived?(old)
        now = 3.2
        host.advance(at: now)
        session.onInputReceived?(old)
        now += 1.0 / 30
        host.advance(at: now)
        for player in [1, 2] {
            let view = try XCTUnwrap(host.fullView(for: player))
            XCTAssertEqual(view.tanks.first(where: { $0.playerIndex == player })?.reloadTicksRemaining, 0)
            XCTAssertNil(view.actionReceipts)
        }
        let tick = try XCTUnwrap(host.latest?.tick)
        let fresh = TankArenaAction(id: 2, kind: .fire, observedTick: tick, life: 0)
        session.onInputReceived?(.init(playerIndex: 2, input: .idle, tick: tick + 2, observedTick: tick, life: 0, actions: [fresh]))
        now += 1.0 / 30
        host.advance(at: now)
        XCTAssertEqual(host.dynamicView(for: 2)?.actionReceipts?.first?.result, .accepted)
        XCTAssertNil(host.latest?.actionReceipts)
    }

    func testArtilleryKeepsTheOriginalTargetAndRejectsAnInvalidStrike() throws {
        let sim = try simulation(.heavy)
        let tank = try XCTUnwrap(sim.snapshot().tanks.first)
        let far = TankArenaVector2(x: 32, y: 32)
        sim.submit(.init(id: 1, kind: .ability, observedTick: 0, life: 0, target: far), for: 1)
        sim.advanceTick()
        XCTAssertEqual(sim.playerSnapshot(forPlayerIndex: 1).actionReceipts?.first?.result, .blocked)
        let target = tank.position + TankArenaVector2(x: 3, y: -3)
        let order = TankArenaAction(id: 2, kind: .ability, observedTick: 1, life: 0, target: target)
        sim.submit(order, for: 1)
        sim.submit(.init(id: 2, kind: .ability, observedTick: 1, life: 0, target: far), for: 1)
        sim.advanceTick()
        sim.submit(order, for: 1)
        sim.advanceTick()
        let view = sim.playerSnapshot(forPlayerIndex: 1)
        XCTAssertEqual(view.artilleryStrikes.map(\.targetPosition), [target])
        XCTAssertEqual(view.actionReceipts?.map(\.result), [.blocked, .accepted])
    }
}
