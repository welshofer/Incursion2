import Foundation

/// Circle-to-tile contacts give tank hulls rounded corners and let tracks slide along cover.
enum TankArenaCollision {
    struct Body {
        var position: TankArenaVector2
        var radius: Double
    }

    // Contact footprints follow the rendered chassis sizes; terrain keeps its
    // smaller rounded proxy so existing narrow routes and corner sliding still work.
    static func hullRadius(for tankClass: TankClass) -> Double {
        0.78 * (tankClass == .light ? 0.9 : (tankClass == .heavy ? 1.15 : 1))
    }

    /// First entry into a circle over the entire segment, including an enclosed start.
    static func circleEntry(from start: TankArenaVector2, to end: TankArenaVector2,
                            center: TankArenaVector2, radius: Double) -> Double? {
        let offset = start - center, travel = end - start
        let c = offset.lengthSquared - radius * radius
        if c <= 0 { return 0 }
        let a = travel.lengthSquared
        guard a > 0.000000001 else { return nil }
        let b = offset.dot(travel)
        let discriminant = b * b - a * c
        guard discriminant >= 0 else { return nil }
        let t = (-b - sqrt(discriminant)) / a
        return (0...1).contains(t) ? t : nil
    }

    /// Traverse every crossed grid cell so fast rounds and muzzle offsets cannot skip cover.
    static func firstShellObstacle(from start: TankArenaVector2, to end: TankArenaVector2,
                                   width: Int, height: Int, terrain: [TankArenaTileType],
                                   visible: Set<Int>? = nil) -> TankArenaVector2? {
        let delta = end - start
        var x = Int(floor(start.x)), y = Int(floor(start.y)), t = 0.0
        let sx = delta.x >= 0 ? 1 : -1, sy = delta.y >= 0 ? 1 : -1
        let tx = delta.x == 0 ? Double.infinity : abs(1 / delta.x)
        let ty = delta.y == 0 ? Double.infinity : abs(1 / delta.y)
        var nextX = delta.x == 0 ? Double.infinity : (Double(x + (sx > 0 ? 1 : 0)) - start.x) / delta.x
        var nextY = delta.y == 0 ? Double.infinity : (Double(y + (sy > 0 ? 1 : 0)) - start.y) / delta.y
        while t <= 1 {
            if x < 0 || y < 0 || x >= width || y >= height {
                return visible == nil ? start + delta * min(1, t + 0.0000001) : nil
            }
            let index = y * width + x
            if terrain[index].stopsShells && (visible?.contains(index) ?? true) {
                return start + delta * min(1, t + 0.0000001)
            }
            if nextX < nextY { t = nextX; nextX += tx; x += sx }
            else { t = nextY; nextY += ty; y += sy }
        }
        return nil
    }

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
                        width: Int, height: Int, terrain: [TankArenaTileType],
                        bodyRadius: Double? = nil, bodies: [Body] = []) -> TankArenaVector2 {
        let contactRadius = bodyRadius ?? radius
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
                for body in bodies {
                    let offset = candidate - body.position
                    let separation = contactRadius + body.radius
                    let distance = offset.length
                    guard distance < separation else { continue }
                    let previous = position - body.position
                    let normal = distance > 0.000001 ? offset * (1 / distance)
                        : (previous.length > 0.000001 ? previous.normalized() : .init(x: 1, y: 0))
                    candidate = body.position + normal * (separation + 0.00001)
                    corrected = true
                }
                if !corrected { break }
            }
            let overlapsBody = bodies.contains {
                (candidate - $0.position).length < contactRadius + $0.radius - 0.0000001
            }
            if !overlapsBody && !isBlocked(candidate, radius: radius, width: width, height: height, terrain: terrain) {
                position = candidate
            }
        }
        return position
    }
}
