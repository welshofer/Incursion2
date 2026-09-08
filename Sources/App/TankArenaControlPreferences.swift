import Foundation
import CryptoKit

/// Godot owns key validation and keyboard-layout names; native UI consumes its snapshot.
struct TankArenaControlPreferences: Equatable {
    let footer: String
    let abilityKey: String

    static let unavailable = Self(footer: "CONTROLS · SEE FIELD SETTINGS IN THE MATCH MENU", abilityKey: "KEY")
    static var settingsURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Incursion2/Battlefield/settings.cfg")
    }

    private struct Snapshot: Decodable {
        let version: Int
        let titles: [String: String]
        let mouseAim: Bool
        let settingsSHA256: String
    }

    static func load(settingsURL: URL = Self.settingsURL) -> Self {
        let fileManager = FileManager.default
        let presentationURL = URL(fileURLWithPath: settingsURL.path + ".controls.json")
        guard let data = try? Data(contentsOf: presentationURL), data.count <= 16_384,
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data), snapshot.version == 1 else { return .unavailable }
        // Content identity also catches same-second edits, unlike modification time alone.
        if fileManager.fileExists(atPath: settingsURL.path) {
            guard let settings = try? Data(contentsOf: settingsURL),
                  SHA256.hash(data: settings).map({ String(format: "%02x", $0) }).joined() == snapshot.settingsSHA256 else { return .unavailable }
        } else if !snapshot.settingsSHA256.isEmpty { return .unavailable }
        let required = ["drive_forward", "drive_back", "turn_left", "turn_right", "turret_left", "turret_right", "fire", "ability", "mine", "tactical_map", "inspect"]
        guard required.allSatisfy({ action in
            guard let title = snapshot.titles[action] else { return false }
            return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 64 && !title.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        }) else { return .unavailable }
        let keys = snapshot.titles
        func key(_ action: String) -> String { keys[action]! }
        let aim = snapshot.mouseAim ? "MOUSE  AIM" : "\(key("turret_left")) \(key("turret_right"))  AIM"
        return Self(footer: "\(key("drive_forward")) \(key("drive_back"))  DRIVE    \(key("turn_left")) \(key("turn_right"))  TURN    \(aim)    CLICK / \(key("fire"))  FIRE    \(key("ability"))  ABILITY    \(key("mine"))  MINE", abilityKey: key("ability"))
    }
}
