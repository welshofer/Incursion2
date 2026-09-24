# Data Types Reference

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

All core data types are defined in `TankArenaTypes.swift`. These are value types (structs and enums) used throughout the simulation, rendering, and networking layers.

## Type Dependency Graph

```mermaid
graph TD
    subgraph Primitives["Primitive Types"]
        Vec2["TankArenaVector2"]
        Tile["TankArenaTileType"]
        PlayerKind["TankArenaPlayerKind"]
        HitZone["TankArenaHitZone"]
        ImpactType["TankArenaImpactType"]
    end

    subgraph Input["Input Types"]
        InputState["TankArenaInputState"]
    end

    subgraph EntityState["Entity State Types"]
        TankState["TankArenaTankState"]
        ProjState["TankArenaProjectileState"]
        PickupState["TankArenaPickupState"]
        MineState["TankArenaMineState"]
        ImpactState["TankArenaImpactState"]
    end

    subgraph Effects["Effect Types"]
        Smoke["TankArenaSmokeCloudState"]
        Radar["TankArenaRadarPingState"]
        Artillery["TankArenaArtilleryStrikeState"]
        DamageEvent["TankArenaDamageEvent"]
        Ghost["TankArenaGhostPosition"]
        TileChange["TankArenaTileChange"]
    end

    subgraph Snapshots["Snapshot Types"]
        FullSnap["TankArenaSnapshot"]
        DynSnap["TankArenaDynamicSnapshot"]
    end

    TankState --> Vec2
    TankState --> PlayerKind
    ProjState --> Vec2
    PickupState --> Vec2
    MineState --> Vec2
    ImpactState --> Vec2
    ImpactState --> ImpactType
    DamageEvent --> HitZone
    Ghost --> Vec2

    FullSnap --> TankState
    FullSnap --> ProjState
    FullSnap --> PickupState
    FullSnap --> MineState
    FullSnap --> ImpactState
    FullSnap --> Smoke
    FullSnap --> Radar
    FullSnap --> Artillery
    FullSnap --> DamageEvent
    FullSnap --> Ghost
    FullSnap --> TileChange
    FullSnap --> Tile

    DynSnap --> TankState
    DynSnap --> ProjState
    DynSnap --> PickupState
    DynSnap --> MineState
    DynSnap --> ImpactState
```

## Primitive Types

### TankArenaVector2

2D vector with full arithmetic support.

```swift
struct TankArenaVector2: Sendable, Codable, Equatable {
    var x: Double
    var y: Double
}
```

**Operations**: add, subtract, multiply (scalar), divide (scalar), length, normalized, dot product, distance to point.

### TankArenaTileType

```swift
enum TankArenaTileType: Int, Sendable, Codable {
    case groundA, groundB, groundC
    case wall
    case mud
    case road
    case water
    case bridge
}
```

**Properties**:
- `speedMultiplier`: Movement speed modifier (0.15 to 1.3)
- `pathfindingCost`: A* traversal cost (0.7 to 6.5, ∞ for walls)

### TankArenaPlayerKind

```swift
enum TankArenaPlayerKind: Sendable, Codable {
    case human
    case bot
}
```

### TankArenaHitZone

```swift
enum TankArenaHitZone: Sendable {
    case front  // ±45° of hull facing → 0.75× damage
    case side   // 45°-135° → 1.0× damage
    case rear   // ±45° opposite facing → 1.5× damage
}
```

### TankArenaImpactType

```swift
enum TankArenaImpactType: Int, Sendable, Codable {
    case bullet
    case cannon
    case ricochet
    case explosion
    case mineDetonation
    case nuke
    case artillery
}
```

## Input Types

### TankArenaInputState

Player input captured each tick:

```swift
struct TankArenaInputState: Sendable, Codable {
    var move: TankArenaVector2      // Movement direction
    var aim: TankArenaVector2       // Aim target position
    var throttle: Double            // -1 to 1
    var hullTurn: Double            // -1 to 1
    var turretTurn: Double          // -1 to 1
    var firing: Bool                // Trigger held
    var abilityActivated: Bool      // E key pressed
    var dropMine: Bool              // M key pressed
}
```

## Entity State Types

### TankArenaTankState

Complete state of a single tank:

```swift
struct TankArenaTankState: Sendable, Codable {
    var playerIndex: Int
    var playerKind: TankArenaPlayerKind
    var tankClass: TankClass
    var position: TankArenaVector2
    var hullAngle: Double
    var turretAngle: Double
    var speed: Double
    var health: Double
    var maxHealth: Double
    var isAlive: Bool
    var kills: Int
    var deaths: Int
    var ammo: Int
    var maxAmmo: Int
    var reloadProgress: Double
    var shieldHP: Double
    var speedBoostTimer: Int
    var attackBoostTimer: Int
    var abilityCooldown: Int
    var spawnProtection: Int
    var respawnTimer: Int
    // ... additional state fields
}
```

