import Foundation

/// Session-owned terminal traffic survives renderer teardown. Live snapshots never enter here.
@MainActor
final class TankArenaTerminalDelivery {
    private let control: TankArenaControlDelivery
    private let acknowledgmentDelay: Duration
    private var task: Task<Void, Never>?
    private var tick: Int?
    private var pending: Set<String> = []
    private var completion: ((Set<String>) -> Void)?
    private(set) var receivedTick: Int?

    init(retryDelay: Duration = .milliseconds(500), acknowledgmentDelay: Duration = .seconds(2)) {
        control = TankArenaControlDelivery(retryDelay: retryDelay)
        self.acknowledgmentDelay = acknowledgmentDelay
    }

    func begin(tick: Int, peers: Set<String>, send: @escaping (String) throws -> Void,
               completion: @escaping (Set<String>) -> Void) {
        cancel()
        self.tick = tick; pending = peers; self.completion = completion
        guard !peers.isEmpty else { finish(); return }
        sendPending(send)
        guard self.completion != nil else { return }
        task = Task { [weak self] in
            for round in 1...3 {
                guard let self else { return }
                try? await Task.sleep(for: acknowledgmentDelay)
                guard !Task.isCancelled, self.completion != nil else { return }
                if round == 3 { finish() } else { sendPending(send) }
            }
        }
    }

    func acknowledge(tick: Int, peer: String) {
        guard self.tick == tick, pending.remove(peer) != nil else { return }
        control.cancel(key: peer)
        if pending.isEmpty { finish() }
    }

    /// Always acknowledge a valid duplicate, but apply its result only once.
    func receive(tick: Int, acknowledge: () -> Void, apply: () -> Void) {
        guard receivedTick == nil || receivedTick == tick else { return }
        let first = receivedTick == nil
        receivedTick = tick
        acknowledge()
        if first { apply() }
    }

    func cancel() {
        task?.cancel(); task = nil; control.cancel()
        tick = nil; pending.removeAll(); completion = nil
    }

    func reset() { cancel(); receivedTick = nil }

    private func sendPending(_ send: @escaping (String) throws -> Void) {
        for peer in pending.sorted() where pending.contains(peer) {
            control.submit(key: peer, send: { try send(peer) })
        }
    }

    private func finish() {
        let callback = completion, missing = pending
        cancel()
        callback?(missing)
    }
}
