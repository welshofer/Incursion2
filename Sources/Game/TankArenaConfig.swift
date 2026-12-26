import Foundation

enum TankArenaMode: String, Codable, Equatable, Sendable {
    case freeForAll
}

enum TankClass: String, CaseIterable, Codable, Equatable, Sendable {
    case light
    case medium
    case heavy
}

enum TankPickupType: String, CaseIterable, Codable, Equatable, Sendable {
    case health
    case shield
    case speed
    case ammo
    case attackBoost
    case nuke
}

enum TankAbilityType: String, Codable, Equatable, Sendable {
    case smokeScreen
    case radarPing
    case artilleryStrike
}

struct TankClassTuning: Codable, Equatable, Sendable {
    var maxHealth: Int
    var moveSpeedTilesPerSecond: Double
    var turnRateDegreesPerSecond: Double
    var turretTraverseDegreesPerSecond: Double
    var reloadSeconds: Double
    var projectileSpeedTilesPerSecond: Double
    var damagePerShot: Int
    var accelerationTilesPerSecondSquared: Double
    var decelerationTilesPerSecondSquared: Double
    var bounces: Int
    var abilityType: TankAbilityType
    var abilityCooldownSeconds: Double
    var abilityDurationSeconds: Double
}

struct TankArenaMatchRules: Codable, Equatable, Sendable {
    var mode: TankArenaMode
    var maxPlayers: Int
    var killTarget: Int
    var timeLimitSeconds: Int
    var respawnDelaySeconds: Double
    var spawnInvulnerabilitySeconds: Double
    var turretDefenseSeconds: Int? = nil

    static let v1 = TankArenaMatchRules(
        mode: .freeForAll,
        maxPlayers: 4,
        killTarget: 15,
        timeLimitSeconds: 8 * 60,
        respawnDelaySeconds: 2.5,
        spawnInvulnerabilitySeconds: 1.5
    )
}

enum TankArenaBotDifficulty: String, Codable, Equatable, Sendable {
    case easy
    case medium
    case hard
}

struct TankArenaBotSettings: Codable, Equatable, Sendable {
    var difficulty: TankArenaBotDifficulty
    var fillOpenSlots: Bool
    var minimumHumansRequired: Int
    var reactionDelaySeconds: Double
    var aimErrorDegrees: Double

    static let v1 = TankArenaBotSettings(
        difficulty: .medium,
        fillOpenSlots: true,
        minimumHumansRequired: 1,
        reactionDelaySeconds: 0.22,
        aimErrorDegrees: 4.0
    )
}

struct TankArenaPickupSettings: Codable, Equatable, Sendable {
    var enabled: [TankPickupType]
    var maxActivePickups: Int
    var spawnPointCount: Int
    var respawnSeconds: ClosedRange<Double>

    static let v1 = TankArenaPickupSettings(
        enabled: [.health, .shield, .speed, .ammo, .attackBoost, .nuke],
        maxActivePickups: 6,
        spawnPointCount: 22,
        respawnSeconds: 8.0 ... 16.0
    )
}

struct TankArenaPickupEffectTuning: Codable, Equatable, Sendable {
    var healthRestore: Int
    var shieldDurationSeconds: Double
    var speedBoostDurationSeconds: Double
    var reloadReductionSeconds: Double
    var attackBoostDurationSeconds: Double
    var attackBoostMultiplier: Double

    static let v1 = TankArenaPickupEffectTuning(
        healthRestore: 40,
        shieldDurationSeconds: 2.0,
        speedBoostDurationSeconds: 4.0,
        reloadReductionSeconds: 0.8,
        attackBoostDurationSeconds: 4.0,
        attackBoostMultiplier: 1.3
    )
}

struct TankArenaKillRewardTuning: Codable, Equatable, Sendable {
    var enabled: Bool
    var healFractionOfMaxHealth: Double
    var mineReward: Int
    var mineCarryCap: Int

    static let v1 = TankArenaKillRewardTuning(
        enabled: true,
        healFractionOfMaxHealth: 0.20,
        mineReward: 1,
        mineCarryCap: 6
    )
}

