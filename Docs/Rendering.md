# Rendering

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

The renderer layer uses SpriteKit to visualize game state. `TankArenaScene` is the primary scene, consuming `TankArenaSnapshot` objects produced by the simulation and rendering all visual elements.

## Scene Architecture

```mermaid
graph TB
    subgraph TankArenaScene["TankArenaScene (SKScene)"]
        Camera["Camera Node<br/>lead-offset + zoom"]

        subgraph Layers["Z-Ordered Layers"]
            Terrain["Terrain Layer<br/>(ground tiles)"]
            Roads["Road/Water Layer"]
            TreadMarks["Tread Mark Layer"]
            Shadows["Shadow Layer"]
            Mines["Mine Sprites"]
            Pickups["Pickup Sprites"]
            Tanks["Tank Composites<br/>(hull + turret + tracks)"]
            Projectiles["Projectile Sprites"]
            Impacts["Impact/Explosion VFX"]
            Fog["Fog of War Overlay"]
            HUD["HUD Layer"]
            Minimap["Minimap Overlay"]
        end
    end

    Simulation["TankArenaSimulation"] -->|"snapshot"| TankArenaScene
    TankArenaScene --> Camera
    Camera --> Layers
```

## Render Pipeline Per Frame

```mermaid
flowchart TD
    Frame["SKScene.update()"] --> Mode{"Network mode?"}
    Mode -->|"Solo / Host"| AdvanceSim["Advance simulation tick"]
    Mode -->|"Client"| ApplySnapshot["Apply latest<br/>network snapshot"]

    AdvanceSim --> GetSnapshot["Get snapshot"]
    ApplySnapshot --> GetSnapshot

    GetSnapshot --> UpdateTanks["Update tank sprites<br/>(position, rotation, animation)"]
    UpdateTanks --> UpdateProjectiles["Update projectile sprites<br/>(pool management)"]
    UpdateProjectiles --> UpdateImpacts["Update impact VFX<br/>(pool management)"]
    UpdateImpacts --> UpdatePickups["Update pickup sprites<br/>(visibility, bobbing)"]
    UpdatePickups --> UpdateMines["Update mine sprites<br/>(arming pulse, armed state)"]
    UpdateMines --> UpdateFog["Update fog of war<br/>(tile visibility overlay)"]
    UpdateFog --> UpdateEffects["Update effects<br/>(smoke, radar, artillery markers)"]
    UpdateEffects --> UpdateCamera["Update camera<br/>(follow tank, lead offset)"]
    UpdateCamera --> UpdateMinimap["Render minimap"]
    UpdateMinimap --> UpdateHUD["Update HUD elements"]
```

## Object Pooling

High-frequency transient objects (projectiles, impacts) use object pools to avoid allocation churn:

```mermaid
flowchart LR
    subgraph Pool["Object Pool"]
        direction TB
        Active["Active sprites<br/>(visible, positioned)"]
        Inactive["Inactive sprites<br/>(hidden, parked)"]
    end

    NeedSprite["Need new sprite"] --> CheckPool{"Inactive<br/>available?"}
    CheckPool -->|"Yes"| Reuse["Reuse from pool<br/>→ make visible"]
    CheckPool -->|"No"| Create["Create new SKSpriteNode<br/>→ add to pool"]
    Reuse --> Active
    Create --> Active

    DoneWithSprite["Sprite no longer needed"] --> Hide["Hide + reset<br/>→ move to Inactive"]
    Hide --> Inactive
```

This eliminates per-frame node creation/destruction for projectiles and explosions.

## Tank Rendering

Each tank is a composite of multiple sprite layers:

```mermaid
graph TB
    subgraph TankComposite["Tank Composite Node"]
        TrackL["Left Track<br/>sprite"]
        TrackR["Right Track<br/>sprite"]
        Hull["Hull Sprite<br/>(color-coded)"]
        Turret["Turret/Weapon<br/>sprite"]
        HealthBar["Health Bar<br/>(overlay)"]
        NameLabel["Player Name<br/>label"]
    end

    Hull -->|"rotates with"| HullAngle["Hull angle"]
    Turret -->|"rotates with"| TurretAngle["Turret angle"]
    TrackL -->|"animates with"| Speed["Tank speed"]
    TrackR -->|"animates with"| Speed
```

### Visual Loadout System

