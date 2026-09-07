import Foundation
import simd

struct Battlefield3DCamera {
    var target = SIMD3<Float>(24, 0, -31)
    var width: Float = 24
    let elevation: Float = 35 * .pi / 180
    let azimuth: Float = .pi / 4

    var right: SIMD3<Float> { [cos(azimuth), 0, -sin(azimuth)] }
    var groundBack: SIMD3<Float> { [sin(azimuth), 0, cos(azimuth)] }
    var eye: SIMD3<Float> { target + groundBack * cos(elevation) * 35 + [0, sin(elevation) * 35, 0] }

    func projectionMatrix(viewport: CGSize) -> simd_float4x4 {
        let height = width * Float(max(1, viewport.height) / max(1, viewport.width))
        let near: Float = 0.1, far: Float = 180
        // RealityKit uses reversed depth: near maps to 1 and far maps to 0.
        return .init(columns: ([2 / width, 0, 0, 0], [0, 2 / height, 0, 0],
            [0, 0, 1 / (far - near), 0], [0, 0, far / (far - near), 1]))
    }

    /// Orthographic projection onto the simulation's ground plane. Screen coordinates use a top-left origin.
    func groundPoint(screen: CGPoint, viewport: CGSize, planeHeight: Float = 0) -> TankArenaVector2 {
        guard viewport.width > 0, viewport.height > 0 else { return .zero }
        let horizontal = (Float(screen.x / viewport.width) - 0.5) * width
        let height = width * Float(viewport.height / viewport.width)
        let vertical = ((Float(screen.y / viewport.height) - 0.5) * height + planeHeight * cos(elevation)) / sin(elevation)
        let position = target + right * horizontal + groundBack * vertical
        return .init(x: Double(position.x), y: Double(-position.z))
    }

    func screenPoint(world: TankArenaVector2, viewport: CGSize, planeHeight: Float = 0) -> CGPoint {
        guard viewport.width > 0, viewport.height > 0 else { return .zero }
        let height = width * Float(viewport.height / viewport.width)
        let delta = SIMD3<Float>(Float(world.x), 0, -Float(world.y)) - target
        return CGPoint(x: Double(simd_dot(delta, right) / width + 0.5) * viewport.width,
                       y: Double((simd_dot(delta, groundBack) * sin(elevation) - planeHeight * cos(elevation)) / height + 0.5) * viewport.height)
    }
}

enum Incursion2Battlefield {
    static func generate() -> TankArenaMapGenerator.GeneratedMap {
        var map = TankArenaRiverValleyMap.generate()
        // Stage the first playable scene around the central river crossing inside the full 64 × 64 map.
        map.spawnPoints = [.init(x: 25.5, y: 31.5), .init(x: 39.5, y: 31.5),
                           .init(x: 24.5, y: 49.5), .init(x: 40.5, y: 13.5)]
        // Defensible objectives belong on the approach routes, outside every spawn's gun range.
        map.pillboxSpawnPoints = [.init(x: 14.5, y: 20.5), .init(x: 49.5, y: 43.5),
                                 .init(x: 12.5, y: 40.5), .init(x: 51.5, y: 23.5)]
        for point in map.spawnPoints + map.pillboxSpawnPoints {
            for y in (Int(point.y) - 1)...(Int(point.y) + 1) {
                for x in (Int(point.x) - 1)...(Int(point.x) + 1) { map.terrain[y * map.width + x] = .road }
            }
        }
        return map
    }

    static var config: TankArenaV1Config {
        var config = TankArenaV1Config.battlefield
        config.pillbox.count = 4
        config.physics.maximumShellRangeTiles = 22
        for tankClass in TankClass.allCases {
            config.classTuning[tankClass]?.projectileSpeedTilesPerSecond *= 2
        }
        return config
    }
}

enum Battlefield3DAiming {
    static let firingHeight: Float = 0.72
}
