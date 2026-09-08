import Foundation
import Security

enum TankArenaBuildCapability: Equatable {
    case localTest, directSolo, signedFriends, signedDevelopment

    var supportsMultiplayer: Bool { self == .signedFriends || self == .signedDevelopment }
    var label: String {
        switch self {
        case .localTest: "LOCAL TEST BUILD · SOLO PLAY"
        case .directSolo: "SOLO EDITION"
        case .signedFriends: "FRIENDS BUILD · GAME CENTER"
        case .signedDevelopment: "DEVELOPMENT BUILD · GAME CENTER"
        }
    }
    var detail: String {
        supportsMultiplayer ? "Sign in to Game Center to invite friends." :
            "Solo and training are ready. Use the signed TestFlight friends build for Game Center."
    }
    static func resolve(channel: String?, declaredGameCenter: Bool?, signedGameCenter: Bool) -> Self {
        if channel == "direct" { return .directSolo }
        if channel == "testflight", declaredGameCenter == true, signedGameCenter { return .signedFriends }
        // Xcode development builds do not pass through the distribution packager.
        if channel == nil, declaredGameCenter != false, signedGameCenter { return .signedDevelopment }
        return .localTest
    }
    static var current: Self {
        resolve(channel: Bundle.main.object(forInfoDictionaryKey: "IncursionDistributionChannel") as? String,
                declaredGameCenter: Bundle.main.object(forInfoDictionaryKey: "IncursionGameCenterEnabled") as? Bool,
                signedGameCenter: hasSignedGameCenterEntitlement())
    }
    private static func hasSignedGameCenterEntitlement() -> Bool {
        var runningCode: SecCode?
        var staticCode: SecStaticCode?
        var information: CFDictionary?
        guard SecCodeCopySelf([], &runningCode) == errSecSuccess, let runningCode,
              SecCodeCopyStaticCode(runningCode, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let dictionary = information as? [String: Any],
              let entitlements = dictionary[kSecCodeInfoEntitlementsDict as String] as? [String: Any] else { return false }
        return entitlements["com.apple.developer.game-center"] as? Bool == true
    }
}
