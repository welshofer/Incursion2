import Foundation

/// A tap is a request about a particular life and a particular view of the match.
/// Never give a retry a newer tick or a different artillery target.
struct TankArenaAction: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case fire, mine, ability }

    let id: Int
    let kind: Kind
    let observedTick: Int
    let life: Int
    var target: TankArenaVector2? = nil

    static let maxAge = 8                 // ~267 ms, including snapshot/network age
    static let capacity = 8
    static let maxID = 10_000_000

    var isValid: Bool {
        (1...Self.maxID).contains(id) && (0...1_000_000).contains(observedTick) &&
        (0...1_000_000).contains(life) &&
        (target == nil || (kind == .ability && TankArenaNetworkLimits.worldTarget(target) != nil))
    }
}

struct TankArenaActionReceipt: Codable, Equatable, Sendable {
    enum Result: String, Codable, Sendable {
        case accepted, reloading, cooling, empty, blocked, expired
    }

    let id: Int
    let kind: TankArenaAction.Kind
    let result: Result
    let tick: Int

    static func validated(_ values: [Self]?, through tick: Int) -> [Self]? {
        guard let values, values.count <= TankArenaAction.capacity else { return nil }
        return values.filter {
            (1...TankArenaAction.maxID).contains($0.id) && $0.tick >= 0 && $0.tick <= tick
                && tick - $0.tick <= 18
        }
    }
}

/// The client includes fresh unconfirmed taps in ordinary control packets. A lost
/// acknowledgment costs a few bytes, never a second activation or a blocked turn.
struct TankArenaActionOutbox {
    private struct Pending {
        let tap: TankArenaAction
        let created: Double
        var attempts = 0
    }
    private var pending: [Pending] = []

    mutating func submit(_ tap: TankArenaAction, at time: Double) {
        guard tap.isValid, pending.count < TankArenaAction.capacity,
              !pending.contains(where: { $0.tap.id == tap.id }) else { return }
        pending.append(Pending(tap: tap, created: time))
    }

    mutating func acknowledge(_ receipts: [TankArenaActionReceipt]?) {
        guard let receipts, !pending.isEmpty else { return }
        pending.removeAll { item in
            receipts.contains { $0.id == item.tap.id && $0.kind == item.tap.kind }
        }
    }

    mutating func take(at time: Double, tick: Int, life: Int?) -> [TankArenaAction]? {
        guard !pending.isEmpty else { return nil }
        pending.removeAll {
            $0.attempts >= 6 || time - $0.created > 0.20 || $0.tap.life != life ||
            tick - $0.tap.observedTick > TankArenaAction.maxAge
        }
        guard !pending.isEmpty else { return nil }
        for index in pending.indices { pending[index].attempts += 1 }
        return pending.map(\.tap)
    }
}

/// One inbox per human and match. Admission and execution are separate so that
/// the authoritative simulation can report whether an action actually happened.
final class TankArenaActionInbox {
    private var pending: [TankArenaAction] = []
    private var receipts: [TankArenaActionReceipt] = []
    private var highestID = 0
    private var seen: UInt64 = 0
    private var lastReload = -1
    private var lastMineDelay = -1
    private var lastAbilityDelay = -1
    var lastDecisionTick: Int? { receipts.last?.tick }

    func submit(_ tap: TankArenaAction) {
        guard tap.isValid, pending.count < TankArenaAction.capacity else { return }
        // A small sliding window accepts reordered IDs, including different
        // actions pressed together. IDs older than the window can never replay.
        if tap.id > highestID {
            seen <<= tap.id - highestID
            highestID = tap.id
        }
        let offset = highestID - tap.id
        guard offset < UInt64.bitWidth else { return }
        let bit = UInt64(1) << offset
        guard seen & bit == 0 else { return }
        seen |= bit
        pending.append(tap)
    }

    func cancel() { pending.removeAll(keepingCapacity: true) }

    struct Ready {
        var fire: TankArenaAction?
        var mine: TankArenaAction?
        var ability: TankArenaAction?
    }

    func take(tank: TankArenaTankState, tick: Int) -> Ready {
        // Remember the last unready view. A delayed first packet must not
        // fire just because a cooldown ended during transit.
        if tank.reloadTicksRemaining > 0 { lastReload = tick - 1 }
        if tank.mineCooldownTicksRemaining > 0 || tank.minesRemaining <= 0 { lastMineDelay = tick - 1 }
        if tank.abilityCooldownTicksRemaining > 0 { lastAbilityDelay = tick - 1 }
        var ready = Ready()
        guard !pending.isEmpty else { return ready }
        for tap in pending {
            guard tank.isAlive, tank.deaths == tap.life, tap.observedTick < tick,
                  tick - tap.observedTick <= TankArenaAction.maxAge else {
                finish(tap, .expired, tick: tick)
                continue
            }
            // Check readiness before decrementing timers. A tap during the last
            // tick of a reload must not turn into a queued shot.
            switch tap.kind {
            case .fire:
                if tap.observedTick <= lastReload || ready.fire != nil { finish(tap, .reloading, tick: tick) }
                else { ready.fire = tap }
            case .mine:
                if tank.minesRemaining <= 0 { finish(tap, .empty, tick: tick) }
                else if tap.observedTick <= lastMineDelay || ready.mine != nil { finish(tap, .cooling, tick: tick) }
                else { ready.mine = tap }
            case .ability:
                if tap.observedTick <= lastAbilityDelay || ready.ability != nil { finish(tap, .cooling, tick: tick) }
                else { ready.ability = tap }
            }
        }
        cancel()
        return ready
    }

    func finish(_ tap: TankArenaAction, _ result: TankArenaActionReceipt.Result, tick: Int) {
        if receipts.count == TankArenaAction.capacity { receipts.removeFirst() }
        receipts.append(.init(id: tap.id, kind: tap.kind, result: result, tick: tick))
    }

    func recent(at tick: Int) -> [TankArenaActionReceipt]? {
        guard !receipts.isEmpty else { return nil }
        if let first = receipts.first, tick - first.tick > 18 {
            receipts.removeAll { tick - $0.tick > 18 }
        }
        return receipts.isEmpty ? nil : receipts
    }
}

/// Remote steering is a sample, not an event. Take the newest available sample
/// on the next host tick, even if a round trip took longer than two ticks.
struct TankArenaRemoteControls {
    private var observed = -1
    private var sequence = -1
    private var life = -1
    private var movement = TankArenaInputState.idle
    private var receivedTick = -1

    mutating func receive(_ packet: TankArenaInputMessage, at tick: Int) {
        guard let view = packet.observedTick, let deaths = packet.life,
              view >= 0, view <= tick, tick - view < TankArenaAction.maxAge,
              view > observed || (view == observed && packet.tick > sequence) else { return }
        observed = view
        sequence = packet.tick
        life = deaths
        receivedTick = tick
        movement = packet.input
    }

    func sample(at tick: Int, life currentLife: Int?) -> TankArenaInputState {
        guard life == currentLife, (0...2).contains(tick - receivedTick) else { return .idle }
        if tick == receivedTick { return movement }
        // Bridge at most two missing samples. Never extend a trigger or ability.
        var held = movement
        held.firing = false
        held.dropMine = false
        held.abilityActivated = false
        held.abilityTarget = nil
        return held
    }
}
