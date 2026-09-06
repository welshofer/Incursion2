import Foundation

enum TankPlayerColor: String, CaseIterable, Codable, Equatable, Sendable {
    case A
    case B
    case C
    case D
}

struct TankVisualLoadout: Codable, Equatable, Sendable {
    var playerColor: TankPlayerColor
    var hull: TankAssetManifest.AssetFile
    var weaponBase: TankAssetManifest.AssetFile
    var weaponFireA: TankAssetManifest.AssetFile?
    var weaponFireB: TankAssetManifest.AssetFile?
    var trackA: TankAssetManifest.AssetFile?
    var trackB: TankAssetManifest.AssetFile?
}

struct TankArenaArchetypeCatalog: Codable, Equatable, Sendable {
    var byClass: [TankClass: [TankPlayerColor: TankVisualLoadout]]

    func loadout(for tankClass: TankClass, color: TankPlayerColor) -> TankVisualLoadout? {
        byClass[tankClass]?[color]
    }
}

enum TankArenaArchetypeError: Error, LocalizedError, Sendable {
    case missingRecommendedTankPack(String)
    case missingColorAssets(TankPlayerColor)
    case missingClassLoadout(TankClass)

    var errorDescription: String? {
        switch self {
        case let .missingRecommendedTankPack(name):
            return "Could not find recommended tank pack '\(name)' in manifest."
        case let .missingColorAssets(color):
            return "Missing hull/weapon assets for color \(color.rawValue)."
        case let .missingClassLoadout(tankClass):
            return "Could not build a full loadout for class \(tankClass.rawValue)."
        }
    }
}

enum TankArenaArchetypeBuilder {
    static func buildV1Catalog(from manifest: TankAssetManifest) throws -> TankArenaArchetypeCatalog {
        guard let pack = manifest.recommendedTankPack else {
            throw TankArenaArchetypeError.missingRecommendedTankPack(manifest.recommendedV1Packs.tanks)
        }

        let classHullIndex: [TankClass: Int] = [
            .light: 0,
            .medium: 3,
            .heavy: 7,
        ]
        let classWeaponIndex: [TankClass: Int] = [
            .light: 1,
            .medium: 4,
            .heavy: 7,
        ]
        let classTrackID: [TankClass: Int] = [
            .light: 1,
            .medium: 2,
            .heavy: 4,
        ]

        let trackSets = indexTrackSets(pack.tracks)
        var byClass: [TankClass: [TankPlayerColor: TankVisualLoadout]] = [:]

        for tankClass in TankClass.allCases {
            var perColor: [TankPlayerColor: TankVisualLoadout] = [:]

            for color in TankPlayerColor.allCases {
                guard
                    let hulls = pack.hullsByColor[color.rawValue],
                    let weapons = pack.weaponsByColor[color.rawValue]
                else {
                    throw TankArenaArchetypeError.missingColorAssets(color)
                }

                let sortedHulls = hulls.sorted { $0.name < $1.name }
                let sortedBaseWeapons = weapons.base.sorted { $0.name < $1.name }
                let sortedFireA = weapons.fireA.sorted { $0.name < $1.name }
                let sortedFireB = weapons.fireB.sorted { $0.name < $1.name }

                guard
                    let hullIndex = classHullIndex[tankClass],
                    let weaponIndex = classWeaponIndex[tankClass],
                    !sortedHulls.isEmpty,
                    !sortedBaseWeapons.isEmpty
                else {
                    throw TankArenaArchetypeError.missingClassLoadout(tankClass)
                }

                let hull = sortedHulls[min(hullIndex, sortedHulls.count - 1)]
                let weaponBase = sortedBaseWeapons[min(weaponIndex, sortedBaseWeapons.count - 1)]
                let weaponFireA = sortedFireA.isEmpty ? nil : sortedFireA[min(weaponIndex, sortedFireA.count - 1)]
                let weaponFireB = sortedFireB.isEmpty ? nil : sortedFireB[min(weaponIndex, sortedFireB.count - 1)]

                let trackSetID = classTrackID[tankClass] ?? 1
                let trackPair = trackSets[trackSetID]

                perColor[color] = TankVisualLoadout(
                    playerColor: color,
                    hull: hull,
                    weaponBase: weaponBase,
                    weaponFireA: weaponFireA,
                    weaponFireB: weaponFireB,
                    trackA: trackPair?.a,
                    trackB: trackPair?.b
                )
            }

            byClass[tankClass] = perColor
        }

        return TankArenaArchetypeCatalog(byClass: byClass)
    }

    private struct TrackPair {
        var a: TankAssetManifest.AssetFile?
        var b: TankAssetManifest.AssetFile?
    }

    private static func indexTrackSets(_ tracks: [TankAssetManifest.AssetFile]) -> [Int: TrackPair] {
        var pairs: [Int: TrackPair] = [:]
        for track in tracks {
            let stem = (track.name as NSString).deletingPathExtension
            let components = stem.split(separator: "_")
            guard components.count >= 3, components[0] == "Track", let index = Int(components[1]) else {
                continue
            }

            var pair = pairs[index] ?? TrackPair(a: nil, b: nil)
            let variant = String(components[2]).uppercased()
            if variant == "A" {
                pair.a = track
            } else if variant == "B" {
                pair.b = track
            }
            pairs[index] = pair
        }
        return pairs
    }
}

