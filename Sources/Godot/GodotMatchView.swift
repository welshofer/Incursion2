import SwiftUI

struct GodotMatchView: View {
    let mode: TankArenaSceneMode
    let localPlayerIndex: Int
    let classSelections: [Int: TankClass]?
    let humanPlayerIndices: Set<Int>?
    let randomSeed: UInt64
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
                ProgressView("Preparing River Valley…")
            }
            Button("LEAVE MATCH", action: onLeave).buttonStyle(ArenaButtonStyle())
        }
        .padding(40).frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(ArenaStyle.cream).background(ArenaStyle.ink)
        .task {
            do {
                let session = try GodotMatchBridge(mode: mode, localPlayerIndex: localPlayerIndex,
                    classSelections: classSelections, humanPlayerIndices: humanPlayerIndices,
                    randomSeed: randomSeed, onMatchEnded: onMatchEnded)
                bridge = session; session.onLeave = onLeave
                try session.start()
            } catch { failure = error.localizedDescription }
        }
        .onDisappear { bridge?.stop() }
    }
}
