# Architecture Overview

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

Incursion follows a layered architecture with strict separation between game logic, rendering, networking, and UI. The codebase is organized into four primary modules.

## Layer Diagram

```mermaid
graph TB
    subgraph SwiftUI["SwiftUI Layer (App)"]
        direction LR
        A1["IncursionApp"]
        A2["TankArenaGameView"]
        A3["TankArenaLobbyView"]
        A4["TankArenaLobbyState"]
        A5["GameCenterManager"]
        A6["EditorDocumentView"]
        A7["ValidationPanelView"]
    end

    subgraph SpriteKit["SpriteKit Layer (Renderer)"]
        direction LR
        R1["TankArenaScene"]
        R2["TankArenaMinimap"]
        R3["PlayScene"]
        R4["EditorScene"]
        R5["PlayCanvasView"]
        R6["EditorCanvasView"]
        R7["RenderPalette"]
    end

    subgraph Simulation["Simulation Layer (Game)"]
        direction LR
        G1["TankArenaSimulation"]
        G2["TankArenaConfig"]
        G3["TankArenaMapGenerator"]
        G4["TankArenaBotAI"]
        G5["TankArenaCombat"]
        G6["TankArenaPathfinding"]
        G7["TankArenaTypes"]
    end

    subgraph Network["Network Layer (Game)"]
        direction LR
        N1["TankArenaNetworkSession"]
        N2["TankArenaNetworkMessages"]
        N3["TankArenaMessageSerializer"]
    end

    subgraph Data["Data Layer (Editor)"]
        direction LR
        D1["RTSMap"]
        D2["RTSMapDocument"]
        D3["EditorState"]
        D4["UTType+RTSMap"]
    end

    SwiftUI --> SpriteKit
    SpriteKit --> Simulation
    SpriteKit --> Network
    SwiftUI --> Data
    Network --> Simulation
```

## Module Responsibilities

### App Layer (`Sources/App/`)
The SwiftUI entry point and UI chrome. Manages window lifecycle, lobby flow, Game Center authentication, and bridges SwiftUI state to SpriteKit scenes.

| File | Lines | Responsibility |
|---|---|---|
| `IncursionApp.swift` | 13 | `@main` app entry, Game Center auth on launch |
| `TankArenaGameView.swift` | 374 | Match/lobby phase switching, in-match scoreboard overlay |
| `TankArenaLobbyView.swift` | 505 | Lobby UI — class selection, ready state, bot config |
| `TankArenaLobbyState.swift` | 468 | Lobby state machine, matchmaking, Game Center invite handling |
| `GameCenterManager.swift` | 74 | Game Center authentication and player identity |
| `EditorDocumentView.swift` | 231 | Map editor SwiftUI wrapper with toolbar and tool palettes |
| `ValidationPanelView.swift` | 39 | Map validation error display panel |

### Game Layer (`Sources/Game/`)
Pure game logic with no rendering dependencies. The simulation is fully deterministic and tick-based, enabling network replay and prediction.

| File | Lines | Responsibility |
|---|---|---|
| `TankArenaSimulation.swift` | 1690 | Central simulation engine — tick advancement, physics, state |
| `TankArenaConfig.swift` | 309 | All tuning constants: class stats, physics, match rules |
| `TankArenaMapGenerator.swift` | 506 | Procedural BSP map generation with connectivity guarantees |
| `TankArenaBotAI.swift` | 448 | State-machine AI with patrol/engage/retreat/pursue behaviors |
| `TankArenaCombat.swift` | 91 | Damage falloff, directional armor, ricochet math |
| `TankArenaPathfinding.swift` | 294 | A* pathfinding with path smoothing and LOS checks |
| `TankArenaTypes.swift` | 325 | Core value types — vectors, tiles, tank state, snapshots |
| `TankArenaNetworkSession.swift` | 975 | GameKit match delegate, message routing, rate limiting |
| `TankArenaNetworkMessages.swift` | 121 | Message types and PropertyList + LZ4 serialization |
| `TankArenaArchetypes.swift` | 146 | Tank visual loadout mapping (class + color → sprites) |
| `TankAssetManifest.swift` | 156 | Codable asset manifest for runtime sprite resolution |
| `GameSimulation.swift` | 1630 | Legacy RTS simulation (not used in Tank Arena) |

