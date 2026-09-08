import AppKit
import GameKit

/// Keeps Apple's invite UI and accepted-invitation listener alive for the game window.
@MainActor
final class TankArenaMatchmaker: NSObject, GKMatchmakerViewControllerDelegate, GKLocalPlayerListener {
    private weak var lobby: TankArenaLobbyState?
    private var controller: GKMatchmakerViewController?
    private var controllerAttempt: UUID?

    init(lobby: TankArenaLobbyState) { self.lobby = lobby }

    func invite(attempt: UUID) {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 4
        request.defaultNumberOfPlayers = 2
        // Keep incompatible pre-revival clients out of this matchmaking pool.
        request.playerGroup = 3
        present(GKMatchmakerViewController(matchRequest: request), attempt: attempt)
    }
    func accept(_ invite: GKInvite, attempt: UUID) { present(GKMatchmakerViewController(invite: invite), attempt: attempt) }
    private func present(_ viewController: GKMatchmakerViewController?, attempt: UUID) {
        guard let viewController, let window = NSApp.keyWindow ?? NSApp.mainWindow else {
            lobby?.matchmakingFailed("Game Center could not open invitations. Try signing in again.", attempt: attempt)
            return
        }
        controller = viewController
        controllerAttempt = attempt
        viewController.matchmakerDelegate = self
        let dialog = GKDialogController.shared()
        dialog.parentWindow = window
        if !dialog.present(viewController) {
            controller = nil
            controllerAttempt = nil
            lobby?.matchmakingFailed("Game Center could not display invitations.", attempt: attempt)
        }
    }
    func dismiss() {
        let hadController = controller != nil
        controller?.matchmakerDelegate = nil
        controller = nil
        controllerAttempt = nil
        if hadController { GKDialogController.shared().dismiss(self) }
    }
    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        let source = GameKitDelegateTransfer(value: viewController)
        Task { @MainActor [weak self] in
            guard let self, controller === source.value, let attempt = controllerAttempt else { return }
            dismiss()
            lobby?.matchmakingFailed(nil, attempt: attempt)
        }
    }
    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        let source = GameKitDelegateTransfer(value: viewController)
        Task { @MainActor [weak self] in
            guard let self, controller === source.value, let attempt = controllerAttempt else { return }
            dismiss()
            lobby?.matchmakingFailed(error.localizedDescription, attempt: attempt)
        }
    }
    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        let transfer = GameKitDelegateTransfer(value: match)
        let source = GameKitDelegateTransfer(value: viewController)
        Task { @MainActor [weak self] in
            guard let self, controller === source.value, let attempt = controllerAttempt else {
                transfer.value.disconnect()
                return
            }
            dismiss()
            lobby?.connect(transfer.value, attempt: attempt)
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
struct GameKitDelegateTransfer<Value>: @unchecked Sendable {
    let value: Value
}
