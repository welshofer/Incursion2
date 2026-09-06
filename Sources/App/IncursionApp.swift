import SwiftUI

@main
struct Incursion2App: App {
    var body: some Scene {
        WindowGroup("Incursion 2") {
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
