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

    static func armorMultiplier(
        projectileAngle: Double,
        targetBodyAngle: Double,
        physics: TankArenaPhysicsConfig
    ) -> (multiplier: Double, zone: TankArenaHitZone) {
        let incomingDirection = projectileAngle + .pi
        var relativeAngle = incomingDirection - (targetBodyAngle + .pi * 0.5)

        while relativeAngle > .pi { relativeAngle -= 2 * .pi }
        while relativeAngle < -.pi { relativeAngle += 2 * .pi }

        let absAngle = abs(relativeAngle)

        if absAngle < .pi / 4 {
            return (physics.frontArmorMultiplier, .front)
        } else if absAngle > 3 * .pi / 4 {
            return (physics.rearArmorMultiplier, .rear)
        } else {
            return (physics.sideArmorMultiplier, .side)
        }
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
