import AppKit

@MainActor
@main
final class CrossingApp: NSObject, NSApplicationDelegate {
    private var bridge: GodotMatchBridge?
    private var watch: Task<Void, Never>?

    static func main() {
        let app = NSApplication.shared
        let delegate = CrossingApp()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            if CommandLine.arguments.contains("--self-check") {
                try CrossingChecks.run()
                NSApp.terminate(nil)
                return
            }
            let next = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
                classSelections: [1: .medium, 2: .heavy], humanPlayerIndices: [1, 2],
                randomSeed: 0xB41D6E, onMatchEnded: { _ in })
            bridge = next
            next.onLeave = { NSApp.terminate(nil) }
            try next.setUpCrossing("river/1/vanguard/range")
            try next.start()
            watch = Task { [weak self] in
                while !Task.isCancelled {
                    if let failure = self?.bridge?.failure { self?.report(failure); return }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        } catch {
            report(error.localizedDescription)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        bridge?.showBattlefield()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        watch?.cancel()
        bridge?.stop()
    }

    private func report(_ message: String) {
        if ProcessInfo.processInfo.environment["CROSSING_DIAGNOSTICS"] != nil || CommandLine.arguments.contains("--self-check") {
            FileHandle.standardError.write(Data(("The Crossing failed · " + message + "\n").utf8))
            exit(1)
        }
        let alert = NSAlert()
        alert.messageText = "The Crossing could not open"
        alert.informativeText = message
        alert.runModal()
        NSApp.terminate(nil)
    }
}
