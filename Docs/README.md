# Incursion: Tank Arena

**A native macOS tank arena game built with SwiftUI, SpriteKit and GameKit.**

Incursion now opens into River Valley: a 64 × 64 battlefield with new miniature-style artwork, weighted tank movement, slow main-gun reloads, animated treads, destructible cover, concealment, and impassable rock and water. Fog of war hides unexplored ground and preserves dimmed, last-seen terrain. Four tanks compete for ten kills or the highest kill count after twelve minutes; empty slots are filled by bots.

See [Revival build notes](RevivalBuild.md) for the current tuning, controls, validation and online limitations. The older architecture documents describe the pre-revival prototype and are retained as historical references.

## Quick Facts

| Property | Value |
|---|---|
| Platform | macOS 14.0+ |
| Language | Swift 6.0 (strict concurrency) |
| Rendering | SpriteKit |
| Networking | GameKit (Game Center) |
| Build System | XcodeGen (`project.yml`) |
| Bundle ID | `com.welshofer.incursion` |
| Version | 0.1.0 |

## Documentation Index

| Document | Description |
|---|---|
| [Architecture Overview](./Architecture.md) | High-level system architecture, layer diagram, data flow |
| [Game Simulation](./GameSimulation.md) | Deterministic tick-based simulation, physics, combat mechanics |
| [Networking](./Networking.md) | GameKit multiplayer, host-authoritative model, client prediction |
| [Rendering](./Rendering.md) | SpriteKit scene graph, object pooling, fog of war, camera system |
| [Map Generation](./MapGeneration.md) | Procedural BSP-based arena generation, terrain types, connectivity |
| [Bot AI](./BotAI.md) | State machine AI, pathfinding, behavior tree, difficulty tuning |
| [Asset Pipeline](./AssetPipeline.md) | Sprite manifest generation, asset packs, archetype catalog |
| [Map Editor](./MapEditor.md) | RTS map editor, document model, undo/redo system |
| [Configuration](./Configuration.md) | Match rules, class tuning, physics constants, pickup settings |
| [Data Types](./DataTypes.md) | Core type reference — vectors, tiles, tanks, projectiles, snapshots |
| [Project Structure](./ProjectStructure.md) | File tree, module boundaries, build configuration |
| [V1 Backlog](./TankArenaV1Backlog.md) | Product milestones and task breakdown |

## Architecture at a Glance

```mermaid
graph TB
    subgraph App["App Layer"]
        IncursionApp["IncursionApp"]
        Lobby["Lobby View/State"]
        GameView["Game View"]
        GCM["GameCenterManager"]
    end

    subgraph Game["Game Layer"]
        Sim["TankArenaSimulation"]
        Config["TankArenaConfig"]
        MapGen["MapGenerator"]
        BotAI["BotAI"]
        Combat["Combat Math"]
        Pathfinding["A* Pathfinder"]
        Network["NetworkSession"]
        Messages["Message Serializer"]
    end

    subgraph Renderer["Renderer Layer"]
        Scene["TankArenaScene"]
        Minimap["Minimap"]
        PlayCanvas["PlayCanvasView"]
    end

    subgraph Editor["Editor Layer"]
        EditorScene["EditorScene"]
        EditorState["EditorState"]
        MapDoc["RTSMapDocument"]
    end

    IncursionApp --> GameView
    GameView --> Lobby
    GameView --> PlayCanvas
    Lobby --> GCM
    Lobby --> Network
    PlayCanvas --> Scene
    Scene --> Sim
    Scene --> Minimap
    Sim --> Config
    Sim --> MapGen
    Sim --> BotAI
    Sim --> Combat
    Sim --> Pathfinding
    Network --> Messages
    Network --> Sim
```

## Building

```bash
# Generate Xcode project from project.yml
xcodegen generate

# Open in Xcode
open Incursion.xcodeproj

# Build and run (Debug)
# ⌘R in Xcode, or:
xcodebuild -scheme Incursion -configuration Debug build
```

## Game Controls

| Action | Input |
|---|---|
| Forward / reverse | W / S |
| Turn hull | A / D |
| Aim turret | Mouse cursor, or arrow keys with mouse aim disabled |
| Fire | Left click / Space |
| Drop mine | M |
| Activate ability | E |
| Toggle minimap | Tab |

| Pause / settings | Esc (online matches continue) |
