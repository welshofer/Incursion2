# Map Generation

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

Incursion procedurally generates arena maps using a multi-phase pipeline built on Binary Space Partitioning (BSP). Each map is deterministic given a random seed, ensuring host and clients generate identical arenas.

## Generation Pipeline

```mermaid
flowchart TD
    Seed["Random Seed"] --> Phase1

    Phase1["Phase 1: Ground Fill<br/>Random ground tiles (A/B/C)"]
    Phase1 --> Phase2["Phase 2: Perimeter Walls<br/>Surround map with walls"]
    Phase2 --> Phase3["Phase 3: BSP Partitioning<br/>Subdivide into room-like regions"]
    Phase3 --> Phase4["Phase 4: Room Walls<br/>Place walls with door openings"]
    Phase4 --> Phase5["Phase 5: Road Network<br/>Carve roads connecting key points"]
    Phase5 --> Phase6["Phase 6: Water Canals<br/>Sine-wave water channels + bridges"]
    Phase6 --> Phase7["Phase 7: Mud Patches<br/>Place mud terrain clusters"]
    Phase7 --> Phase8["Phase 8: Connectivity Check<br/>Ensure all spawns reachable"]
    Phase8 --> Phase9["Phase 9: Clear Spawns<br/>Remove obstructions near spawn points"]
    Phase9 --> Phase10["Phase 10: Place Pickups<br/>Position pickups on valid terrain"]

    Phase10 --> Output["GeneratedMap<br/>terrain[][] + spawnPoints + pickupSpawns"]
```

## Phase Detail

### Phase 1: Ground Fill

The entire map is filled with random ground tile variants (A, B, or C) for visual variety. All three variants behave identically gameplay-wise.

### Phase 2: Perimeter Walls

A border of wall tiles is placed around the entire map edge, preventing tanks from leaving the play area.

### Phase 3: BSP Partitioning

```mermaid
graph TD
    FullMap["Full Map Rectangle"] --> Split1{"Split<br/>horizontally?"}
    Split1 -->|"Yes"| Left["Left Half"]
    Split1 -->|"Yes"| Right["Right Half"]
    Left --> Split2{"Split<br/>vertically?"}
    Split2 --> TL["Top-Left Room"]
    Split2 --> BL["Bottom-Left Room"]
    Right --> Split3{"Split<br/>vertically?"}
    Split3 --> TR["Top-Right Room"]
    Split3 --> BR["Bottom-Right Room"]

    style TL fill:#e1f5e1
    style BL fill:#e1f5e1
    style TR fill:#e1f5e1
    style BR fill:#e1f5e1
```

The map is recursively subdivided using Binary Space Partitioning:

1. Start with the full map as one region
2. Choose a split axis (alternating horizontal/vertical)
3. Choose a split position (randomized within constraints)
4. Recurse until regions reach minimum size
5. Each leaf node becomes a "room"

This creates organic, room-like structures that feel hand-designed but are fully procedural.

### Phase 4: Room Walls

Walls are placed along room boundaries, with door openings carved at strategic locations to ensure rooms connect to adjacent rooms.

### Phase 5: Road Network

```mermaid
graph LR
    S1["Spawn 1"] ---|road| Center["Map Center"]
    S2["Spawn 2"] ---|road| Center
    S3["Spawn 3"] ---|road| Center
    S4["Spawn 4"] ---|road| Center

    Center ---|road| Key1["Key Point A"]
    Center ---|road| Key2["Key Point B"]
```

Roads are carved connecting spawn points to central areas, providing fast travel routes (1.3× speed) and ensuring map connectivity.

### Phase 6: Water Canals

```mermaid
flowchart LR
    Start["Canal start point"] --> Sine["Follow sine wave path"]
    Sine --> Water["Place water tiles"]
    Water --> Bridge{"Bridge<br/>location?"}
    Bridge -->|"Yes"| PlaceBridge["Place bridge tile<br/>(1.0× speed)"]
    Bridge -->|"No"| Continue["Continue canal"]
    PlaceBridge --> Continue
    Continue --> End["Canal end"]
```

Water canals use sine-wave patterns to create natural-looking waterways. Bridges are placed at intervals to allow crossing without the severe water speed penalty (0.15×).

### Phase 7: Mud Patches

Clusters of mud tiles are placed in open areas, creating hazard zones with 0.5× movement speed.

### Phase 8: Connectivity Guarantee

After all terrain is placed, a flood-fill algorithm verifies that all spawn points are reachable from each other. If any spawn is isolated, walls are selectively removed to restore connectivity.

```mermaid
flowchart TD
    FloodFill["Flood fill from Spawn 1"] --> CheckSpawns{"All spawns<br/>reached?"}
    CheckSpawns -->|"Yes"| Done["Map is connected"]
    CheckSpawns -->|"No"| FindWall["Find wall between<br/>connected and isolated"]
    FindWall --> RemoveWall["Remove wall to<br/>create passage"]
    RemoveWall --> FloodFill
```

### Phase 9: Clear Spawns

A radius around each spawn point is cleared of walls and hazardous terrain, ensuring players don't spawn stuck or in danger.

### Phase 10: Place Pickups

Pickup spawn locations are placed on valid ground/road tiles, distributed across the map for balanced access.

## Terrain Types

| Tile | Enum | Speed Mult | Pathfinding Cost | Notes |
|---|---|---|---|---|
| Ground A | `.groundA` | 1.0 | 1.0 | Default terrain, variant A |
| Ground B | `.groundB` | 1.0 | 1.0 | Default terrain, variant B |
| Ground C | `.groundC` | 1.0 | 1.0 | Default terrain, variant C |
| Wall | `.wall` | — | ∞ | Impassable, blocks LOS, destructible |
| Road | `.road` | 1.3 | 0.7 | Fast travel surface |
| Mud | `.mud` | 0.5 | 2.0 | Slows movement significantly |
| Water | `.water` | 0.15 | 6.5 | Severely slows movement |
| Bridge | `.bridge` | 1.0 | 1.0 | Normal speed over water |

## Output Structure

```swift
struct GeneratedMap {
    let terrain: [[TankArenaTileType]]   // width × height grid
    let spawnPoints: [TankArenaVector2]   // 4 spawn positions
    let pickupSpawnPoints: [TankArenaVector2] // pickup locations
}
```

## Map Dimensions

The default arena is **100 × 100 tiles**. At the default tile rendering size, this creates a large arena with room for 4 players and varied terrain encounters.

## Determinism

The map generator uses `SystemRandomNumberGenerator` seeded with the match's random seed. Both host and clients generate identical maps from the same seed, avoiding the need to transmit map data over the network.