struct TankArenaPhysicsConfig: Codable, Equatable, Sendable {
    /// Optional for older saved configurations. A tile is a gameplay unit, not a real-world metre.
    var maximumShellRangeTiles: Double? = nil
    var ticksPerSecond: Int
    var tankCollisionRadius: Double
    var projectileCollisionRadius: Double
    var mineTriggerRadius: Double
    var mineExplosionDamage: Int
    var mineWallExplosionDamage: Int
    var mineWallExplosionRadiusTiles: Double
    var mineArmTicks: Int
    var mineLifetimeTicks: Int
    var mineDropCooldownTicks: Int
    var minesPerSpawn: Int
    var destructibleWallMaxHealth: Int
    var projectileWallDamageScale: Double
    var projectileWallSplashRadiusTiles: Double
    var artilleryWallDamageScale: Double
    var nukeWallDamage: Int
    var visionRange: Double
    var ghostMaxAgeTicks: Int

    // Combat
    var fullDamageRange: Double
    var damageMinMultiplier: Double
    var frontArmorMultiplier: Double
    var rearArmorMultiplier: Double
    var sideArmorMultiplier: Double
    var maxRicochetAngleDegrees: Double

    // Specials
    var nukeRadiusTiles: Double
    var nukeDamageMultiplier: Double
    var artilleryRadiusTiles: Double
    var artilleryDamageMultiplier: Double
    var artilleryTargetDistance: Double
    var artilleryDelaySeconds: Double

    // Steering & Placement
    var hullTurnSpeedLossFactor: Double
    var turretTurnSpeedMultiplier: Double
    var minePlacementBackwardOffset: Double
    var minePlacementSpacing: Double
    var projectileSpawnOffset: Double
    var ricochetSafetyStep: Double
    var arenaBoundaryMargin: Double
    var projectileBoundaryMargin: Double
    var nudgeThreshold: Double
    var nudgeStep: Double
    var tankDiagonalCollisionFactor: Double
    var tankHitRadius: Double
    var pickupConsumeRadius: Double

    static let v1 = TankArenaPhysicsConfig(
        ticksPerSecond: 30,
        tankCollisionRadius: 0.46,
        projectileCollisionRadius: 0.14,
        mineTriggerRadius: 0.62,
        mineExplosionDamage: 40,
        mineWallExplosionDamage: 80,
        mineWallExplosionRadiusTiles: 1.15,
        mineArmTicks: 10,
        mineLifetimeTicks: 30 * 30,
        mineDropCooldownTicks: 30,
        minesPerSpawn: 3,
        destructibleWallMaxHealth: 90,
        projectileWallDamageScale: 0.68,
        projectileWallSplashRadiusTiles: 0.40,
        artilleryWallDamageScale: 0.42,
        nukeWallDamage: 120,
        visionRange: 10.0,
        ghostMaxAgeTicks: 150,
        fullDamageRange: 3.0,
        damageMinMultiplier: 0.6,
        frontArmorMultiplier: 0.75,
        rearArmorMultiplier: 1.25,
        sideArmorMultiplier: 1.0,
        maxRicochetAngleDegrees: 25.0,
        nukeRadiusTiles: 4.2,
        nukeDamageMultiplier: 0.55,
        artilleryRadiusTiles: 3.0,
        artilleryDamageMultiplier: 2.5,
        artilleryTargetDistance: 8.0,
        artilleryDelaySeconds: 2.0,
        hullTurnSpeedLossFactor: 0.35,
        turretTurnSpeedMultiplier: 1.35,
        minePlacementBackwardOffset: 0.82,
        minePlacementSpacing: 0.32,
        projectileSpawnOffset: 0.95,
        ricochetSafetyStep: 1.5,
        arenaBoundaryMargin: 1.2,
        projectileBoundaryMargin: 0.5,
        nudgeThreshold: 0.3,
        nudgeStep: 0.12,
        tankDiagonalCollisionFactor: 0.72,
        tankHitRadius: 0.68,
        pickupConsumeRadius: 0.8
    )
}

