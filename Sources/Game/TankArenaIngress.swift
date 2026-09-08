import Foundation
import Synchronization

/// Shared with the nonisolated GameKit delegate. Only bounded counters and trusted
/// connection metadata live under this lock; decoding and scheduling never do.
final class TankArenaIngress: Sendable {
    struct Policy: Equatable, Sendable {
        var peers: Set<String> = []
        var hostID = ""
        var isHost = false
        var matchID: UInt64?

        func allows(_ header: TankArenaMessageSerializer.Header, from peer: String) -> Bool {
            guard peers.contains(peer) else { return false }
            switch header.type {
            case .lobbyReady: return isHost && peer != hostID && header.matchID == 0
            case .lobbyUpdate, .startMatch: return !isHost && peer == hostID && header.matchID == 0
            case .input, .terminalAcknowledgment:
                return isHost && peer != hostID && matchID == header.matchID
            case .dynamicState, .fullSnapshot, .playerEvent, .terminalResult:
                return !isHost && peer == hostID && matchID == header.matchID
            }
        }
    }
    struct Ticket: Sendable {
        fileprivate let id: UInt64
        fileprivate let generation: UInt64
        fileprivate let peer: String
        fileprivate let type: TankArenaMessageType
        fileprivate let bytes: Int
    }
    private struct Key: Hashable { let peer: String; let type: UInt8 }
    private struct Budget { var start: TimeInterval; var packets = 0; var bytes = 0 }
    private struct State {
        var policy = Policy()
        var generation: UInt64 = 0
        var nextID: UInt64 = 0
        var budgets: [Key: Budget] = [:]
        var pending: [UInt64: Ticket] = [:]
        var pendingBytes = 0
    }
    private let state = Mutex(State())

    func update(_ policy: Policy) {
        state.withLock {
            guard $0.policy != policy else { return }
            $0.policy = policy
            $0.generation &+= 1
            // Keep budgets and outstanding reservations across match changes so
            // rematches cannot multiply queued work or reset a peer's rate limit.
            $0.budgets = $0.budgets.filter { policy.peers.contains($0.key.peer) }
        }
    }

    func enqueue(data: Data, from peer: String,
                 now: TimeInterval = ProcessInfo.processInfo.systemUptime,
                 schedule: (Ticket) -> Void) {
        guard let header = TankArenaMessageSerializer.inspect(data: data) else { return }
        let ticket: Ticket? = state.withLock { state in
            guard state.policy.peers.count <= 3, state.policy.allows(header, from: peer) else { return nil }
            let key = Key(peer: peer, type: header.type.rawValue)
            let streaming = header.type == .input || header.type == .dynamicState
            let packetLimit = header.type == .input ? 120 : (streaming ? 40 : 12)
            let byteLimit = streaming ? 8_000_000 : 1_200_000
            let queueLimit = streaming ? 8 : 2
            var budget = state.budgets[key] ?? Budget(start: now)
            if now - budget.start >= 1 { budget = Budget(start: now) }
            guard budget.packets < packetLimit, data.count <= byteLimit - budget.bytes,
                  state.pending.count < 48, data.count <= 4_000_000 - state.pendingBytes,
                  state.pending.values.filter({ $0.peer == peer && $0.type == header.type }).count < queueLimit
            else { return nil }
            budget.packets += 1; budget.bytes += data.count
            state.budgets[key] = budget
            state.nextID &+= 1
            let ticket = Ticket(id: state.nextID, generation: state.generation,
                                peer: peer, type: header.type, bytes: data.count)
            state.pending[ticket.id] = ticket
            state.pendingBytes += data.count
            return ticket
        }
        if let ticket { schedule(ticket) }
    }

    /// Recheck after the actor hop: a disconnect/rematch may invalidate queued work.
    func isCurrent(_ ticket: Ticket) -> Bool {
        state.withLock { $0.pending[ticket.id] != nil && $0.generation == ticket.generation }
    }

    func finish(_ ticket: Ticket) {
        state.withLock {
            if $0.pending.removeValue(forKey: ticket.id) != nil { $0.pendingBytes -= ticket.bytes }
        }
    }
}
