import GameKit
import AppKit

@MainActor @Observable
final class GameCenterManager {
    static let shared = GameCenterManager()

    enum AuthState: Equatable {
        case unknown
        case authenticating
        case authenticated(String) // displayName
        case failed(String) // error description
        case unavailable

        static func == (lhs: AuthState, rhs: AuthState) -> Bool {
            switch (lhs, rhs) {
            case (.unknown, .unknown),
                 (.authenticating, .authenticating),
                 (.unavailable, .unavailable):
                return true
            case let (.authenticated(a), .authenticated(b)):
                return a == b
            case let (.failed(a), .failed(b)):
                return a == b
            default:
                return false
            }
        }
    }

    private(set) var authState: AuthState = .unknown

    let buildCapability = TankArenaBuildCapability.current
    var supportsMultiplayer: Bool { buildCapability.supportsMultiplayer }

    var isAuthenticated: Bool {
        if case .authenticated = authState { return true }
        return false
    }

    var localPlayer: GKLocalPlayer? {
        isAuthenticated ? GKLocalPlayer.local : nil
    }

    private init() {
        if !supportsMultiplayer { authState = .unavailable }
    }

    func authenticate() {
        guard supportsMultiplayer else { authState = .unavailable; return }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            authState = .unavailable
            return
        }

        guard authState == .unknown || authState == .unavailable || {
            if case .failed = authState { return true }
            return false
        }() else { return }

        authState = .authenticating

        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in
                guard let self else { return }

                if let error {
                    self.authState = .failed(error.localizedDescription)
                    return
                }

                if let viewController {
                    guard let presenter = (NSApp.keyWindow ?? NSApp.mainWindow)?.contentViewController else {
                        self.authState = .failed("Open the game window and try signing in again.")
                        return
                    }
                    presenter.presentAsSheet(viewController)
                    return
                }

                if GKLocalPlayer.local.isAuthenticated {
                    self.authState = .authenticated(GKLocalPlayer.local.displayName)
                } else {
                    self.authState = .unavailable
                }
            }
        }
    }
}
