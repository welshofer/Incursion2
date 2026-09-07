import SwiftUI

@main
struct Incursion2App: App {
    @NSApplicationDelegateAdaptor(IncursionAppDelegate.self) private var appDelegate
    var body: some Scene {
        Window("Incursion 2", id: "main") {
            if ProcessInfo.processInfo.arguments.contains("--benchmark") {
                BattlefieldBenchmarkView()
            } else {
                TankArenaGameView()
                    .task { GameCenterManager.shared.authenticate() }
            }
        }
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
    }
}

@MainActor
final class IncursionAppDelegate: NSObject, NSApplicationDelegate {
    // The main window is intentionally hidden while its battlefield helper is open.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let resume = BattlefieldWindowRouting.resume else { return true }
        resume()
        return false
    }
}