### Renderer Layer (`Sources/Renderer/`)
SpriteKit scenes that consume simulation snapshots and produce visual output. No game logic lives here.

| File | Lines | Responsibility |
|---|---|---|
| `TankArenaScene.swift` | 2782 | Main arena renderer — tanks, projectiles, terrain, effects |
| `TankArenaMinimap.swift` | 272 | Minimap overlay with fog-of-war, player dots, pickups |
| `PlayScene.swift` | 1509 | Legacy RTS game renderer |
| `EditorScene.swift` | 368 | Map editor SpriteKit scene with drag/select/paint |
| `PlayCanvasView.swift` | 121 | NSViewRepresentable bridge for play scenes |
| `EditorCanvasView.swift` | 52 | NSViewRepresentable bridge for editor scene |
| `RenderPalette.swift` | 67 | Color constants for terrain, factions, resources |

### Editor Layer (`Sources/Editor/`)
Document-based map editor with undo/redo support and a custom file format (`.rtsmap`).

| File | Lines | Responsibility |
|---|---|---|
| `RTSMap.swift` | 236 | Map data model — terrain grid, objects, validation |
| `RTSMapDocument.swift` | 242 | ReferenceFileDocument with full undo/redo |
| `EditorState.swift` | 35 | @Observable editor UI state (tool, tile, selection) |
| `UTType+RTSMap.swift` | 5 | Custom UTType declaration for `.rtsmap` files |

## Data Flow

```mermaid
sequenceDiagram
    participant User
    participant LobbyView
    participant LobbyState
    participant NetworkSession
    participant GameCenter
    participant GameView
    participant TankArenaScene
    participant Simulation
    participant BotAI

    User->>LobbyView: Select class, ready up
    LobbyView->>LobbyState: Update state
    LobbyState->>NetworkSession: Send lobby ready message
    NetworkSession->>GameCenter: GKMatch relay

    Note over LobbyState: All players ready
    LobbyState->>NetworkSession: Send start match message
    LobbyState->>GameView: Phase → inMatch

    GameView->>TankArenaScene: Create scene
    TankArenaScene->>Simulation: Initialize with seed + config

    loop Every Frame (60 FPS)
        User->>TankArenaScene: Input (WASD, mouse, click)
        TankArenaScene->>Simulation: Apply input
        TankArenaScene->>NetworkSession: Send input message
        Simulation->>BotAI: Compute bot inputs
        BotAI->>Simulation: Bot input states
        Simulation->>Simulation: Advance tick
        Simulation->>TankArenaScene: Return snapshot
        TankArenaScene->>TankArenaScene: Render frame
    end

    Note over Simulation: Kill target reached
    Simulation->>TankArenaScene: Game over snapshot
    TankArenaScene->>GameView: Match ended
    GameView->>LobbyView: Show scoreboard → lobby
```

## Concurrency Model

The project uses Swift 6 strict concurrency. Key isolation boundaries:

```mermaid
graph LR
    subgraph MainActor["@MainActor"]
        UI["SwiftUI Views"]
        LobbyState["LobbyState"]
        EditorState["EditorState"]
        GCM["GameCenterManager"]
    end

    subgraph Sendable["Sendable Value Types"]
        Types["TankArenaTypes"]
        Config["TankArenaConfig"]
        Messages["NetworkMessages"]
        Snapshot["TankArenaSnapshot"]
    end

    subgraph Nonisolated["Nonisolated"]
        Sim["Simulation (class)"]
        BotAI["BotAI (enum)"]
        Combat["Combat (enum)"]
        Pathfinder["Pathfinder (enum)"]
        MapGen["MapGenerator (enum)"]
    end

    UI -->|"reads"| Snapshot
    UI -->|"sends"| Messages
    Sim -->|"produces"| Snapshot
    Sim -->|"uses"| Config
```

- **All SwiftUI views and state objects** are `@MainActor`-isolated
- **Simulation types** (`TankArenaTypes`, `TankArenaConfig`, `TankArenaSnapshot`) are `Sendable` value types
- **Stateless logic** (`TankArenaBotAI`, `TankArenaCombat`, `TankArenaPathfinder`, `TankArenaMapGenerator`) are enums with static functions — inherently thread-safe
- **`TankArenaNetworkSession`** is a class conforming to `GKMatchDelegate`, running on GameKit's callback queue with message routing to the main actor
