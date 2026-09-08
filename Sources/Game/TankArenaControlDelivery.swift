import Foundation

/// Retries a control packet unchanged. A newer packet with the same key supersedes it.
/// Unreliable inputs and live snapshots must never enter this queue.
@MainActor
final class TankArenaControlDelivery {
    enum Status: Equatable { case sending(attempt: Int), failed(String), delivered }
    struct Pending {
        let id = UUID()
        let send: () throws -> Void
        let delivered: () -> Void
        var attempts = 0
    }
    var onStatus: ((String, Status) -> Void)?
    private var pending: [String: Pending] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]
    let retryDelay: Duration

    init(retryDelay: Duration = .milliseconds(500)) { self.retryDelay = retryDelay }

    func submit(key: String, send: @escaping () throws -> Void, delivered: @escaping () -> Void = {}) {
        tasks[key]?.cancel()
        pending[key] = Pending(send: send, delivered: delivered)
        attempt(key)
    }

    func retryFailed() {
        for key in Array(pending.keys) where pending[key]?.attempts == 3 {
            pending[key]?.attempts = 0; attempt(key)
        }
    }

    func cancel(key: String) { tasks.removeValue(forKey: key)?.cancel(); pending.removeValue(forKey: key) }

    func cancel() { for task in tasks.values { task.cancel() }; tasks.removeAll(); pending.removeAll() }

    private func attempt(_ key: String) {
        guard var packet = pending[key] else { return }
        packet.attempts += 1; pending[key] = packet
        onStatus?(key, .sending(attempt: packet.attempts))
        do {
            try packet.send()
            pending.removeValue(forKey: key); tasks.removeValue(forKey: key)
            onStatus?(key, .delivered); packet.delivered()
        } catch {
            if packet.attempts >= 3 { onStatus?(key, .failed(error.localizedDescription)); return }
            let id = packet.id
            tasks[key] = Task { [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: retryDelay)
                guard !Task.isCancelled, pending[key]?.id == id else { return }
                attempt(key)
            }
        }
    }
}
