import SwiftUI

struct TankArenaGameView: View {
    @State private var lobby = TankArenaLobbyState()
    @State private var latestSnapshot: TankArenaSnapshot?
    @StateObject private var settings = TankArenaRuntimeSettings.shared
    private let arenaMap = RTSMap(width: TankArenaRiverValleyMap.width, height: TankArenaRiverValleyMap.height, name: TankArenaRiverValleyMap.name)

    var body: some View {
        Group {
            if lobby.phase == .inMatch { matchView }
            else { TankArenaLobbyView(lobby: lobby, gameCenterManager: .shared) }
        }
        .frame(minWidth: 1000, minHeight: 700)
        .background(ArenaStyle.ink)
        .preferredColorScheme(.dark)
        .onChange(of: GameCenterManager.shared.isAuthenticated, initial: true) { _, authenticated in
            if authenticated { lobby.registerInvitations() }
        }
        .onChange(of: lobby.phase) { _, phase in
            settings.menuPresented = false
            if phase != .inMatch { latestSnapshot = nil }
        }
    }
    private var sceneMode: TankArenaSceneMode {
        guard let session = lobby.networkSession else { return .solo }
        return session.isHost ? .host(session) : .client(session)
    }
    private var matchView: some View {
        ZStack {
            PlayCanvasView(map: arenaMap, sessionID: lobby.matchSessionID, sceneMode: sceneMode,
                localPlayerIndex: lobby.matchLocalPlayerIndex,
                classSelections: lobby.matchClassSelections, humanPlayerIndices: lobby.matchHumanPlayerIndices,
                randomSeed: lobby.matchRandomSeed,
                onMatchEnded: { lobby.matchEnded($0) },
                onMatchSnapshotUpdated: { latestSnapshot = $0 }, menuPresented: settings.menuPresented)
            VStack(spacing: 0) {
                topBar
                Spacer()
                if let tank = localTank, !tank.isAlive {
                    VStack(spacing: 5) {
                        Text("BACK IN THE FIGHT IN \(max(1, Int(ceil(Double(tank.respawnTicksRemaining) / 30))))")
                            .font(ArenaStyle.heading(24))
                        Text("New tank. Same grudge.").font(.callout)
                    }.padding(22).background(ArenaStyle.ink.opacity(0.9), in: RoundedRectangle(cornerRadius: 9))
                    Spacer()
                }
                bottomBar
            }.padding(20)
            if settings.menuPresented { pauseMenu }
        }
    }
    private var localTank: TankArenaTankState? {
        latestSnapshot?.tanks.first { $0.playerIndex == lobby.matchLocalPlayerIndex }
    }
    private var topBar: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 1) {
                Text("INCURSION").font(ArenaStyle.heading(21)).tracking(-0.5)
                Text("RIVER VALLEY").font(ArenaStyle.label(9)).tracking(2).foregroundStyle(ArenaStyle.gold)
            }.padding(12).background(ArenaStyle.ink.opacity(0.9), in: RoundedRectangle(cornerRadius: 7))
            Spacer(minLength: 0)
            HStack(spacing: 16) {
                ForEach((latestSnapshot?.scores ?? []).sorted { $0.playerIndex < $1.playerIndex }) { tank in
                    HStack(spacing: 7) {
                        Circle().fill(ArenaStyle.player(tank.playerIndex)).frame(width: 7, height: 7)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(tank.playerIndex == lobby.matchLocalPlayerIndex ? "YOU" : "P\(tank.playerIndex)")
                                .font(ArenaStyle.label(9)).foregroundStyle(.white.opacity(0.55))
                            Text("\(tank.kills)").font(ArenaStyle.heading(23)).monospacedDigit()
                        }
                    }
                }
                Rectangle().fill(.white.opacity(0.18)).frame(width: 1, height: 28)
                VStack(spacing: 1) {
                    Text(timerText).font(.system(size: 23, weight: .bold, design: .monospaced)).monospacedDigit()
                    Text("FIRST TO 10").font(ArenaStyle.label(8)).tracking(1)
                }
            }.padding(.horizontal, 18).padding(.vertical, 10).background(ArenaStyle.ink.opacity(0.93), in: RoundedRectangle(cornerRadius: 7))
            Spacer(minLength: 0)
            Button { settings.menuPresented = true } label: {
                Image(systemName: "pause.fill").font(.system(size: 16)).frame(width: 46, height: 52)
            }.buttonStyle(.plain).background(ArenaStyle.ink.opacity(0.9), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityLabel("Pause and settings").help("Pause and settings (Esc)")
        }.foregroundStyle(ArenaStyle.cream)
    }
    private var timerText: String {
        let seconds = max(0, Int(ceil(latestSnapshot?.matchTimerSeconds ?? 240)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    private var bottomBar: some View {
        HStack(alignment: .bottom) {
            Spacer().frame(width: settings.showMinimap ? 145 : 0)
            if let tank = localTank {
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(tank.tankClass.arcadeName).font(ArenaStyle.label(10)).tracking(1)
                            Spacer()
                            Text("\(tank.health) / \(tank.maxHealth)").font(.system(size: 11, weight: .semibold, design: .monospaced))
                        }
                        ProgressView(value: Double(tank.health), total: Double(tank.maxHealth))
                            .tint(tank.health < tank.maxHealth / 3 ? .red : ArenaStyle.player(tank.playerIndex))
                        HStack {
                            Text(tank.reloadTicksRemaining == 0 ? "●  CANNON READY" : "RELOADING")
                            Spacer()
                            if tank.reloadTicksRemaining > 0 {
                                Text(String(format: "%.1fs", Double(tank.reloadTicksRemaining) / 30)).monospacedDigit()
                            }
                        }.font(ArenaStyle.label(9)).tracking(1).foregroundStyle(ArenaStyle.gold)
                        ProgressView(value: latestSnapshot?.reloadProgressByPlayerIndex[tank.playerIndex] ?? 1)
                            .tint(ArenaStyle.gold).scaleEffect(y: 0.65)
                    }.frame(width: 185)
                    Rectangle().fill(.white.opacity(0.18)).frame(width: 1, height: 40)
                    equipment(key: "E", title: tank.tankClass.abilityName, detail: tank.abilityCooldownTicksRemaining > 0 ? "\(Int(ceil(Double(tank.abilityCooldownTicksRemaining) / 30)))s" : "READY")
                    equipment(key: "M", title: "MINES", detail: "\(tank.minesRemaining) LEFT")
                }.padding(16).background(ArenaStyle.ink.opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
            }
            Spacer()
            Text("W S  DRIVE · A D  TURN\n\(settings.mouseAimEnabled ? "MOUSE" : "← →")  AIM · SPACE  FIRE")
                .font(ArenaStyle.label(9)).tracking(1).lineSpacing(5).multilineTextAlignment(.trailing)
                .foregroundStyle(.white.opacity(0.8)).padding(12).background(ArenaStyle.ink.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
        }.foregroundStyle(ArenaStyle.cream).allowsHitTesting(false)
    }
    private func equipment(key: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(key).font(ArenaStyle.label(10)).padding(.horizontal, 5).padding(.vertical, 2)
                    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 3))
                Text(title).font(ArenaStyle.label(9))
            }
            Text(detail).font(ArenaStyle.label(9)).foregroundStyle(ArenaStyle.gold)
        }
    }
    private var pauseMenu: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea().onTapGesture { }
            VStack(alignment: .leading, spacing: 22) {
                Text(lobby.networkSession == nil ? "TAKE A BREATHER." : "FIELD SETTINGS.").font(ArenaStyle.heading(30))
                if lobby.networkSession != nil { Text("The online match continues while this menu is open.").font(.caption).foregroundStyle(.secondary) }
                Toggle("Aim with mouse", isOn: $settings.mouseAimEnabled)
                Toggle("Show minimap", isOn: $settings.showMinimap)
                Toggle("Reduce camera shake and effects", isOn: $settings.reducedEffects)
                HStack { Text("Sound"); Slider(value: $settings.effectsVolume, in: 0...1); Text("\(Int(settings.effectsVolume * 100))%").monospacedDigit().frame(width: 40) }
                Text("W / S  Forward / reverse    A / D  Turn hull\nMouse / arrow keys  Aim    Click / Space  Fire\nE  Class ability    M  Drop mine    Tab  Minimap")
                    .font(.system(size: 12)).lineSpacing(6).foregroundStyle(.secondary)
                Text("Crates: cover · Foliage: concealment\nMasonry and rock: cover + concealment\nCanals and rock: impassable")
                    .font(.system(size: 11)).lineSpacing(4).foregroundStyle(ArenaStyle.gold.opacity(0.8))
                HStack {
                    Button("RESUME") { settings.menuPresented = false }.buttonStyle(ArenaButtonStyle(prominent: true)).keyboardShortcut(.cancelAction)
                    Button("LEAVE MATCH") { lobby.leaveMatch() }.buttonStyle(ArenaButtonStyle())
                }
            }.padding(32).frame(width: 480).background(ArenaStyle.ink, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.15)))
        }.foregroundStyle(ArenaStyle.cream)
    }
}