### TankArenaProjectileState

```swift
struct TankArenaProjectileState: Sendable, Codable {
    var position: TankArenaVector2
    var velocity: TankArenaVector2
    var ownerIndex: Int
    var damage: Double
    var bouncesRemaining: Int
    var distanceTraveled: Double
    var maxRange: Double
}
```

### TankArenaPickupState

```swift
struct TankArenaPickupState: Sendable, Codable {
    var position: TankArenaVector2
    var pickupType: TankPickupType
    var isActive: Bool
    var respawnTimer: Int
}
```

### TankArenaMineState

```swift
struct TankArenaMineState: Sendable, Codable {
    var position: TankArenaVector2
    var ownerIndex: Int
    var armTimer: Int          // Ticks until armed
    var isArmed: Bool
    var lifetime: Int          // Remaining ticks
}
```

### TankArenaImpactState

```swift
struct TankArenaImpactState: Sendable, Codable {
    var position: TankArenaVector2
    var impactType: TankArenaImpactType
    var timer: Int             // Remaining display ticks
}
```

## Effect Types

### TankArenaSmokeCloudState

```swift
struct TankArenaSmokeCloudState: Sendable, Codable {
    var position: TankArenaVector2
    var radius: Double
    var remainingTicks: Int
}
```

### TankArenaRadarPingState

```swift
struct TankArenaRadarPingState: Sendable, Codable {
    var ownerIndex: Int
    var remainingTicks: Int
}
```

### TankArenaArtilleryStrikeState

```swift
struct TankArenaArtilleryStrikeState: Sendable, Codable {
    var targetPosition: TankArenaVector2
    var ownerIndex: Int
    var delayTicks: Int
    var radius: Double
    var damage: Double
}
```

### TankArenaDamageEvent

For hit marker display:

```swift
struct TankArenaDamageEvent: Sendable, Codable {
    var targetIndex: Int
    var attackerIndex: Int
    var damage: Double
    var hitZone: TankArenaHitZone
    var position: TankArenaVector2
}
```

### TankArenaGhostPosition

Last-known enemy location for fog of war:

```swift
struct TankArenaGhostPosition: Sendable, Codable {
    var playerIndex: Int
    var position: TankArenaVector2
    var fadeTimer: Int         // Fades out over time
}
```

### TankArenaTileChange

Terrain modification record:

```swift
struct TankArenaTileChange: Sendable, Codable {
    var x: Int
    var y: Int
    var newTile: TankArenaTileType
}
```

## Snapshot Types

### TankArenaSnapshot (Full)

Complete game state for rendering and full network sync:

```swift
struct TankArenaSnapshot: Sendable {
    var tick: Int
    var tanks: [TankArenaTankState]
    var projectiles: [TankArenaProjectileState]
    var pickups: [TankArenaPickupState]
    var mines: [TankArenaMineState]
    var impacts: [TankArenaImpactState]
    var tileChanges: [TankArenaTileChange]
    var smokeClouds: [TankArenaSmokeCloudState]
    var radarPings: [TankArenaRadarPingState]
    var artilleryStrikes: [TankArenaArtilleryStrikeState]
    var damageEvents: [TankArenaDamageEvent]
    var ghostPositions: [TankArenaGhostPosition]
    var visibleTiles: Set<Int>           // Per-player visibility
    var matchTimeRemaining: Double
    var isGameOver: Bool
    var winnerIndex: Int?
}
```

### TankArenaDynamicSnapshot (Lightweight)

Subset for frequent network updates (omits static data):

```swift
struct TankArenaDynamicSnapshot: Sendable, Codable {
    var tick: Int
    var tanks: [TankArenaTankState]
    var projectiles: [TankArenaProjectileState]
    var pickups: [TankArenaPickupState]
    var mines: [TankArenaMineState]
    var impacts: [TankArenaImpactState]
}
```

## Enums (Configuration)

### TankArenaMode

```swift
enum TankArenaMode: Sendable { case freeForAll }
```

### TankClass

```swift
enum TankClass: Int, Sendable, Codable, CaseIterable {
    case light, medium, heavy
}
```

### TankPickupType

```swift
enum TankPickupType: Int, Sendable, Codable, CaseIterable {
    case health, shield, speed, ammo, attackBoost, nuke
}
```

### TankAbilityType

```swift
enum TankAbilityType: Sendable {
    case smokeScreen, radarPing, artilleryStrike
}
```
