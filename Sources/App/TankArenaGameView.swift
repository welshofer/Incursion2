import SwiftUI

struct TankArenaGameView: View {
    @State private var lobby = TankArenaLobbyState.opening()

    var body: some View {
        Group {
            if lobby.phase == .inMatch {
                GodotMatchView(mode: sceneMode, localPlayerIndex: lobby.matchLocalPlayerIndex,
                    classSelections: lobby.matchClassSelections, humanPlayerIndices: lobby.matchHumanPlayerIndices,
                    randomSeed: lobby.matchRandomSeed, map: lobby.matchMap, battleLength: lobby.matchBattleLength,
                    swapApproaches: lobby.swapApproaches,
                    crossingDeployment: lobby.crossingDeployment, onRestartTraining: { lobby.startTraining() }, onMatchEnded: { lobby.matchEnded($0) },
                    onLeave: { lobby.leaveMatch() }).id(lobby.matchSessionID)
            }
            else { TankArenaLobbyView(lobby: lobby, gameCenterManager: .shared) }
        }
        .frame(minWidth: 1000, minHeight: 700)
        .background(ArenaStyle.ink)
        .preferredColorScheme(.dark)
        .onChange(of: GameCenterManager.shared.isAuthenticated, initial: true) { _, authenticated in
            if authenticated { lobby.registerInvitations() }
        }
    }
    private var sceneMode: TankArenaSceneMode {
        guard let session = lobby.networkSession else { return .solo }
        return session.isHost ? .host(session) : .client(session)
    }
}
