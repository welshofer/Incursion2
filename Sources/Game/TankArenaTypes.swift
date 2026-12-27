import Foundation

// MARK: - Core Vector

struct TankArenaVector2: Codable, Equatable, Sendable {
    var x: Double
    var y: Double

    static let zero = TankArenaVector2(x: 0, y: 0)

    var lengthSquared: Double { (x * x) + (y * y) }
    var length: Double { sqrt(lengthSquared) }

    func normalized() -> TankArenaVector2 {
        let len = length
        guard len > 0.0001 else { return .zero }
        return TankArenaVector2(x: x / len, y: y / len)
    }

    func dot(_ other: TankArenaVector2) -> Double {
        (x * other.x) + (y * other.y)
    }

    static func + (lhs: TankArenaVector2, rhs: TankArenaVector2) -> TankArenaVector2 {
        TankArenaVector2(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    static func - (lhs: TankArenaVector2, rhs: TankArenaVector2) -> TankArenaVector2 {
        TankArenaVector2(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    static func * (lhs: TankArenaVector2, rhs: Double) -> TankArenaVector2 {
        TankArenaVector2(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    static func * (lhs: Double, rhs: TankArenaVector2) -> TankArenaVector2 {
        TankArenaVector2(x: lhs * rhs.x, y: lhs * rhs.y)
    }
}

// MARK: - Tile Types

enum TankArenaTileType: String, Codable, Equatable, Sendable {
    case groundA
    case groundB
    case groundC
    case wall
    case mud
    case road
    case water
    case bridge
    case forest
    case barricade
    case rock
}

extension TankArenaTileType {
    var speedMultiplier: Double {
        switch self {
        case .mud: return 0.5
        case .road: return 1.15
        case .bridge: return 1.05
        case .water, .rock, .barricade: return 0.0
        case .groundA, .groundB, .groundC: return 1.0
        case .forest: return 0.80
        case .wall: return 0.0
        }
    }

    var pathfindingCost: Double {
        switch self {
        case .wall, .water, .rock, .barricade: return Double.infinity
        case .mud: return 2.0
        case .groundA, .groundB, .groundC: return 1.0
        case .road: return 0.85
        case .bridge: return 0.95
        case .forest: return 1.25
        }
    }

    var blocksSight: Bool { self == .wall || self == .rock || self == .forest }
    var stopsShells: Bool { self == .wall || self == .rock || self == .barricade }
    var isDestructible: Bool { self == .wall || self == .barricade }

    var isPassable: Bool {
        self != .wall && self != .water && self != .rock && self != .barricade
    }
}

// MARK: - Player & Input

enum TankArenaPlayerKind: String, Codable, Equatable, Sendable {
    case human
    case bot
}

struct TankArenaInputState: Codable, Equatable, Sendable {
    var move: TankArenaVector2
    var aim: TankArenaVector2
    var throttle: Double
    var hullTurn: Double
    var turretTurn: Double
    var firing: Bool
    var abilityActivated: Bool
    var dropMine: Bool
    var abilityTarget: TankArenaVector2? = nil

    static let idle = TankArenaInputState(
        move: .zero,
        aim: .zero,
        throttle: 0,
        hullTurn: 0,
        turretTurn: 0,
        firing: false,
        abilityActivated: false,
        dropMine: false
    )
}

// MARK: - Tank State

struct TankArenaTankState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var playerIndex: Int
    var playerKind: TankArenaPlayerKind
    var playerColor: TankPlayerColor
    var tankClass: TankClass
    var position: TankArenaVector2
    var bodyAngle: Double
    var turretAngle: Double
    var health: Int
    var maxHealth: Int
    var kills: Int
    var deaths: Int
    var reloadTicksRemaining: Int
    var respawnTicksRemaining: Int
    var invulnerabilityTicksRemaining: Int
    var speedBoostTicksRemaining: Int
    var attackBoostTicksRemaining: Int
    var leftTrackDirection: Int
    var rightTrackDirection: Int
    var currentSpeed: Double
    var abilityChargeTicksRemaining: Int
    var abilityCooldownTicksRemaining: Int
    var minesRemaining: Int
    var mineCooldownTicksRemaining: Int
    // Short-lived muzzle pose. The barrel may already have advanced by the
    // time a client renders the shot, especially on a skipped snapshot.
    struct Discharge: Codable, Equatable, Sendable {
        let tick: Int
        let angle: Double
        let aimError: Double
    }
    var discharge: Discharge? = nil

    var isAlive: Bool { respawnTicksRemaining == 0 && health > 0 }
}

// MARK: - Projectile State

struct TankArenaProjectileState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var ownerPlayerIndex: Int
    var position: TankArenaVector2
    var velocity: TankArenaVector2
    var damage: Int
    var impactType: TankArenaImpactType
    var lifeTicksRemaining: Int
    var bouncesRemaining: Int
    var distanceTravelled: Double? = nil
    /// Consumed during the first simulation tick, before a shell is sent to renderers.
    var muzzleTravelRemaining: Double? = nil
}

// MARK: - Impact State

enum TankArenaImpactType: String, Codable, Equatable, Sendable {
    case bullet
    case cannon
    case ricochet
    case explosion
    case mineDetonation
    case nuke
    case artillery
}

/// Public surface feedback; contains no target identity, damage, or health.
enum TankArenaImpactMaterial: String, Codable, Equatable, Sendable {
    case armor
    case masonry
    case shield
}

struct TankArenaImpactState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var type: TankArenaImpactType
    var position: TankArenaVector2
    var lifeTicksRemaining: Int
    var material: TankArenaImpactMaterial? = nil
}

// MARK: - Pickup State

struct TankArenaPickupState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var type: TankPickupType
    var position: TankArenaVector2
    var isActive: Bool
    var respawnTicksRemaining: Int
    var collection: TankArenaPickupCollection? = nil
}

/// Authoritative feedback survives the lower renderer/network snapshot rate.
struct TankArenaPickupCollection: Codable, Equatable, Sendable {
    var playerIndex: Int
    var tick: Int
    var healthRestored: Int
    var reloadTicksRemoved: Int
    var durationTicks: Int
}

// MARK: - Mine State

struct TankArenaMineState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var ownerPlayerIndex: Int
    var position: TankArenaVector2
    var armTicksRemaining: Int
    var lifeTicksRemaining: Int
}

// MARK: - Dynamic Terrain Updates

struct TankArenaTileChange: Codable, Equatable, Sendable {
    var tileIndex: Int
    var tileType: TankArenaTileType
}

// MARK: - Ghost Position (fog of war memory)

struct TankArenaGhostPosition: Codable, Equatable, Sendable {
    var playerIndex: Int
    var position: TankArenaVector2
    var bodyAngle: Double
    var ageTicks: Int
}

// MARK: - Damage Events (for hit markers)

enum TankArenaHitZone: String, Codable, Equatable, Sendable {
    case front
    case side
    case rear
}

struct TankArenaDamageEvent: Codable, Equatable, Sendable {
    var targetPlayerIndex: Int
    var sourcePlayerIndex: Int
    var sourcePosition: TankArenaVector2
    var targetPosition: TankArenaVector2
    var damage: Int
    var hitZone: TankArenaHitZone
    var impactType: TankArenaImpactType
    var tick: Int
}

/// Private, positionless feedback for one player. IDs are local to that
/// recipient and match, so gaps cannot reveal an unseen exchange elsewhere.
struct TankArenaCombatCue: Identifiable, Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case strike, hit, blocked, protected, shield, structure, blast
    }
    static let duration = 24
    static let capacity = 16
    let id: Int
    let tick: Int
    let life: Int
    let kind: Kind
    let zone: TankArenaHitZone?
    /// Only the victim receives this angle, relative to its own nose.
    let bearing: Double?

    static func validated(_ cues: [Self]?, through tick: Int, for tank: TankArenaTankState?) -> [Self]? {
        guard let cues, !cues.isEmpty, cues.count <= capacity, let tank else { return nil }
        var seen = Set<Int>()
        let valid = cues.filter { cue in
            guard (1...Int(Int32.max)).contains(cue.id), cue.tick >= 0, cue.tick <= tick,
                  tick - cue.tick < duration, cue.life == tank.cueLife,
                  (cue.kind == .strike || cue.kind == .hit) == (cue.zone != nil),
                  (cue.kind == .hit) == (cue.bearing != nil),
                  abs(cue.bearing ?? 0) <= .pi else { return false }
            return seen.insert(cue.id).inserted
        }
        return valid.isEmpty ? nil : valid.sorted { $0.id < $1.id }
    }
}

