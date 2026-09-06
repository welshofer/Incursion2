import Foundation

struct TankAssetManifest: Codable, Equatable, Sendable {
    struct Size: Codable, Equatable, Sendable {
        var w: Int
        var h: Int
    }

    struct AssetFile: Codable, Equatable, Sendable {
        var path: String
        var name: String
        var size: Size?
    }

    struct SpriteSequence: Codable, Equatable, Sendable {
        var name: String
        var frames: Int
    }

    struct WeaponGroup: Codable, Equatable, Sendable {
        var base: [AssetFile]
        var fireA: [AssetFile]
        var fireB: [AssetFile]
        var atlas256: [AssetFile]
    }

    struct TankEffects: Codable, Equatable, Sendable {
        var projectiles: [AssetFile]
        var explosionFrames: [AssetFile]
        var muzzleFlashFrames: [AssetFile]
        var flameFrames: [AssetFile]
        var smokeFrames: [AssetFile]
        var misc: [AssetFile]
        var spriteFrames: [AssetFile]
    }

    struct TankPack: Codable, Equatable, Sendable {
        var name: String
        var hullsByColor: [String: [AssetFile]]
        var weaponsByColor: [String: WeaponGroup]
        var tracks: [AssetFile]
        var effects: TankEffects
        var spriteSequences: [SpriteSequence]
    }

    struct BombGroup: Codable, Equatable, Sendable {
        var stills: [AssetFile]
        var sprites: [AssetFile]
        var spriteSequences: [SpriteSequence]
    }

    struct ObjectsPack: Codable, Equatable, Sendable {
        var name: String
        var bonusItems: [AssetFile]
        var decorItems: [AssetFile]
        var bombs: BombGroup
    }

    struct TilePack: Codable, Equatable, Sendable {
        var name: String
        var categories: [String: [AssetFile]]
    }

    struct UISizeSummary: Codable, Equatable, Sendable {
        var size: String
        var count: Int
    }

    struct UIGroup: Codable, Equatable, Sendable {
        var count: Int
        var sizes: [UISizeSummary]
        var files: [AssetFile]
    }

    struct UIPack: Codable, Equatable, Sendable {
        var name: String
        var groups: [String: UIGroup]
    }

    struct IconPack: Codable, Equatable, Sendable {
        var name: String
        var files: [AssetFile]
    }

    struct RecommendedPacks: Codable, Equatable, Sendable {
        var tanks: String
        var tiles: String
        var objects: String
        var ui: String
    }

    struct PackBundle: Codable, Equatable, Sendable {
        var tanks: [TankPack]
        var tiles: [TilePack]
        var objects: ObjectsPack?
        var ui: UIPack?
        var icons: IconPack?
    }

    struct Stats: Codable, Equatable, Sendable {
        var allPngFilesInSource: Int
        var tankPackCount: Int
        var tilePackCount: Int
    }

    var schemaVersion: Int
    var generatedAt: String
    var sourceRoot: String
    var recommendedV1Packs: RecommendedPacks
    var packs: PackBundle
    var warnings: [String]
    var stats: Stats
}

extension TankAssetManifest {
    var recommendedTankPack: TankPack? {
        packs.tanks.first { $0.name == recommendedV1Packs.tanks }
    }

    var recommendedTilePack: TilePack? {
        packs.tiles.first { $0.name == recommendedV1Packs.tiles }
    }
}

enum TankAssetManifestLoaderError: Error, LocalizedError, Sendable {
    case resourceNotFound(resource: String, subdirectory: String)

    var errorDescription: String? {
        switch self {
        case let .resourceNotFound(resource, subdirectory):
            return "Could not find \(resource).json in bundle subdirectory \(subdirectory)."
        }
    }
}

enum TankAssetManifestLoader {
    static func load(from url: URL) throws -> TankAssetManifest {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(TankAssetManifest.self, from: data)
    }

    static func loadFromBundle(
        resource: String = "tank_arena_manifest",
        subdirectory: String = "TankArena",
        bundle: Bundle = .main
    ) throws -> TankAssetManifest {
        let lookupSubdirectories: [String?] = [subdirectory, "Sprites/TankArena", nil]
        for candidate in lookupSubdirectories {
            if let url = bundle.url(forResource: resource, withExtension: "json", subdirectory: candidate) {
                return try load(from: url)
            }
        }

        throw TankAssetManifestLoaderError.resourceNotFound(resource: resource, subdirectory: subdirectory)
    }
}