struct TankArenaPillboxTuning: Codable, Equatable, Sendable {
    var maxHealth: Int
    var rangeTiles: Double
    var reloadSeconds: Double
    var damagePerShot: Int
    var projectileSpeedTilesPerSecond: Double
    var turretRotationDegreesPerSecond: Double
    var count: Int
    var respawnDelaySeconds: Double

    static let v1 = TankArenaPillboxTuning(
        maxHealth: 200,
        rangeTiles: 10.0,
        reloadSeconds: 3.5,
        damagePerShot: 25,
        projectileSpeedTilesPerSecond: 5.0,
        turretRotationDegreesPerSecond: 60.0,
        count: 3,
        respawnDelaySeconds: 5.0
    )
}

struct TankArenaV1Config: Codable, Equatable, Sendable {
    var rules: TankArenaMatchRules
    var bots: TankArenaBotSettings
    var pickups: TankArenaPickupSettings
    var pickupEffects: TankArenaPickupEffectTuning
    var killRewards: TankArenaKillRewardTuning
    var physics: TankArenaPhysicsConfig
    var classTuning: [TankClass: TankClassTuning]
    var pillbox: TankArenaPillboxTuning

    static let v1 = TankArenaV1Config(
        rules: .v1,
        bots: .v1,
        pickups: .v1,
        pickupEffects: .v1,
        killRewards: .v1,
        physics: .v1,
        classTuning: [
            .light: TankClassTuning(
                maxHealth: 90,
                moveSpeedTilesPerSecond: 2.8,
                turnRateDegreesPerSecond: 140,
                turretTraverseDegreesPerSecond: 45,
                reloadSeconds: 2.2,
                projectileSpeedTilesPerSecond: 6.2,
                damagePerShot: 22,
                accelerationTilesPerSecondSquared: 5.0,
                decelerationTilesPerSecondSquared: 8.0,
                bounces: 0,
                abilityType: .smokeScreen,
                abilityCooldownSeconds: 12.0,
                abilityDurationSeconds: 3.0
            ),
            .medium: TankClassTuning(
                maxHealth: 120,
                moveSpeedTilesPerSecond: 2.4,
                turnRateDegreesPerSecond: 118,
                turretTraverseDegreesPerSecond: 36,
                reloadSeconds: 3.0,
                projectileSpeedTilesPerSecond: 5.5,
                damagePerShot: 32,
                accelerationTilesPerSecondSquared: 3.5,
                decelerationTilesPerSecondSquared: 6.0,
                bounces: 0,
                abilityType: .radarPing,
                abilityCooldownSeconds: 15.0,
                abilityDurationSeconds: 2.0
            ),
            .heavy: TankClassTuning(
                maxHealth: 160,
                moveSpeedTilesPerSecond: 2.1,
                turnRateDegreesPerSecond: 105,
                turretTraverseDegreesPerSecond: 28,
                reloadSeconds: 4.5,
                projectileSpeedTilesPerSecond: 4.8,
                damagePerShot: 55,
                accelerationTilesPerSecondSquared: 2.0,
                decelerationTilesPerSecondSquared: 4.0,
                bounces: 0,
                abilityType: .artilleryStrike,
                abilityCooldownSeconds: 18.0,
                abilityDurationSeconds: 2.0
            ),
        ],
        pillbox: .v1
    )
}

enum TankArenaConfigError: Error, LocalizedError, Sendable {
    case invalidMaxPlayers(Int)
    case invalidKillTarget(Int)
    case invalidTimeLimit(Int)
    case invalidKillRewardHealFraction(Double)
    case invalidKillRewardMineValue(Int)
    case invalidKillRewardMineCap(Int)
    case missingClassTuning(TankClass)
    case invalidTuning(String)

    var errorDescription: String? {
        switch self {
        case let .invalidMaxPlayers(value):
            return "Invalid max players (\(value)); expected 1...4."
        case let .invalidKillTarget(value):
            return "Invalid kill target (\(value)); expected a positive value."
        case let .invalidTimeLimit(value):
            return "Invalid time limit (\(value)); expected at least 60 seconds."
        case let .invalidKillRewardHealFraction(value):
            return "Invalid kill reward heal fraction (\(value)); expected 0...1."
        case let .invalidKillRewardMineValue(value):
            return "Invalid kill reward mine bonus (\(value)); expected a non-negative value."
        case let .invalidKillRewardMineCap(value):
            return "Invalid kill reward mine cap (\(value)); expected a non-negative value."
        case let .invalidTuning(name):
            return "Invalid combat tuning: \(name)."
        case let .missingClassTuning(tankClass):
            return "Missing class tuning for \(tankClass.rawValue)."
        }
    }
}

