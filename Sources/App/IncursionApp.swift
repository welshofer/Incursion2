import SwiftUI

@main
struct IncursionApp: App {
    var body: some Scene {
        WindowGroup {
            TankArenaGameView()
                .task {
                    GameCenterManager.shared.authenticate()
                }
        }
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
    }
}
