import Foundation
import CryptoKit

enum TankArenaBattleLength: String, CaseIterable, Codable, Sendable {
    case short, strategic
    var title: String { self == .short ? "Short · 10 kills / 12 min" : "Strategic · 50 kills / 30 min" }
    var killTarget: Int { self == .short ? 10 : 50 }
    var timeLimitSeconds: Int { self == .short ? 12 * 60 : 30 * 60 }
}

enum TankArenaMapSelection: String, CaseIterable, Codable, Sendable {
    case riverValley = "river_valley"
    case canyonPass = "canyon_pass"
    case trainingGround = "training_ground"

    static let battlefields: [Self] = [.riverValley, .canyonPass]
    var isTraining: Bool { self == .trainingGround }
    var title: String {
        switch self {
        case .riverValley: "River Valley"
        case .canyonPass: "Canyon Pass"
        case .trainingGround: "Training Ground"
        }
    }
    var detail: String {
        switch self {
        case .riverValley: "Three river crossings, ruined compounds and concealed woodland routes."
        case .canyonPass: "A granite ridge splits the battlefield. Flank through the outer passes or contest the exposed center."
        case .trainingGround: "Learn driving, aiming, reloads, mines, capture and blind fire at your own pace."
        }
    }

    var config: TankArenaV1Config { config(battleLength: .short) }

    func config(battleLength: TankArenaBattleLength) -> TankArenaV1Config {
        var value = Incursion2Battlefield.config
        value.rules.killTarget = battleLength.killTarget
        value.rules.timeLimitSeconds = battleLength.timeLimitSeconds
        if isTraining {
            value.rules.killTarget = 100_000; value.rules.timeLimitSeconds = 86_400
            value.rules.spawnInvulnerabilitySeconds = 0
            value.pillbox.count = 1; value.pillbox.maxHealth = 35
            value.bots.fillOpenSlots = false
        } else {
            value.rules.turretDefenseSeconds = 30
            // Hits are resolved on the tile edge, up to √0.5 from its center.
            value.physics.projectileWallSplashRadiusTiles = 0.76
            value.physics.destructibleWallMaxHealth = 22
            value.pickups.spawnPointCount = 12
        }
        return value
    }

    func makeMap(swapApproaches: Bool = false) throws -> TankArenaMapGenerator.GeneratedMap {
        if isTraining { return try sourceMap() }
        var map = try Crossing.read().battlefield(for: self == .riverValley ? .river : .canyon)
        if swapApproaches { map.swapApproaches() }
        return map
    }

    // Crossing adds the bridge approaches, buildings, objectives and vehicle headings.
    func sourceMap() throws -> TankArenaMapGenerator.GeneratedMap {
        if self == .riverValley { return Incursion2Battlefield.generate() }
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("GodotGame/maps/\(rawValue).json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let map = try JSONDecoder().decode(MapFile.self, from: Data(contentsOf: url))
        guard map.width == 64, map.height == 64, map.terrain.count == 4096, map.spawnPoints.count == 4 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for point in map.spawnPoints + map.pickupSpawnPoints + map.pillboxSpawnPoints {
            guard point.x.isFinite, point.y.isFinite, point.x >= 1, point.y >= 1, point.x < 63, point.y < 63,
                  map.terrain[Int(point.y) * 64 + Int(point.x)].isPassable else { throw CocoaError(.fileReadCorruptFile) }
        }
        return .init(terrain: map.terrain, width: map.width, height: map.height, spawnPoints: map.spawnPoints,
                     pickupSpawnPoints: map.pickupSpawnPoints, pillboxSpawnPoints: map.pillboxSpawnPoints)
    }

    private struct MapFile: Decodable {
        var width: Int; var height: Int; var terrain: [TankArenaTileType]
        var spawnPoints: [TankArenaVector2]; var pickupSpawnPoints: [TankArenaVector2]; var pillboxSpawnPoints: [TankArenaVector2]
    }

    var fingerprint: String {
        guard let map = try? makeMap() else { return "unavailable" }
        let layout = map.terrain.map(\.rawValue).joined(separator: ",") + "|" +
            (map.spawnPoints + map.pickupSpawnPoints + map.pillboxSpawnPoints).map { "\($0.x),\($0.y)" }.joined(separator: ";")
        return SHA256.hash(data: Data(layout.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

struct TankArenaCompatibility: Codable, Equatable, Sendable {
    var build: String
    var rules: String
    var map: TankArenaMapSelection
    var mapHash: String
    var battleLength: TankArenaBattleLength
    var matchRules: TankArenaMatchRules

    static func current(map: TankArenaMapSelection, battleLength: TankArenaBattleLength = .short) -> Self {
        let manifest = Bundle.main.resourceURL?.appendingPathComponent("content-manifest.json")
        let data = manifest.flatMap { try? Data(contentsOf: $0) }
        let fields = data.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        return .init(build: fields["contentHash"] ?? "unavailable", rules: fields["rulesHash"] ?? "unavailable",
                     map: map, mapHash: map.fingerprint, battleLength: battleLength, matchRules: map.config(battleLength: battleLength).rules)
    }

    func accepts(_ other: Self?) -> Bool {
        guard let other, !map.isTraining, build != "unavailable", rules != "unavailable", mapHash != "unavailable" else { return false }
        return self == other
    }
}
