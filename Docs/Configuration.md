# Configuration

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

All game tuning constants are centralized in `TankArenaConfig.swift`. This includes match rules, per-class tank stats, physics parameters, pickup effects, and bot difficulty settings.

## Configuration Hierarchy

```mermaid
graph TD
    V1Config["TankArenaV1Config"] --> MatchRules["TankArenaMatchRules"]
    V1Config --> Physics["TankArenaPhysicsConfig"]
    V1Config --> BotSettings["TankArenaBotSettings"]
    V1Config --> PickupSettings["TankArenaPickupSettings"]
    V1Config --> PickupEffects["TankArenaPickupEffectTuning"]
    V1Config --> ClassTuning["TankClassTuning × 3"]

    ClassTuning --> Light["Light Class"]
    ClassTuning --> Medium["Medium Class"]
    ClassTuning --> Heavy["Heavy Class"]
```

## Match Rules (`TankArenaMatchRules`)

| Parameter | V1 Value | Description |
|---|---|---|
| `playerCount` | 4 | Total tanks in match (human + bot) |
| `killTarget` | 15 | Kills to win |
| `timeLimitSeconds` | 480 | Match time limit (8 minutes) |
| `mode` | `.freeForAll` | Game mode |

## Tank Class Tuning (`TankClassTuning`)

### Light Tank

| Stat | Value | Notes |
|---|---|---|
| Health | Low | Glass cannon |
| Move speed | High | Fastest class |
| Turn rate | High | Most agile |
| Reload time | Fast | Rapid fire |
| Damage per shot | Low | Volume over punch |
| Projectile speed | High | Easier to hit |
| Bounce count | 1 | One ricochet |

### Medium Tank

| Stat | Value | Notes |
|---|---|---|
| Health | Medium | Balanced survivability |
| Move speed | Medium | Average mobility |
| Turn rate | Medium | Balanced handling |
| Reload time | Medium | Moderate fire rate |
| Damage per shot | Medium | Balanced damage |
| Projectile speed | Medium | Standard |
| Bounce count | 1 | One ricochet |

### Heavy Tank

| Stat | Value | Notes |
|---|---|---|
| Health | High | Most durable |
| Move speed | Low | Slowest class |
| Turn rate | Low | Sluggish turning |
| Reload time | Slow | Punishing fire rate |
| Damage per shot | High | Devastating hits |
| Projectile speed | Lower | Harder to land |
| Bounce count | 0 | No ricochet |

### Ability Assignments

| Class | Primary Ability |
|---|---|
| Light | Smoke Screen |
| Medium | Radar Ping |
| Heavy | Artillery Strike |

## Physics Config (`TankArenaPhysicsConfig`)

45+ tuning parameters covering all physics systems:

### Collision

| Parameter | Description |
|---|---|
| `tankCollisionRadius` | Radius for tank-wall and tank-tank collision |
| `pickupCollectionRadius` | Distance to collect a pickup |
| `mineDetonationRadius` | Proximity trigger for armed mines |

### Projectiles

| Parameter | Description |
|---|---|
| `projectileRadius` | Hit detection radius |
| `maxProjectileRange` | Distance before projectile expires |
| `ricochetDamageMultiplier` | Damage reduction per bounce |

### Damage

| Parameter | Description |
|---|---|
| `minDamageMultiplier` | Minimum damage at max range (falloff floor) |
| `frontArmorMultiplier` | Damage reduction for frontal hits (0.75×) |
| `sideArmorMultiplier` | Damage for side hits (1.0×) |
| `rearArmorMultiplier` | Damage bonus for rear hits (1.5×) |

### Terrain Speed Multipliers

| Parameter | Value | Terrain |
|---|---|---|
| `roadSpeedMultiplier` | 1.3 | Paved roads |
| `mudSpeedMultiplier` | 0.5 | Mud patches |
| `waterSpeedMultiplier` | 0.15 | Open water |
| `bridgeSpeedMultiplier` | 1.0 | Bridges over water |

### Respawn

| Parameter | Description |
|---|---|
| `respawnDelay` | Ticks before respawning after death |
| `spawnProtectionDuration` | Invulnerability ticks after respawn |
| `spawnSafeRadius` | Minimum distance from enemies for spawn point |

### Abilities

| Parameter | Description |
|---|---|
| `smokeScreenRadius` | Size of smoke cloud |
| `smokeScreenDuration` | How long smoke persists |
| `radarPingDuration` | How long radar reveal lasts |
| `artilleryStrikeDelay` | Ticks before artillery impacts |
| `artilleryStrikeRadius` | Blast radius of artillery |
| `artilleryStrikeDamage` | Damage dealt by artillery |
| `nukeRadius` | Blast radius of nuke pickup |
| `nukeDamage` | Damage dealt by nuke |

### Mines

| Parameter | Description |
|---|---|
| `mineArmDelay` | Ticks before mine becomes active |
| `mineLifetime` | Total ticks before mine expires |
| `mineDamage` | Damage at detonation center |
| `mineDamageRadius` | Falloff radius for mine damage |

## Pickup Settings (`TankArenaPickupSettings`)

| Parameter | Description |
|---|---|
| `enabledTypes` | Which pickup types spawn in match |
| `maxPickupsOnMap` | Total active pickups at once |
| `respawnTime` | Ticks before collected pickup respawns |

## Pickup Effect Tuning (`TankArenaPickupEffectTuning`)

| Pickup | Parameter | Description |
|---|---|---|
| Health | `healthRestore` | HP restored |
| Shield | `shieldDuration` | Duration in ticks |
| Shield | `shieldAbsorption` | Damage absorbed |
| Speed | `speedBoostDuration` | Duration in ticks |
| Speed | `speedBoostMultiplier` | Speed multiplier (1.5 = +50%) |
| Ammo | `ammoRestore` | Ammo refilled |
| Attack | `attackBoostDuration` | Duration in ticks |
| Attack | `attackBoostMultiplier` | Damage multiplier |
| Nuke | `nukeRadius` | Explosion radius |
| Nuke | `nukeDamage` | Damage dealt |

## Bot Settings (`TankArenaBotSettings`)

| Parameter | Description |
|---|---|
| `difficulty` | Easy, Normal, or Hard |
| `reactionDelay` | Ticks before responding to new threats |
| `aimError` | Maximum aim deviation in radians |

## Validation

`TankArenaV1Config` includes validation logic that checks:

- All numeric values are positive where required
- Class tuning values are within reasonable bounds
- Match rules are internally consistent
- Physics parameters don't create degenerate gameplay

```mermaid
flowchart TD
    Config["TankArenaV1Config"] --> Validate["validate()"]
    Validate --> Rules{"Match rules<br/>valid?"}
    Rules -->|"No"| Error["Validation error"]
    Rules -->|"Yes"| ClassCheck{"Class tuning<br/>valid?"}
    ClassCheck -->|"No"| Error
    ClassCheck -->|"Yes"| PhysicsCheck{"Physics config<br/>valid?"}
    PhysicsCheck -->|"No"| Error
    PhysicsCheck -->|"Yes"| OK["Config valid"]
```
