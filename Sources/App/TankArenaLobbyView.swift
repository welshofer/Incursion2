import SwiftUI

struct TankArenaLobbyView: View {
    @Bindable var lobby: TankArenaLobbyState
    let gameCenterManager: GameCenterManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var controls = TankArenaControlPreferences.load()

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 850
            ZStack {
                CrossingBackdrop()
                LinearGradient(stops: [
                    .init(color: ArenaStyle.ink.opacity(0.97), location: 0),
                    .init(color: ArenaStyle.ink.opacity(0.82), location: 0.36),
                    .init(color: ArenaStyle.ink.opacity(0.12), location: 0.74)
                ], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [ArenaStyle.ink.opacity(0.48), .clear, ArenaStyle.ink.opacity(0.7)],
                               startPoint: .top, endPoint: .bottom)
                // Keep every launch action available even when Game Center
                // diagnostics or a long results list need more vertical space.
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Label("INCURSION  2", systemImage: "scope")
                                .tracking(2).foregroundStyle(ArenaStyle.gold)
                            Spacer()
                            authStatus
                        }.font(ArenaStyle.label())
                        Spacer(minLength: compact ? 12 : 20)
                        content(compact: compact)
                        Spacer(minLength: compact ? 12 : 20)
                        HStack {
                            Text(controls.footer)
                            Spacer()
                            Text("THE CROSSING")
                        }.font(ArenaStyle.label(10)).tracking(0.8).foregroundStyle(.white.opacity(0.65))
                    }
                    .padding(.horizontal, 36)
                    .padding(.vertical, compact ? 20 : 36)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }.foregroundStyle(ArenaStyle.cream)
        .onAppear { controls = TankArenaControlPreferences.load() }
        .onChange(of: lobby.phase) { controls = TankArenaControlPreferences.load() }
        .onChange(of: scenePhase) { if scenePhase == .active { controls = TankArenaControlPreferences.load() } }
    }

    @ViewBuilder private func content(compact: Bool) -> some View {
        switch lobby.phase {
        case .idle: launchpad(compact: compact)
        case .matchmaking, .starting:
            VStack(alignment: .leading, spacing: 20) {
                Text("ASSEMBLING THE SQUAD").font(ArenaStyle.heading(48))
                ProgressView().controlSize(.small)
                Text("Choose your friends in Game Center. Open slots become bots.")
                errorMessage
                Button("CANCEL") { lobby.cancelMatchmaking() }.buttonStyle(ArenaButtonStyle())
            }
        case .inLobby: squadLobby
        case .postMatch: results
        case .inMatch: EmptyView()
        }
    }

    private func launchpad(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 14 : 21) {
            VStack(alignment: .leading, spacing: 0) {
                Text("THE CROSSING").font(ArenaStyle.heading(compact ? 50 : 64)).tracking(-2)
                Text("Capture turrets. Collect power-ups. Mine the approaches.")
                    .font(ArenaStyle.label(14)).foregroundStyle(ArenaStyle.cream.opacity(0.85))
            }
            mapSelector
            battleLengthSelector
            classSelector
            HStack(spacing: 10) {
                Button { lobby.startSoloMatch() } label: {
                    Label("PLAY SOLO", systemImage: "scope")
                }.buttonStyle(ArenaButtonStyle(prominent: true)).keyboardShortcut(.return, modifiers: [])
                Button("PLAY WITH FRIENDS") { lobby.inviteFriends() }
                    .buttonStyle(ArenaButtonStyle()).disabled(!gameCenterManager.supportsMultiplayer)
                Button("FREE DRIVE") { lobby.startCrossing() }
                    .buttonStyle(ArenaButtonStyle())
                    .help("Drive the selected tank. Press Esc to start a skirmish or change tanks from the menu.")
                Button("TRAINING") { lobby.startTraining() }.buttonStyle(ArenaButtonStyle())
            }
            errorMessage
        }
    }

    private func selectionButton(_ text: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(ArenaStyle.label(13))
                .foregroundStyle(active ? ArenaStyle.ink : ArenaStyle.cream)
                .frame(maxWidth: .infinity, minHeight: 33)
                .background(active ? ArenaStyle.gold : ArenaStyle.ink.opacity(0.8), in: RoundedRectangle(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(.white.opacity(active ? 0 : 0.2)))
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }

    private var mapSelector: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(TankArenaMapSelection.battlefields, id: \.self) { map in
                    selectionButton(map.title.uppercased(), active: lobby.selectedMap == map) { lobby.selectMap(map) }
                }
            }.disabled(lobby.networkSession != nil && !lobby.isHost)
            Text(lobby.selectedMap.detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }.frame(width: 544, alignment: .leading)
    }

    private var battleLengthSelector: some View {
        HStack(spacing: 6) {
            ForEach(TankArenaBattleLength.allCases, id: \.self) { length in
                selectionButton(length.title, active: lobby.selectedBattleLength == length) { lobby.selectBattleLength(length) }
            }
        }.frame(width: 544).disabled(lobby.networkSession != nil && !lobby.isHost)
    }

    private var classSelector: some View {
        HStack(spacing: 8) {
            ForEach(TankClass.allCases, id: \.self) { tankClass in classCard(tankClass) }
        }
    }

    private func classCard(_ tankClass: TankClass) -> some View {
        let selected = lobby.selectedClass == tankClass
        let seconds = Incursion2Battlefield.config.classTuning[tankClass]?.reloadSeconds ?? 0
        return Button { lobby.selectClass(tankClass) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(tankClass.rawValue.uppercased()).tracking(1.5)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? ArenaStyle.gold : .white.opacity(0.25))
                }.font(ArenaStyle.label(10))
                Image(nsImage: TankArenaClassPortraits.image(tankClass))
                    .resizable().scaledToFit().frame(height: 94).frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text(tankClass.arcadeName).font(ArenaStyle.heading(16)).tracking(0.5)
                Text(String(format: "%g s reload", seconds)).font(ArenaStyle.label(12))
                    .foregroundStyle(.white.opacity(0.74))
                Text(tankClass.abilityName).font(ArenaStyle.label(11)).tracking(1.5)
                    .foregroundStyle(ArenaStyle.gold).padding(.top, 2)
            }
            .padding(12).frame(width: 176)
            .background(ArenaStyle.ink.opacity(selected ? 0.96 : 0.84), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(selected ? ArenaStyle.gold : .white.opacity(0.16), lineWidth: selected ? 1.5 : 1))
        }.buttonStyle(.plain)
            .accessibilityLabel("\(tankClass.arcadeName), \(tankClass.rawValue) tank, cannon reloads in \(seconds, specifier: "%g") seconds, \(tankClass.abilityName) ability")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var squadLobby: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("SQUAD LOBBY").font(ArenaStyle.heading(44))
            Text("\(lobby.lobbyPlayers.count) friends connected · Empty slots are filled by bots")
                .foregroundStyle(.white.opacity(0.7))
            HStack(spacing: 12) {
                ForEach(lobby.lobbyPlayers, id: \.gamePlayerID) { player in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(player.displayName).font(ArenaStyle.heading(17)).lineLimit(1)
                        Text(player.selectedClass.arcadeName).font(ArenaStyle.label())
                        Label(player.isReady ? "READY" : "CHOOSING", systemImage: player.isReady ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(player.isReady ? .green : .secondary)
                    }.padding(16).frame(width: 170, alignment: .leading).background(ArenaStyle.ink.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            mapSelector
            battleLengthSelector
            classSelector
            HStack {
                Button(lobby.isReady ? "UNREADY" : "I'M READY") { lobby.toggleReady() }
                    .buttonStyle(ArenaButtonStyle(prominent: !lobby.isReady))
                if lobby.isHost {
                    Button("START MATCH") { lobby.startMatch() }.buttonStyle(ArenaButtonStyle(prominent: true))
                        .disabled(!lobby.canStartMatch).opacity(lobby.canStartMatch ? 1 : 0.4)
                }
                Button("LEAVE") { lobby.leaveMatch() }.buttonStyle(ArenaButtonStyle())
            }
            if let reason = lobby.startMatchDisabledReason { Text(reason).font(.caption).foregroundStyle(.secondary) }
            errorMessage
        }
    }
    private var results: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(lobby.matchWinnerPlayerIndex == lobby.matchLocalPlayerIndex ? "VICTORY" : "ROUND COMPLETE")
                .font(ArenaStyle.heading(48))
            Text(lobby.postMatchHeader).foregroundStyle(ArenaStyle.gold)
            VStack(spacing: 0) {
                HStack {
                    Text("COMMANDER"); Spacer()
                    Text("KILLS").frame(width: 60)
                    Text("DEATHS").frame(width: 70)
                    Text("DEFENSES").frame(width: 86)
                }
                    .font(ArenaStyle.label(10)).foregroundStyle(.secondary).padding(14)
                ForEach(rankedPlayers, id: \.self) { index in
                    HStack {
                        Circle().fill(ArenaStyle.player(index)).frame(width: 8, height: 8)
                        Text(playerName(index)).font(ArenaStyle.heading(16))
                        Spacer()
                        Text("\(lobby.matchPlayerStats[index]?.kills ?? 0)").frame(width: 60)
                        Text("\(lobby.matchPlayerStats[index]?.deaths ?? 0)").frame(width: 70)
                        Text("\(lobby.matchPlayerStats[index]?.defenses ?? 0)").frame(width: 86)
                    }.padding(14).background(index == lobby.matchWinnerPlayerIndex ? ArenaStyle.gold.opacity(0.1) : .clear)
                }
            }.frame(width: 550).background(ArenaStyle.ink.opacity(0.93), in: RoundedRectangle(cornerRadius: 9))
            Text("Rematch to switch starting positions. Turret defenses earn separate credit.")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                if lobby.networkSession == nil {
                    Button("PLAY AGAIN") { lobby.startSoloMatch() }.buttonStyle(ArenaButtonStyle(prominent: true))
                } else if lobby.isHost {
                    Button("REMATCH") { lobby.startMatch() }.buttonStyle(ArenaButtonStyle(prominent: true)).disabled(!lobby.canStartMatch)
                } else { Text("Waiting for the host to start a rematch.").font(.callout) }
                Button("MAIN MENU") { lobby.leaveMatch() }.buttonStyle(ArenaButtonStyle())
            }
            errorMessage
        }
    }
    private var rankedPlayers: [Int] {
        lobby.matchPlayerStats.keys.sorted {
            let a = lobby.matchPlayerStats[$0]!, b = lobby.matchPlayerStats[$1]!
            if a.kills != b.kills { return a.kills > b.kills }
            if a.deaths != b.deaths { return a.deaths < b.deaths }
            return $0 < $1
        }
    }
    private func playerName(_ index: Int) -> String {
        if index == lobby.matchLocalPlayerIndex { return "YOU" }
        return lobby.lobbyPlayers.first { $0.playerIndex == index }?.displayName ?? "BOT \(index)"
    }
    @ViewBuilder private var errorMessage: some View {
        if let network = lobby.networkSession, let notice = network.transportNotice {
            HStack {
                Text(notice).font(.callout).foregroundStyle(ArenaStyle.gold)
                if network.controlSendFailed { Button("RETRY SEND") { network.controlDelivery.retryFailed() }.buttonStyle(ArenaButtonStyle()) }
            }
        }
        if let issue = lobby.compatibilityIssue { Text(issue).font(.callout).foregroundStyle(ArenaStyle.gold).frame(maxWidth: 620, alignment: .leading) }
        if let error = lobby.errorMessage { Text(error).font(.callout).foregroundStyle(ArenaStyle.gold).frame(maxWidth: 620, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
    }
    @ViewBuilder private var authStatus: some View {
        switch gameCenterManager.authState {
        case .authenticated(let name):
            Label(name.uppercased(), systemImage: "person.crop.circle.badge.checkmark")
        case .authenticating:
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("SIGNING IN TO GAME CENTER…") }
        case .failed(let message):
            VStack(alignment: .trailing, spacing: 5) {
                Text(message).font(.caption).lineLimit(3).frame(maxWidth: 300, alignment: .trailing)
                Button("RETRY SIGN IN") { gameCenterManager.authenticate() }.buttonStyle(.plain)
            }
        case .unavailable:
            VStack(alignment: .trailing, spacing: 5) {
                Text(gameCenterManager.supportsMultiplayer ? "Game Center is unavailable. Solo play is ready." : gameCenterManager.buildCapability.label).font(.caption)
                if !gameCenterManager.supportsMultiplayer {
                    Text(gameCenterManager.buildCapability.detail).font(.caption).frame(maxWidth: 300, alignment: .trailing)
                }
                if gameCenterManager.supportsMultiplayer { Button("TRY GAME CENTER AGAIN") { gameCenterManager.authenticate() }.buttonStyle(.plain) }
            }
        case .unknown:
            Button { gameCenterManager.authenticate() } label: {
                Label("GAME CENTER · SIGN IN", systemImage: "person.crop.circle")
            }.buttonStyle(.plain).help("Sign in to invite friends. Solo play is always available.")
        }
    }
}
