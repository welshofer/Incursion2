import Foundation

enum TankArenaCombat {
    static func damageWithFalloff(
        baseDamage: Int,
        distance: Double,
        maxRange: Double,
        physics: TankArenaPhysicsConfig
    ) -> Int {
        let fullDamageRange = physics.fullDamageRange
        if distance <= fullDamageRange {
            return baseDamage
        }
        let falloffRange = maxRange - fullDamageRange
        guard falloffRange > 0 else { return baseDamage }
        let falloffRatio = min(1.0, (distance - fullDamageRange) / falloffRange)
        let minMultiplier = physics.damageMinMultiplier
        let multiplier = 1.0 - (falloffRatio * (1.0 - minMultiplier))
        return max(1, Int(round(Double(baseDamage) * multiplier)))
    }

    /// The first swept contact and the hull's pose at that tick determine both
    /// armor and feedback. Turret traverse and gear do not rotate the armor.
    static func armorHit(contact: TankArenaVector2, center: TankArenaVector2, bodyAngle: Double,
                         physics: TankArenaPhysicsConfig) -> (multiplier: Double, zone: TankArenaHitZone, bearing: Double) {
        let forward = TankArenaVector2(x: -sin(bodyAngle), y: cos(bodyAngle))
        let offset = contact - center
        let along = offset.dot(forward)
        let across = offset.dot(.init(x: -forward.y, y: forward.x))
        let signed = min(1, max(-1, along / physics.tankHitRadius))
        // Remove floating-point noise at centered hits before half-HP rounding.
        let weight = abs(signed) > 1 - 1e-9 ? 1.0 : (abs(signed) < 1e-9 ? 0 : abs(signed))
        let end = signed < 0 ? physics.rearArmorMultiplier : physics.frontArmorMultiplier
        let multiplier = physics.sideArmorMultiplier + weight * (end - physics.sideArmorMultiplier)
        let zone: TankArenaHitZone = signed >= 0.5 ? .front : (signed <= -0.5 ? .rear : .side)
        return (multiplier, zone, atan2(across, along))
    }

    static func checkRicochet(
        projectilePosition: TankArenaVector2,
        velocity: TankArenaVector2,
        terrain: [TankArenaTileType],
        arenaWidth: Int,
        arenaHeight: Int,
        physics: TankArenaPhysicsConfig
    ) -> TankArenaVector2? {
        let col = Int(floor(projectilePosition.x))
        let row = Int(floor(projectilePosition.y))

        let normal = wallNormal(
            projectilePosition: projectilePosition,
            wallTileCol: col, wallTileRow: row,
            terrain: terrain, arenaWidth: arenaWidth, arenaHeight: arenaHeight
        )

        let velNorm = velocity.normalized()
        let incidenceAngle = acos(max(-1, min(1, abs(velNorm.dot(normal)))))

        let maxRicochetAngle = physics.maxRicochetAngleDegrees * .pi / 180.0
        guard incidenceAngle < maxRicochetAngle else { return nil }

        let dotProduct = velocity.dot(normal)
        let reflected = velocity - normal * (2.0 * dotProduct)
        return reflected
    }

    static func wallNormal(
        projectilePosition: TankArenaVector2,
        wallTileCol: Int, wallTileRow: Int,
        terrain: [TankArenaTileType],
        arenaWidth: Int,
        arenaHeight: Int
    ) -> TankArenaVector2 {
        let tileCenterX = Double(wallTileCol) + 0.5
        let tileCenterY = Double(wallTileRow) + 0.5

        let dx = projectilePosition.x - tileCenterX
        let dy = projectilePosition.y - tileCenterY

        if abs(dx) > abs(dy) {
            return TankArenaVector2(x: dx > 0 ? 1.0 : -1.0, y: 0)
        } else {
            return TankArenaVector2(x: 0, y: dy > 0 ? 1.0 : -1.0)
        }
    }
}
