import XCTest
import CryptoKit
@testable import Incursion2

final class TankArenaControlPreferencesTests: XCTestCase {
    func testReloadResetMalformedAndStalePresentation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = directory.appendingPathComponent("settings.cfg")
        let presentation = URL(fileURLWithPath: settings.path + ".controls.json")
        XCTAssertEqual(TankArenaControlPreferences.load(settingsURL: settings), .unavailable)
        let config = Data("saved Godot config".utf8)
        try config.write(to: settings)
        let hash = SHA256.hash(data: config).map { String(format: "%02x", $0) }.joined()
        var titles = Dictionary(uniqueKeysWithValues: ["drive_forward", "drive_back", "turn_left", "turn_right", "turret_left", "turret_right", "fire", "ability", "mine", "tactical_map", "inspect"].map { ($0, "X") })
        func write(_ key: String, mouse: Bool) throws {
            titles["ability"] = key
            try JSONSerialization.data(withJSONObject: ["version": 1, "titles": titles, "mouseAim": mouse, "settingsSHA256": hash]).write(to: presentation, options: .atomic)
        }
        try write("R", mouse: false)
        let rebound = TankArenaControlPreferences.load(settingsURL: settings)
        XCTAssertEqual(rebound.abilityKey, "R")
        XCTAssertTrue(rebound.footer.contains("R  ABILITY"))
        XCTAssertTrue(rebound.footer.contains("X X  AIM"))
        try write("E", mouse: true)
        let reset = TankArenaControlPreferences.load(settingsURL: settings)
        XCTAssertEqual(reset.abilityKey, "E")
        XCTAssertTrue(reset.footer.contains("MOUSE  AIM"))
        try write("\n", mouse: true)
        XCTAssertEqual(TankArenaControlPreferences.load(settingsURL: settings), .unavailable)
        try write("R", mouse: false)
        try Data("new config".utf8).write(to: settings)
        XCTAssertEqual(TankArenaControlPreferences.load(settingsURL: settings), .unavailable)
        try Data("broken json".utf8).write(to: presentation)
        XCTAssertEqual(TankArenaControlPreferences.load(settingsURL: settings), .unavailable)
    }
}
