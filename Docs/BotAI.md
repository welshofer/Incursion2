# Bot AI

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

Bot opponents use a state-machine AI system that makes decisions each tick based on environmental awareness, health status, and nearby threats. The AI integrates with the A* pathfinding system for navigation.

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Patrol: Spawn

    Patrol --> Engage: Enemy in vision
    Patrol --> CollectPickup: Pickup nearby + HP low

    Engage --> Pursue: Enemy breaks LOS
    Engage --> Retreat: HP critical
    Engage --> Patrol: Enemy dead

    Pursue --> Engage: Regain LOS
    Pursue --> Patrol: Lost target timeout
    Pursue --> Retreat: HP critical

    Retreat --> CollectPickup: Health pickup found
    Retreat --> Patrol: HP recovered / safe
    Retreat --> Engage: Cornered (no escape)

    CollectPickup --> Patrol: Pickup collected
    CollectPickup --> Engage: Enemy too close
    CollectPickup --> Retreat: HP critical + no pickup

    note right of Patrol: Wander map,<br/>discover enemies
    note right of Engage: Fire at target,<br/>maintain optimal range
    note right of Pursue: Follow last known<br/>enemy position
    note right of Retreat: Move away from<br/>threats toward safety
    note right of CollectPickup: Navigate to<br/>nearest useful pickup
```

## State Descriptions

### Patrol
Default state. The bot follows a patrol path through the map, looking for enemies and pickups.

- **Navigation**: Follows A* path between randomly selected waypoints
- **Transition to Engage**: Spots an enemy within vision range
- **Transition to CollectPickup**: Finds a nearby pickup when health is below threshold

### Engage
Active combat. The bot fires at the target while maintaining optimal distance.

- **Aiming**: Leads target based on target velocity and projectile speed
- **Positioning**: Tries to maintain optimal engagement range for its tank class
- **Transition to Pursue**: Target moves behind walls or out of range
- **Transition to Retreat**: HP drops below critical threshold
- **Transition to Patrol**: Target is destroyed

### Pursue
Chasing a target that broke line of sight.

- **Navigation**: Follows A* path to last known enemy position
- **Timeout**: Returns to Patrol after losing track for too long
- **Transition to Engage**: Regains line of sight on target

### Retreat
Fleeing from danger when HP is critical.

- **Navigation**: Moves away from nearest threats
- **Target**: Seeks health pickups if available, otherwise moves to open areas
- **Transition to Engage**: No escape route (cornered)
- **Transition to Patrol**: HP recovers above safe threshold

### Collect Pickup
Navigating to a specific pickup.

- **Navigation**: A* path to nearest valuable pickup
- **Priority**: Health pickups when damaged, otherwise closest useful pickup
- **Transition to Patrol**: Pickup collected or despawned
- **Transition to Engage**: Enemy gets too close

## Decision Flow

```mermaid
flowchart TD
    Tick["Each Tick"] --> GetState["Read bot memory<br/>(current state, target, path)"]
    GetState --> Scan["Scan for visible enemies<br/>+ pickups"]
    Scan --> Evaluate["Evaluate state transitions"]
    Evaluate --> State{"Current State"}

    State -->|"Patrol"| ExecPatrol["Follow patrol waypoints<br/>Turn toward next point"]
    State -->|"Engage"| ExecEngage["Aim at target<br/>Fire when aligned<br/>Maintain distance"]
    State -->|"Pursue"| ExecPursue["Follow path to<br/>last known position"]
    State -->|"Retreat"| ExecRetreat["Move away from threats<br/>Seek health pickup"]
    State -->|"CollectPickup"| ExecCollect["Navigate to pickup"]

    ExecPatrol --> Output["Produce TankArenaInputState"]
    ExecEngage --> Output
    ExecPursue --> Output
    ExecRetreat --> Output
    ExecCollect --> Output
```

## Bot Memory

Each bot maintains persistent memory across ticks:

```swift
struct TankArenaBotMemory {
    var state: TankArenaBotState         // Current AI state
    var targetPlayerIndex: Int?           // Engaged enemy
    var lastKnownEnemyPos: TankArenaVector2? // For pursuit
    var currentPath: TankArenaPath?       // Active A* path
    var pathTargetTile: (Int, Int)?       // Path destination tile
    var patrolTarget: TankArenaVector2?   // Current patrol waypoint
    var stateTimer: Int                   // Ticks in current state
    var targetPickupIndex: Int?           // Pickup being pursued
}
```

## Pathfinding Integration

```mermaid
flowchart LR
    Bot["Bot needs path"] --> Cache{"Path cached<br/>for destination?"}
    Cache -->|"Yes"| Follow["Follow existing path"]
    Cache -->|"No"| AStar["Run A* pathfinder"]
    AStar --> Smooth["Smooth path<br/>(string-pulling)"]
    Smooth --> Store["Store in bot memory"]
    Store --> Follow

    Follow --> Waypoint["Navigate to next waypoint"]
    Waypoint --> Reached{"Waypoint<br/>reached?"}
    Reached -->|"Yes"| Next["Advance to next<br/>waypoint"]
    Reached -->|"No"| Steer["Steer toward waypoint"]
    Next --> Done{"Path complete?"}
    Done -->|"Yes"| NewPath["Request new path"]
    Done -->|"No"| Waypoint
```

The bot reuses cached paths when the destination hasn't changed, avoiding expensive A* recalculation every tick.

## A* Pathfinding Detail

```mermaid
flowchart TD
    Start["Start tile"] --> OpenSet["Add to open set<br/>(binary min-heap)"]
    OpenSet --> Pop["Pop lowest f(n) node"]
    Pop --> Goal{"Is goal?"}
    Goal -->|"Yes"| Reconstruct["Reconstruct path"]
    Goal -->|"No"| Expand["Expand 8 neighbors"]
    Expand --> ForEach["For each neighbor"]
    ForEach --> Passable{"Passable<br/>terrain?"}
    Passable -->|"No"| Skip["Skip"]
    Passable -->|"Yes"| Cost["g(n) = parent.g + terrain cost"]
    Cost --> Better{"Better than<br/>existing?"}
    Better -->|"Yes"| Update["Update cost + parent<br/>Add to open set"]
    Better -->|"No"| Skip
    Update --> OpenSet
    Skip --> OpenSet

    Reconstruct --> LOS["Line-of-sight<br/>optimization"]
    LOS --> SmoothPath["String-pulling<br/>(remove redundant waypoints)"]
    SmoothPath --> Result["Final path"]
```

**Features:**
- 8-directional movement (cardinal + diagonal)
- Terrain-aware costs (mud = 2.0, water = 6.5, road = 0.7)
- Direct line-of-sight shortcut when path is clear
- Path smoothing removes unnecessary waypoints using Bresenham LOS checks
- `BinaryMinHeap` for efficient open set management

## Difficulty Settings

```swift
struct TankArenaBotSettings {
    var difficulty: BotDifficulty    // easy, normal, hard
    var reactionDelay: Int           // Ticks before responding to threats
    var aimError: Double             // Radians of aim inaccuracy
}
```

| Setting | Easy | Normal | Hard |
|---|---|---|---|
| Reaction delay | High | Medium | Low |
| Aim error | Large | Moderate | Small |
| Pickup awareness | Low | Medium | High |
| Engagement distance | Suboptimal | Good | Optimal |

## Time Slicing

Bot AI computation is time-sliced to prevent frame rate drops. If many bots need pathfinding updates simultaneously, the work is spread across multiple ticks rather than computing all paths in a single frame.
