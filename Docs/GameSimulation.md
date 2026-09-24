# Game Simulation

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

The heart of Incursion is `TankArenaSimulation` — a deterministic, tick-based simulation engine that manages all game state, physics, and combat resolution. The simulation runs identically on host and client, enabling client-side prediction and rollback.

## Simulation Loop

```mermaid
flowchart TD
    Start["advanceTick()"] --> ApplyInput["Apply queued inputs"]
    ApplyInput --> BotAI["Compute bot inputs<br/>(time-sliced)"]
    BotAI --> Physics["Update tank physics<br/>(acceleration, terrain, collision)"]
    Physics --> Projectiles["Advance projectiles<br/>(movement, bounce, hit detection)"]
    Projectiles --> Mines["Update mines<br/>(arm timer, proximity detonation)"]
    Mines --> Pickups["Check pickup collection"]
    Pickups --> Abilities["Process active abilities<br/>(smoke, radar, artillery, nuke)"]
    Abilities --> Effects["Decay timed effects<br/>(speed boost, shield, attack boost)"]
    Effects --> Respawn["Handle death/respawn"]
    Respawn --> FogOfWar["Update fog of war<br/>(visibility cache per player)"]
    FogOfWar --> WinCheck["Check win conditions"]
    WinCheck --> Snapshot["Produce TankArenaSnapshot"]
```

## Tick Rate and Timing

| Parameter | Value |
|---|---|
| Simulation tick rate | 60 ticks/second |
| Fixed timestep | ~16.67ms per tick |
| Match time limit | 8 minutes (480 seconds) |
| Kill target | 15 kills |

The simulation uses a fixed timestep model. The renderer calls `advanceTick()` once per frame at 60 FPS. Each tick deterministically advances all game state by one step.

## Tank Physics

Each tank has independent hull and turret rotation, with physics tuned per class:

```mermaid
stateDiagram-v2
    [*] --> Alive: Spawn
    Alive --> Moving: Throttle > 0
    Moving --> Alive: Throttle = 0
    Alive --> Firing: Fire input
    Firing --> Reloading: Projectile created
    Reloading --> Alive: Reload complete
    Alive --> Dead: HP ≤ 0
    Dead --> [*]: Respawn timer
    [*] --> Alive: Respawn at safe spawn
```

### Movement Model

1. **Input**: Player provides `throttle` (-1 to 1) and `hullTurn` (-1 to 1)
2. **Acceleration**: Tank accelerates toward target speed based on class acceleration rate
3. **Terrain modifier**: Speed multiplied by tile's `speedMultiplier` (road: 1.3, mud: 0.5, water: 0.15)
4. **Collision**: Tanks collide with walls (radius-based), other tanks, and map bounds
5. **Hull angle**: Rotates at class-specific turn rate, modified by current speed

### Turret Model

- Turret aims toward mouse position (player) or target (bot)
- Independent rotation rate per class
- Turret angle is absolute (world-space), not relative to hull

## Projectile System

```mermaid
flowchart LR
    Fire["Tank fires"] --> Create["Create projectile<br/>position + velocity"]
    Create --> Move["Advance position<br/>each tick"]
    Move --> WallCheck{"Hit wall?"}
    WallCheck -->|"Yes, bounces left"| Ricochet["Reflect velocity<br/>off wall normal"]
    WallCheck -->|"Yes, no bounces"| Destroy["Destroy projectile"]
    WallCheck -->|"No"| TankCheck{"Hit tank?"}
    TankCheck -->|"Yes"| Damage["Apply damage<br/>(falloff + armor)"]
    TankCheck -->|"No"| RangeCheck{"Max range?"}
    RangeCheck -->|"Yes"| Destroy
    RangeCheck -->|"No"| Move
    Ricochet --> Move
    Damage --> Impact["Create impact VFX"]
    Destroy --> Impact
```

### Damage Calculation

```
effectiveDamage = baseDamage
    × distanceFalloff(distance, maxRange)
    × armorMultiplier(hitZone)
    × (1 + attackBoostMultiplier if attacker has boost)
```

**Distance falloff**: Linear interpolation from 1.0 at close range to `minDamageMultiplier` at max range.

**Directional armor** (hit zones):

| Zone | Angle Range | Multiplier |
|---|---|---|
| Front | ±45° of hull facing | 0.75× |
| Side | 45°-135° | 1.0× |
| Rear | ±45° opposite hull | 1.5× |

**Ricochet**: Projectiles can bounce off walls. Each bounce reduces remaining bounce count. The reflection uses the wall's surface normal.

## Mine System

```mermaid
flowchart TD
    Drop["Player drops mine"] --> Arming["Arming phase<br/>(60 ticks / 1 sec)"]
    Arming --> Armed["Mine is armed"]
    Armed --> ProxCheck{"Enemy within<br/>detonation radius?"}
    ProxCheck -->|"Yes"| Detonate["BOOM<br/>Area damage"]
    ProxCheck -->|"No"| LifeCheck{"Lifetime expired?"}
    LifeCheck -->|"Yes"| Fizzle["Mine disappears"]
    LifeCheck -->|"No"| Armed
    Detonate --> Damage["Damage all tanks in radius<br/>(including dropper)"]
```

- Mines have an arming delay before they become active
- Detonation is proximity-based — any enemy entering the radius triggers it
- Damage falls off with distance from detonation center
- The mine dropper is NOT immune to their own mines

## Pickup System

Six pickup types spawn on the map at designated locations and respawn after collection:

| Pickup | Effect | Duration |
|---|---|---|
| Health | Restores HP | Instant |
| Shield | Absorbs damage | Timed |
| Speed | +50% movement speed | Timed |
| Ammo | Refills ammo | Instant |
| Attack Boost | +damage multiplier | Timed |
| Nuke | Massive area explosion | Instant |

## Ability System

Each tank class has access to abilities activated with the `E` key:

| Ability | Description |
|---|---|
| Smoke Screen | Creates vision-blocking cloud at tank position |
| Radar Ping | Reveals all enemies through fog of war briefly |
| Artillery Strike | Delayed area damage at target location |

Abilities have cooldown timers and limited uses per life.

## Fog of War

Each player has a visibility grid computed per tick:

```mermaid
graph TD
    Tank["Tank position"] --> VisionRadius["Compute vision radius"]
    VisionRadius --> RayCast["Cast rays to tiles<br/>within radius"]
    RayCast --> BlockCheck{"Wall blocks<br/>line of sight?"}
    BlockCheck -->|"Yes"| Hidden["Tile stays hidden"]
    BlockCheck -->|"No"| Visible["Tile marked visible"]
    Visible --> Cache["Cache visible tile set"]
    Cache --> Ghost["Update ghost positions<br/>for enemies leaving vision"]
```

- Visible tiles: Currently seen by the player's tank
- Explored tiles: Previously visible, shown dimmed
- Hidden tiles: Never seen, fully dark
- Ghost positions: Last-known enemy locations that fade over time

## State Management

The simulation produces two snapshot types:

### `TankArenaSnapshot` (Full)
Complete game state used for host → client full sync and local rendering. Contains all tank states, projectiles, pickups, mines, terrain changes, effects, and fog-of-war data.

### `TankArenaDynamicSnapshot` (Lightweight)
Subset of state that changes frequently, used for network delta updates. Omits static terrain and configuration data.

## Determinism

The simulation is fully deterministic given identical inputs and random seed:
- Same random seed → same map generation
- Same input sequence → identical game state at any tick
- No floating-point non-determinism (uses careful math ordering)

This enables the host-authoritative networking model where clients predict locally and correct from host snapshots.