extension TankArenaV1Config {
    func validate() throws {
        if !(1 ... 4).contains(rules.maxPlayers) {
            throw TankArenaConfigError.invalidMaxPlayers(rules.maxPlayers)
        }
        if rules.killTarget <= 0 {
            throw TankArenaConfigError.invalidKillTarget(rules.killTarget)
        }
        if rules.timeLimitSeconds < 60 {
            throw TankArenaConfigError.invalidTimeLimit(rules.timeLimitSeconds)
        }
        if !killRewards.healFractionOfMaxHealth.isFinite || killRewards.healFractionOfMaxHealth < 0 || killRewards.healFractionOfMaxHealth > 1 {
            throw TankArenaConfigError.invalidKillRewardHealFraction(killRewards.healFractionOfMaxHealth)
        }
        if killRewards.mineReward < 0 {
            throw TankArenaConfigError.invalidKillRewardMineValue(killRewards.mineReward)
        }
        if killRewards.mineCarryCap < 0 {
            throw TankArenaConfigError.invalidKillRewardMineCap(killRewards.mineCarryCap)
        }
        for tankClass in TankClass.allCases where classTuning[tankClass] == nil {
            throw TankArenaConfigError.missingClassTuning(tankClass)
        }
        func bounded(_ value: Double, _ name: String, _ bounds: ClosedRange<Double>) throws {
            guard value.isFinite, bounds.contains(value) else { throw TankArenaConfigError.invalidTuning(name) }
        }
        guard (1...240).contains(physics.ticksPerSecond) else { throw TankArenaConfigError.invalidTuning("tick rate") }
        try bounded(physics.maximumShellRangeTiles ?? 22, "cannon range", 0.1...128)
        try bounded(physics.tankCollisionRadius, "tank collision radius", 0.05...2)
        try bounded(physics.projectileCollisionRadius, "projectile collision radius", 0.01...2)
        try bounded(physics.tankHitRadius, "tank hit radius", 0.05...2)
        try bounded(physics.mineTriggerRadius, "mine trigger radius", 0.05...8)
        try bounded(rules.respawnDelaySeconds, "respawn delay", 0...120)
        try bounded(rules.spawnInvulnerabilitySeconds, "spawn protection", 0...120)
        guard (1...1_000_000).contains(physics.mineLifetimeTicks), (0...1_000_000).contains(physics.mineArmTicks) else {
            throw TankArenaConfigError.invalidTuning("mine lifetime/arming")
        }
        for (tankClass, tuning) in classTuning {
            let prefix = tankClass.rawValue + " "
            guard (1...100_000).contains(tuning.maxHealth), (1...100_000).contains(tuning.damagePerShot) else {
                throw TankArenaConfigError.invalidTuning(prefix + "health/damage")
            }
            try bounded(tuning.moveSpeedTilesPerSecond, prefix + "speed", 0.01...50)
            try bounded(tuning.turnRateDegreesPerSecond, prefix + "hull traverse", 0.01...720)
            try bounded(tuning.turretTraverseDegreesPerSecond, prefix + "turret traverse", 0.01...720)
            try bounded(tuning.reloadSeconds, prefix + "reload", 0.01...120)
            try bounded(tuning.projectileSpeedTilesPerSecond, prefix + "shell speed", 0.01...500)
            try bounded(tuning.accelerationTilesPerSecondSquared, prefix + "acceleration", 0.01...100)
            try bounded(tuning.decelerationTilesPerSecondSquared, prefix + "deceleration", 0.01...100)
            try bounded(tuning.abilityCooldownSeconds, prefix + "ability cooldown", 0...600)
            try bounded(tuning.abilityDurationSeconds, prefix + "ability duration", 0...600)
        }

    }
}
