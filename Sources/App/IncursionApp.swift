import SwiftUI

@main
struct Incursion2App: App {
    @NSApplicationDelegateAdaptor(IncursionAppDelegate.self) private var appDelegate
    var body: some Scene {
        Window("Incursion 2 · The Crossing", id: "main") {
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil ||
               ProcessInfo.processInfo.arguments.contains("--playable-benchmark") {
                Color.clear.frame(width: 1, height: 1)
            } else if ProcessInfo.processInfo.arguments.contains("--benchmark") {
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
    private var benchmarkBridge: GodotMatchBridge?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--playable-benchmark"), args.indices.contains(index + 1) else { return }
        do {
            let configURL = URL(fileURLWithPath: args[index + 1] + ".config.json")
            let config = (try? Data(contentsOf: configURL)).flatMap {
                (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any]
            }
            let normalBenchmark = ["normal", "normal-effects"].contains(config?["workload"] as? String ?? "legacy-stress")
            guard let battleLength = TankArenaBattleLength(rawValue: config?["battleLength"] as? String ?? "short") else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
                classSelections: [1: .medium, 2: .light, 3: .heavy, 4: .medium], humanPlayerIndices: normalBenchmark ? [1] : [1, 2, 3, 4],
                randomSeed: 9, map: .canyonPass, battleLength: battleLength, onMatchEnded: { _ in })
            if let cycles = config?["map_cycles"] as? Int, cycles > 0 {
                try bridge.setUpCrossing("river/1/vanguard/duel")
            }
            benchmarkBridge = bridge; bridge.onLeave = { NSApp.terminate(nil) }
            try bridge.start(benchmarkOutput: args[index + 1], normalBenchmark: normalBenchmark,
                             fourTanks: config?["workload"] as? String == "four-tanks")
        } catch {
            NSLog("Playable benchmark could not start: \(error)")
            NSApp.terminate(nil)
        }
    }

    // The main window is intentionally hidden while its battlefield helper is open.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let resume = BattlefieldWindowRouting.resume else { return true }
        resume()
        return false
    }
}
