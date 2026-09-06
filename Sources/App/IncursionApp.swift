import SwiftUI

@main
struct Incursion2App: App {
    var body: some Scene {
        WindowGroup("Incursion 2") {
            TankArenaGameView()
                .task {
                    GameCenterManager.shared.authenticate()
                }
        }
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
    }
}