Tank visuals are resolved through the archetype catalog:

```
TankClass (light/medium/heavy) + PlayerColor (A/B/C/D)
    → TankVisualLoadout
        → hull sprite path
        → weapon sprite path
        → track sprite paths (left + right)
```

## Camera System

The camera follows the local player's tank with predictive lead:

```mermaid
flowchart TD
    TankPos["Tank position"] --> Lead["Add velocity-based<br/>lead offset"]
    Lead --> Smooth["Smooth interpolation<br/>toward target"]
    Smooth --> Zoom["Apply speed-based zoom<br/>(zoom out when fast)"]
    Zoom --> Clamp["Clamp to map bounds"]
    Clamp --> Camera["Set camera position + scale"]
```

- **Lead offset**: Camera shifts in the direction of movement so the player sees more of where they're going
- **Speed zoom**: Camera pulls back slightly at higher speeds for better situational awareness
- **Smooth following**: Position interpolates to avoid jarring snaps

## Fog of War Rendering

```mermaid
flowchart TD
    VisTiles["Visible tile set<br/>(from simulation)"] --> ForEachTile["For each map tile"]
    ForEachTile --> Check{"Is tile visible?"}
    Check -->|"Yes"| Show["Full brightness<br/>(alpha = 0)"]
    Check -->|"Explored"| Dim["Dimmed overlay<br/>(alpha = 0.5)"]
    Check -->|"Never seen"| Dark["Full black overlay<br/>(alpha = 1.0)"]

    Show --> Render["Render fog overlay grid"]
    Dim --> Render
    Dark --> Render
```

The fog overlay is a grid of semi-transparent black tiles that cover the map. Their alpha values are updated per frame based on the simulation's visibility data for the local player.

## Terrain Rendering

The map is rendered as a grid of tiles at the base layer:

| Tile Type | Visual | Speed Effect |
|---|---|---|
| Ground A/B/C | Grass texture variants | 1.0× |
| Wall | Solid block with shadow | Impassable |
| Road | Paved surface | 1.3× |
| Mud | Dark terrain | 0.5× |
| Water | Animated blue tiles | 0.15× |
| Bridge | Wood planks over water | 1.0× |

Walls are rendered with ambient occlusion shadows and texture variety for visual depth.

## Environment Decoration

The scene adds non-gameplay decorative elements:

- **Buildings**: Multi-tile structures placed during map generation
- **Trees**: Scattered on ground tiles for visual variety
- **Debris**: Small props near walls and roads
- **Water effects**: Animated overlay on water tiles
- **Tread marks**: Fading trail sprites left behind moving tanks

## Impact and Explosion VFX

Impacts are pooled sprites with frame-based animation:

| Impact Type | Visual |
|---|---|
| Bullet | Small spark flash |
| Cannon | Medium explosion frames |
| Ricochet | Angled spark with directional trail |
| Explosion | Multi-frame fire animation |
| Mine Detonation | Large expanding blast |
| Nuke | Full-screen flash + massive explosion |
| Artillery | Sequential impact markers |

## Minimap

`TankArenaMinimap` renders a scaled-down view of the arena in the corner:

```mermaid
graph TB
    subgraph Minimap["Minimap (273 lines)"]
        TerrainMini["Terrain pixels<br/>(color-coded tiles)"]
        FogMini["Fog overlay<br/>(dimmed unseen areas)"]
        PlayerDot["Local player dot<br/>(green)"]
        EnemyDots["Enemy dots<br/>(red, visible only)"]
        GhostDots["Ghost dots<br/>(fading red)"]
        PickupDots["Pickup dots<br/>(colored by type)"]
        MineDots["Mine dots<br/>(gray → orange)"]
    end
```

The minimap respects fog of war — enemies are only shown when visible or as fading ghost positions.

## Network Mode Differences

The scene operates in three modes with different rendering strategies:

| Mode | Simulation | Input Source | Snapshot Source |
|---|---|---|---|
| Solo | Local authoritative | Keyboard/mouse | Direct from simulation |
| Host | Local authoritative + broadcast | Keyboard/mouse + network | Direct from simulation |
| Client | Predicted + rollback | Keyboard/mouse (predicted) | Network snapshots |

In client mode, the scene maintains a jitter buffer and interpolates between received snapshots for smooth rendering despite network latency.
