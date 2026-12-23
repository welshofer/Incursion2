import SwiftUI

@MainActor
enum BattlefieldWindowRouting {
    static var resume: (() -> Void)?
}

struct GodotMatchView: View {
    let mode: TankArenaSceneMode
    let localPlayerIndex: Int
    let classSelections: [Int: TankClass]?
    let humanPlayerIndices: Set<Int>?
    let randomSeed: UInt64
    var map: TankArenaMapSelection = .riverValley
    var battleLength: TankArenaBattleLength = .short
    var crossingDeployment: String? = nil
    var onRestartTraining: (() -> Void)? = nil
    let onMatchEnded: (TankArenaSnapshot) -> Void
    let onLeave: () -> Void
    @State private var bridge: GodotMatchBridge?
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 22) {
            Text("INCURSION 2").font(ArenaStyle.heading(42))
            if let message = failure ?? bridge?.failure {
                Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
            } else if bridge?.connected == true {
                Text("Your battlefield is open.").font(.title3)
                Button("RETURN TO BATTLEFIELD") { bridge?.showBattlefield() }
                    .buttonStyle(ArenaButtonStyle(prominent: true))
            } else {
                ProgressView("Preparing \(map.title)…")
            }
            Button("LEAVE MATCH", action: onLeave).buttonStyle(ArenaButtonStyle())
        }
        .padding(40).frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(ArenaStyle.cream).background(ArenaStyle.ink)
        .background(GodotWindowHandoff(active: bridge?.connected == true && bridge?.failure == nil,
                                       showBattlefield: { bridge?.showBattlefield() }))
        .task {
            do {
                let session = try GodotMatchBridge(mode: mode, localPlayerIndex: localPlayerIndex,
                    classSelections: classSelections, humanPlayerIndices: humanPlayerIndices,
                    randomSeed: randomSeed, map: map, battleLength: battleLength, onMatchEnded: onMatchEnded)
                if let crossingDeployment { try session.setUpCrossing(crossingDeployment) }
                bridge = session; session.onLeave = onLeave; session.onRestartTraining = onRestartTraining
                let args = ProcessInfo.processInfo.arguments
                let output = args.firstIndex(of: "--playable-benchmark").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
                try session.start(benchmarkOutput: output)
            } catch { failure = error.localizedDescription }
        }
        .onDisappear { bridge?.stop() }
    }
}

/// Keep the lobby available for results/errors without leaving a placeholder window
/// behind the separate engine window. Dock activation returns to the active match.
private struct GodotWindowHandoff: NSViewRepresentable {
    let active: Bool
    let showBattlefield: () -> Void

    func makeNSView(context: Context) -> WindowProbe { WindowProbe() }
    func updateNSView(_ view: WindowProbe, context: Context) {
        view.showBattlefield = showBattlefield
        view.setActive(active)
    }
    static func dismantleNSView(_ view: WindowProbe, coordinator: ()) { view.restore() }

    final class WindowProbe: NSView {
        private weak var lobbyWindow: NSWindow?
        private var active = false
        private var hiddenForMatch = false
        private var activationObserver: NSObjectProtocol?
        var showBattlefield: (() -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { lobbyWindow = window; applyVisibility() }
        }

        func setActive(_ value: Bool) {
            guard active != value else { return }
            active = value
            if value {
                BattlefieldWindowRouting.resume = { [weak self] in
                    self?.applyVisibility(); self?.showBattlefield?()
                }
                activationObserver = NotificationCenter.default.addObserver(
                    forName: NSApplication.didBecomeActiveNotification, object: NSApp, queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self, self.active else { return }
                        self.applyVisibility(); self.showBattlefield?()
                    }
                }
                applyVisibility()
                showBattlefield?()
            } else { restore() }
        }

        private func applyVisibility() {
            guard active, let lobbyWindow else { return }
            hiddenForMatch = true
            lobbyWindow.orderOut(nil)
        }

        func restore() {
            active = false
            BattlefieldWindowRouting.resume = nil
            if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
            activationObserver = nil
            guard hiddenForMatch else { return }
            hiddenForMatch = false
            lobbyWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
    }
}
