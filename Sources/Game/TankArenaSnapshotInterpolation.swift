import Foundation

enum TankArenaSnapshotInterpolation {
    static func blend(_ from: TankArenaSnapshot, _ to: TankArenaSnapshot, fraction: Double) -> TankArenaSnapshot {
        let t = min(1, max(0, fraction))
        var result = to
        let oldTanks = Dictionary(from.tanks.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for index in result.tanks.indices {
            let tank = result.tanks[index]
            guard let old = oldTanks[tank.id], old.isAlive == tank.isAlive,
                  (old.position - tank.position).lengthSquared < 9 else { continue }
            result.tanks[index].position = old.position + (tank.position - old.position) * t
            result.tanks[index].bodyAngle = angle(old.bodyAngle, tank.bodyAngle, fraction: t)
            result.tanks[index].turretAngle = angle(old.turretAngle, tank.turretAngle, fraction: t)
        }
        let oldProjectiles = Dictionary(from.projectiles.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for index in result.projectiles.indices {
            let projectile = result.projectiles[index]
            guard let old = oldProjectiles[projectile.id] else { continue }
            result.projectiles[index].position = old.position + (projectile.position - old.position) * t
        }
        return result
    }
    static func angle(_ from: Double, _ to: Double, fraction: Double) -> Double {
        let difference = atan2(sin(to - from), cos(to - from))
        return from + difference * fraction
    }
}
