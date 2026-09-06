import AppKit
import GameKit

/// Keeps Apple's invite UI and accepted-invitation listener alive for the game window.
@MainActor
final class TankArenaMatchmaker: NSObject, GKMatchmakerViewControllerDelegate, GKLocalPlayerListener {
    private weak var lobby: TankArenaLobbyState?
    private var controller: GKMatchmakerViewController?

    init(lobby: TankArenaLobbyState) { self.lobby = lobby }

    func invite() {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 4
        request.defaultNumberOfPlayers = 2
        // Keep incompatible pre-revival clients out of this matchmaking pool.
        request.playerGroup = 3
        present(GKMatchmakerViewController(matchRequest: request))
    }
    func accept(_ invite: GKInvite) { present(GKMatchmakerViewController(invite: invite)) }
    private func present(_ viewController: GKMatchmakerViewController?) {
        guard let viewController, let window = NSApp.keyWindow ?? NSApp.mainWindow else {
            lobby?.matchmakingFailed("Game Center could not open invitations. Try signing in again.")
            return
        }
        controller = viewController
        viewController.matchmakerDelegate = self
        let dialog = GKDialogController.shared()
        dialog.parentWindow = window
        if !dialog.present(viewController) {
            controller = nil
            lobby?.matchmakingFailed("Game Center could not display invitations.")
        }
    }
    func dismiss() {
        if controller != nil { GKDialogController.shared().dismiss(self) }
        controller = nil
    }
    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        Task { @MainActor [weak self] in
            self?.dismiss()
            self?.lobby?.matchmakingFailed(nil)
        }
    }
    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.dismiss()
            self?.lobby?.matchmakingFailed(error.localizedDescription)
        }
    }
    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        let transfer = GameKitDelegateTransfer(value: match)
        Task { @MainActor [weak self] in
            self?.dismiss()
            self?.lobby?.connect(transfer.value)
        }
    }
    nonisolated func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        let transfer = GameKitDelegateTransfer(value: invite)
        Task { @MainActor [weak self] in self?.lobby?.acceptInvitation(transfer.value) }
    }
}

// GameKit supplies these legacy Objective-C objects on its delegate queue. The callback
// hands them off once and never accesses them again; all application access is on MainActor.
// Remove this narrow bridge when GameKit annotates these delegate values as Sendable.
private struct GameKitDelegateTransfer<Value>: @unchecked Sendable {
    let value: Value
}
