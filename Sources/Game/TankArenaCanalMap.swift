import Foundation

/// A compact, symmetric arena with two crossings and several routes through cover.
enum TankArenaCanalMap {
    static let width = 32
    static let height = 24
    static let name = "Canal Crossing"

    static func generate() -> TankArenaMapGenerator.GeneratedMap {
        var terrain = Array(repeating: TankArenaTileType.groundA, count: width * height)
        func paint(_ x: Int, _ y: Int, _ tile: TankArenaTileType) {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            terrain[y * width + x] = tile
        }
        for y in 0..<height {
            for x in 0..<width {
                if x == 0 || y == 0 || x == width - 1 || y == height - 1 {
                    paint(x, y, .wall)
                } else if x < 3 || x > width - 4 || y < 3 || y > height - 4 {
                    paint(x, y, .groundC)
                } else {
                    paint(x, y, (x * 17 + y * 7) % 5 == 0 ? .groundB : .groundA)
                }
                if (x == 15 || x == 16), y > 0, y < height - 1 {
                    paint(x, y, .water)
                }
            }
        }
        for y in [6, 7, 8, 15, 16, 17] {
            for x in 3..<(width - 3) {
                paint(x, y, (x == 15 || x == 16) ? .bridge : .road)
            }
        }
        // Cover is mirrored; every pocket has at least two exits.
        let cover = [(8, 4), (9, 4), (10, 4), (7, 11), (8, 11), (8, 12),
                     (12, 19), (13, 19), (5, 18), (5, 19)]
        for (x, y) in cover {
            paint(x, y, .wall)
            paint(width - 1 - x, height - 1 - y, .wall)
        }
        for (x, y) in [(11, 10), (12, 10), (19, 13), (20, 13)] {
            paint(x, y, .mud)
        }
        func mirrored(_ x: Int, _ y: Int, _ tile: TankArenaTileType) {
            paint(x, y, tile)
            paint(width - 1 - x, height - 1 - y, tile)
        }
        // Low masonry provides hard cover, with flanking routes around each position.
        for (x, y) in [(5, 9), (6, 9), (11, 13), (12, 13), (12, 14), (10, 21)] {
            mirrored(x, y, .barricade)
        }
        // Thick foliage obscures sight but lets tanks and shells pass through it.
        for (x, y) in [(4, 12), (5, 12), (4, 13), (5, 13), (10, 10), (11, 10),
                       (10, 11), (11, 11), (8, 19), (9, 19), (8, 20), (9, 20),
                       (7, 4), (7, 5), (8, 5), (9, 5)] {
            mirrored(x, y, .forest)
        }
        // Granite outcrops cannot be driven through or destroyed.
        for (x, y) in [(11, 3), (12, 3), (12, 4), (3, 16), (4, 16), (13, 10)] {
            mirrored(x, y, .rock)
        }
        let spawns = [TankArenaVector2(x: 4.5, y: 4.5),
                      TankArenaVector2(x: 27.5, y: 4.5),
                      TankArenaVector2(x: 4.5, y: 19.5),
                      TankArenaVector2(x: 27.5, y: 19.5)]
        let pickups = [(10.5, 7.5), (21.5, 16.5), (10.5, 16.5),
                       (21.5, 7.5), (13.5, 12.5), (18.5, 11.5)]
        return .init(terrain: terrain, width: width, height: height, spawnPoints: spawns,
                     pickupSpawnPoints: pickups.map { .init(x: $0.0, y: $0.1) },
                     pillboxSpawnPoints: [.init(x: 7.5, y: 15.5), .init(x: 24.5, y: 8.5)])
    }
}

extension TankArenaV1Config {
    static var arcade: TankArenaV1Config {
        var config = v1
        config.rules.killTarget = 10
        config.rules.timeLimitSeconds = 240
        config.rules.spawnInvulnerabilitySeconds = 2
        config.physics.visionRange = 16
        config.pickups.spawnPointCount = 6
        config.pillbox.count = 2
        for tankClass in TankClass.allCases {
            guard var tuning = config.classTuning[tankClass] else { continue }
            tuning.reloadSeconds = tankClass == .light ? 5.0 : (tankClass == .medium ? 7.5 : 10.0)
            tuning.projectileSpeedTilesPerSecond *= 1.6
            switch tankClass {
            case .light:
                tuning.moveSpeedTilesPerSecond = 2.15
                tuning.accelerationTilesPerSecondSquared = 0.40
                tuning.decelerationTilesPerSecondSquared = 1.25
                tuning.turnRateDegreesPerSecond = 45
            case .medium:
                tuning.moveSpeedTilesPerSecond = 1.65
                tuning.accelerationTilesPerSecondSquared = 0.28
                tuning.decelerationTilesPerSecondSquared = 1.0
                tuning.turnRateDegreesPerSecond = 36
            case .heavy:
                tuning.moveSpeedTilesPerSecond = 1.25
                tuning.accelerationTilesPerSecondSquared = 0.20
                tuning.decelerationTilesPerSecondSquared = 0.8
                tuning.turnRateDegreesPerSecond = 30
            }
            config.classTuning[tankClass] = tuning
        }
        return config
    }
}
