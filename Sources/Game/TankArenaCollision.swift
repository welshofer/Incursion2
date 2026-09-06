import Foundation

/// Circle-to-tile contacts give tank hulls rounded corners and let tracks slide along cover.
enum TankArenaCollision {
    static func isBlocked(_ point: TankArenaVector2, radius: Double, width: Int, height: Int,
                          terrain: [TankArenaTileType]) -> Bool {
        for y in Int(floor(point.y - radius))...Int(floor(point.y + radius)) {
            for x in Int(floor(point.x - radius))...Int(floor(point.x + radius)) {
                guard x >= 0, y >= 0, x < width, y < height else { return true }
                guard !terrain[y * width + x].isPassable else { continue }
                let closest = TankArenaVector2(x: min(Double(x + 1), max(Double(x), point.x)),
                                              y: min(Double(y + 1), max(Double(y), point.y)))
                if (point - closest).lengthSquared < radius * radius - 0.0000001 { return true }
            }
        }
        return false
    }

    static func resolve(from current: TankArenaVector2, to desired: TankArenaVector2, radius: Double,
                        width: Int, height: Int, terrain: [TankArenaTileType]) -> TankArenaVector2 {
        let travel = desired - current
        let steps = max(1, Int(ceil(travel.length / (radius * 0.45))))
        let step = travel * (1 / Double(steps))
        var position = current
        for _ in 0..<steps {
            var candidate = position + step
            for _ in 0..<4 {
                var corrected = false
                for y in Int(floor(candidate.y - radius))...Int(floor(candidate.y + radius)) {
                    for x in Int(floor(candidate.x - radius))...Int(floor(candidate.x + radius)) {
                        let solid = x < 0 || y < 0 || x >= width || y >= height || !terrain[y * width + x].isPassable
                        guard solid else { continue }
                        let closest = TankArenaVector2(x: min(Double(x + 1), max(Double(x), candidate.x)),
                                                      y: min(Double(y + 1), max(Double(y), candidate.y)))
                        let offset = candidate - closest
                        let distance = offset.length
                        guard distance < radius else { continue }
                        // Small integration steps keep a valid hull center outside solid tiles.
                        guard distance > 0.000001 else { candidate = position; continue }
                        candidate = candidate + offset * ((radius - distance + 0.00001) / distance)
                        corrected = true
                    }
                }
                if !corrected { break }
            }
            if !isBlocked(candidate, radius: radius, width: width, height: height, terrain: terrain) {
                position = candidate
            }
        }
        return position
    }
}
