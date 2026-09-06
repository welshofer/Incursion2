import Foundation

/// A large battlefield with three crossings and connected routes through each bank.
enum TankArenaRiverValleyMap {
    static let width = 64
    static let height = 64
    static let name = "River Valley"

    static func generate() -> TankArenaMapGenerator.GeneratedMap {
        var terrain = Array(repeating: TankArenaTileType.groundC, count: width * height)
        func paint(_ x: Int, _ y: Int, _ type: TankArenaTileType) {
            guard x > 0, y > 0, x < width - 1, y < height - 1 else { return }
            terrain[y * width + x] = type
        }
        func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ type: TankArenaTileType) {
            for row in y..<(y + h) { for col in x..<(x + w) { paint(col, row, type) } }
        }
        func mirrored(_ x: Int, _ y: Int, _ type: TankArenaTileType) {
            paint(x, y, type); paint(width - 1 - x, height - 1 - y, type)
        }
        // Gentle river bends retain broad banks for maneuvering.
        for y in 1..<(height - 1) {
            let center = 31 + Int((sin(Double(y) * .pi / 32) * 2).rounded())
            for x in (center - 1)...(center + 2) { paint(x, y, .water) }
        }
        // Irregular woodland and granite shoulders break up long sightlines.
        for (cx, cy, rx, ry) in [(10, 16, 5, 7), (22, 43, 5, 8), (9, 48, 4, 5), (23, 9, 4, 4)] {
            for y in (cy - ry)...(cy + ry) {
                for x in (cx - rx)...(cx + rx) {
                    let d = pow(Double(x - cx) / Double(rx), 2) + pow(Double(y - cy) / Double(ry), 2)
                    if d < 0.85 + Double((x * 7 + y * 11) % 5) * 0.07 { mirrored(x, y, .forest) }
                }
            }
        }
        for (cx, cy) in [(25, 20), (7, 35), (20, 54)] {
            for dy in -2...2 { for dx in -2...2 where dx * dx + dy * dy <= 5 {
                mirrored(cx + dx, cy + dy, .rock)
            } }
        }
        // Farm fields, hedgerows and broken stone boundaries.
        for (x, y) in [(13, 5), (15, 46)] {
            for dy in 0..<7 { for dx in 0..<9 { mirrored(x + dx, y + dy, .mud) } }
            for dx in 0..<9 where dx != 4 && dx != 5 { mirrored(x + dx, y - 1, .barricade) }
        }
        // Ruined compounds have courtyards and at least two wide openings.
        for (x, y) in [(10, 24), (21, 28), (7, 54)] {
            for dy in 0..<8 { for dx in 0..<8 {
                mirrored(x + dx, y + dy, .groundA)
                if (dx == 0 || dx == 7 || dy == 0 || dy == 7), !(3...5).contains(dx), !(3...5).contains(dy) {
                    mirrored(x + dx, y + dy, .wall)
                }
            } }
        }
        // Four-tile roads connect safe rear routes with three independent bridges.
        for y in [12, 30, 48] {
            for row in y..<(y + 4) { for x in 3..<(width - 3) {
                let index = row * width + x
                paint(x, row, terrain[index] == .water ? .bridge : .road)
            } }
        }
        for x in [4, 27, 36, 56] { rect(x, 3, 3, 58, .road) }
        // Cover near crossings leaves the roadway clear and permits lateral approaches.
        for (x, y) in [(23, 10), (24, 10), (25, 10), (22, 35), (23, 35), (24, 35), (23, 46), (24, 46)] {
            mirrored(x, y, .barricade)
        }
        let spawns = [TankArenaVector2(x: 5.5, y: 5.5), .init(x: 58.5, y: 5.5),
                      .init(x: 5.5, y: 58.5), .init(x: 58.5, y: 58.5)]
        let pickups = [(14, 13), (49, 13), (14, 50), (49, 50), (27, 23), (36, 40),
                       (14, 28), (49, 35), (27, 40), (36, 23), (5, 32), (58, 31)]
        let pillboxes = [(25, 16), (38, 47), (25, 34), (38, 29), (25, 52), (38, 11)]
        for point in spawns { rect(Int(point.x) - 2, Int(point.y) - 2, 5, 5, .groundA) }
        for (x, y) in pickups + pillboxes { rect(x - 1, y - 1, 3, 3, .groundA) }
        for y in 0..<height { for x in 0..<width where x == 0 || y == 0 || x == width - 1 || y == height - 1 {
            terrain[y * width + x] = .rock
        } }
        return .init(terrain: terrain, width: width, height: height, spawnPoints: spawns,
                     pickupSpawnPoints: pickups.map { .init(x: Double($0.0) + 0.5, y: Double($0.1) + 0.5) },
                     pillboxSpawnPoints: pillboxes.map { .init(x: Double($0.0) + 0.5, y: Double($0.1) + 0.5) })
    }
}

extension TankArenaV1Config {
    static var battlefield: TankArenaV1Config {
        var config = arcade
        config.rules.timeLimitSeconds = 12 * 60
        config.physics.visionRange = 10
        config.pickups.spawnPointCount = 12
        config.pickups.maxActivePickups = 12
        config.pillbox.count = 6
        return config
    }
}