extension TankArenaTankState {
    // A fatal hit still belongs to the old life during the respawn timer.
    var cueLife: Int { max(0, deaths - (isAlive ? 0 : 1)) }
}

// MARK: - Smoke Cloud State

struct TankArenaSmokeCloudState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var ownerPlayerIndex: Int
    var position: TankArenaVector2
    var radiusTiles: Double
    var lifeTicksRemaining: Int
}

// MARK: - Radar Ping State

struct TankArenaRadarPingState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var ownerPlayerIndex: Int
    var position: TankArenaVector2
    var radiusTiles: Double
    var lifeTicksRemaining: Int
}

// MARK: - Artillery Strike State

struct TankArenaArtilleryStrikeState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var ownerPlayerIndex: Int
    var targetPosition: TankArenaVector2
    var radiusTiles: Double
    var delayTicksRemaining: Int
    var damage: Int
}

// MARK: - Pillbox State

struct TankArenaTurretDefense: Codable, Equatable, Sendable {
    static let radius = 5.0
    enum Status: String, Codable, Sendable { case away, holding, contested, secured }
    var status: Status = .away
    var ticks: Int = 0
    let requiredTicks: Int
}

struct TankArenaPillboxState: Identifiable, Codable, Equatable, Sendable {
    var id: Int
    var position: TankArenaVector2
    var turretAngle: Double
    var health: Int
    var maxHealth: Int
    var reloadTicksRemaining: Int
    var ownerPlayerIndex: Int // 0 = neutral, 1-4 = captured by player
    var respawnTicksRemaining: Int
    var defense: TankArenaTurretDefense? = nil
}

// MARK: - Snapshot

/// Public standings contain no live battlefield information.
struct TankArenaScore: Identifiable, Codable, Equatable, Sendable {
    var playerIndex: Int
    var kills: Int
    var deaths: Int
    var defenses: Int? = nil
    var id: Int { playerIndex }
}

/// Audio-only contact: an eight-way bearing, never an enemy identity or exact position.
struct TankArenaEngineSound: Codable, Equatable, Sendable {
    var bearing: Int
    var intensity: Double
    var load: Double
}

struct TankArenaSnapshot: Codable, Equatable, Sendable {
    var tick: Int
    var elapsedSeconds: Double
    var matchTimerSeconds: Double
    var stateChecksum: Int
    var randomState: UInt64
    var arenaSize: TankArenaVector2
    var terrain: [TankArenaTileType]
    var visibleTileIndicesByPlayer: [Int: [Int]]
    var players: [Int: TankArenaPlayerKind]
    var tanks: [TankArenaTankState]
    var projectiles: [TankArenaProjectileState]
    var impacts: [TankArenaImpactState]
    var pickups: [TankArenaPickupState]
    var mines: [TankArenaMineState]
    var winnerPlayerIndex: Int?
    var lastKnownEnemyPositions: [TankArenaGhostPosition]
    var damageEvents: [TankArenaDamageEvent]
    var smokeClouds: [TankArenaSmokeCloudState]
    var radarPings: [TankArenaRadarPingState]
    var artilleryStrikes: [TankArenaArtilleryStrikeState]
    var pillboxes: [TankArenaPillboxState]
    var reloadProgressByPlayerIndex: [Int: Double]
    var scores: [TankArenaScore] = []
    var audibleEngines: [TankArenaEngineSound]? = nil
    var actionReceipts: [TankArenaActionReceipt]? = nil
    var combatCues: [TankArenaCombatCue]? = nil
}

// MARK: - Dynamic Snapshot (lightweight, no terrain — for network ticks)

struct TankArenaDynamicSnapshot: Codable, Equatable, Sendable {
    var tick: Int
    var elapsedSeconds: Double
    var stateChecksum: Int
    var randomState: UInt64
    var tanks: [TankArenaTankState]
    var projectiles: [TankArenaProjectileState]
    var impacts: [TankArenaImpactState]
    var pickups: [TankArenaPickupState]
    var mines: [TankArenaMineState]
    var winnerPlayerIndex: Int?
    var lastKnownEnemyPositions: [TankArenaGhostPosition]
    var damageEvents: [TankArenaDamageEvent]
    var smokeClouds: [TankArenaSmokeCloudState]
    var radarPings: [TankArenaRadarPingState]
    var artilleryStrikes: [TankArenaArtilleryStrikeState]
    var pillboxes: [TankArenaPillboxState]
    var reloadProgressByPlayerIndex: [Int: Double]
    var visibleTileIndices: [Int]
    var terrainChanges: [TankArenaTileChange]
    var scores: [TankArenaScore] = []
    var audibleEngines: [TankArenaEngineSound]? = nil
    var actionReceipts: [TankArenaActionReceipt]? = nil
    var combatCues: [TankArenaCombatCue]? = nil
}

// MARK: - Errors

enum TankArenaSimulationError: Error, LocalizedError, Sendable {
    case invalidCanalArenaSize
    case invalidHumanPlayerCount(Int)
    case invalidArenaSize(width: Int, height: Int)
    case invalidClassTuning(TankClass)

    var errorDescription: String? {
        switch self {
        case .invalidCanalArenaSize:
            return "Canal Crossing requires a 32 by 24 tile arena."
        case let .invalidHumanPlayerCount(value):
            return "Invalid human player count \(value). Expected 1...4."
        case let .invalidArenaSize(width, height):
            return "Invalid arena size \(width)x\(height). Expected at least 12x12."
        case let .invalidClassTuning(tankClass):
            return "Missing tuning for tank class \(tankClass.rawValue)."
        }
    }
}
