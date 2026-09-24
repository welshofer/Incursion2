# Project Structure

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

## Directory Tree

```
incursion/
├── Docs/                              # Documentation
│   ├── README.md                      # Project overview and doc index
│   ├── Architecture.md                # System architecture
│   ├── GameSimulation.md              # Simulation engine details
│   ├── Networking.md                  # Multiplayer networking
│   ├── Rendering.md                   # SpriteKit rendering
│   ├── MapGeneration.md               # Procedural map generation
│   ├── BotAI.md                       # AI opponent system
│   ├── AssetPipeline.md               # Sprite manifest generation
│   ├── MapEditor.md                   # Map editor documentation
│   ├── Configuration.md               # Game tuning constants
│   ├── DataTypes.md                   # Core type reference
│   ├── ProjectStructure.md            # This file
│   └── TankArenaV1Backlog.md          # V1 product backlog
│
├── Sources/
│   ├── App/                           # SwiftUI entry point and UI
│   │   ├── IncursionApp.swift         #   @main app entry (13 lines)
│   │   ├── TankArenaGameView.swift    #   Match/lobby phase switching (374 lines)
│   │   ├── TankArenaLobbyState.swift  #   Lobby state machine (468 lines)
│   │   ├── TankArenaLobbyView.swift   #   Lobby UI (505 lines)
│   │   ├── GameCenterManager.swift    #   Game Center auth (74 lines)
│   │   ├── EditorDocumentView.swift   #   Map editor UI wrapper (231 lines)
│   │   └── ValidationPanelView.swift  #   Map validation display (39 lines)
│   │
│   ├── Game/                          # Pure game logic (no rendering)
│   │   ├── TankArenaSimulation.swift  #   Tick-based simulation engine (1690 lines)
│   │   ├── TankArenaConfig.swift      #   All tuning constants (309 lines)
│   │   ├── TankArenaMapGenerator.swift#   Procedural BSP map gen (506 lines)
│   │   ├── TankArenaBotAI.swift       #   State-machine bot AI (448 lines)
│   │   ├── TankArenaCombat.swift      #   Damage/armor/ricochet math (91 lines)
│   │   ├── TankArenaPathfinding.swift #   A* with path smoothing (294 lines)
│   │   ├── TankArenaTypes.swift       #   Core value types (325 lines)
│   │   ├── TankArenaNetworkSession.swift # GameKit network layer (975 lines)
│   │   ├── TankArenaNetworkMessages.swift # Message serialization (121 lines)
│   │   ├── TankArenaArchetypes.swift  #   Visual loadout catalog (146 lines)
│   │   ├── TankAssetManifest.swift    #   Asset manifest Codable model (156 lines)
│   │   └── GameSimulation.swift       #   Legacy RTS simulation (1630 lines)
│   │
│   ├── Renderer/                      # SpriteKit rendering
│   │   ├── TankArenaScene.swift       #   Main arena renderer (2782 lines)
│   │   ├── TankArenaMinimap.swift     #   Minimap overlay (272 lines)
│   │   ├── PlayScene.swift            #   Legacy RTS renderer (1509 lines)
│   │   ├── EditorScene.swift          #   Map editor scene (368 lines)
│   │   ├── PlayCanvasView.swift       #   NSViewRepresentable bridge (121 lines)
│   │   ├── EditorCanvasView.swift     #   Editor NSViewRepresentable (52 lines)
│   │   └── RenderPalette.swift        #   Color constants (67 lines)
│   │
│   └── Editor/                        # Map editor data model
│       ├── RTSMap.swift               #   Map data structure (236 lines)
│       ├── RTSMapDocument.swift       #   Document model + undo (242 lines)
│       ├── EditorState.swift          #   Observable editor state (35 lines)
│       └── UTType+RTSMap.swift        #   Custom file type (5 lines)
│
├── Resources/
│   └── Sprites/
│       ├── TankArena/                 # All tank arena assets
│       │   ├── 2d-battle-tank-game-assets/    # Tank sprites
│       │   │   └── PNG/
│       │   │       ├── Hulls_Color_{A,B,C,D}/ # Hull sprites per color
│       │   │       ├── Weapon_Color_{A,B,C,D}/ # Turret sprites per color
│       │   │       ├── Weapon_Color_*_256X256/  # Hi-res turret atlases
│       │   │       ├── Tracks/                  # Track pair sprites
│       │   │       └── Effects/                 # VFX sprites + sequences
│       │   ├── battle-location-top-down-2d-tileset-pack/
│       │   │   └── PNG/
│       │   │       ├── Tiles/         # Ground, road, water tiles
│       │   │       ├── Blocks/        # Wall tiles
│       │   │       ├── Buildings/     # Building sprites
│       │   │       ├── Props/         # Small environment objects
│       │   │       ├── Hedges/        # Vegetation
│       │   │       └── Decor_Tiles/   # Ground overlays
│       │   ├── objects-and-items-for-2d-tank-game/
│       │   │   └── PNG/
│       │   │       ├── Bonus_Items/   # Pickup sprites
│       │   │       ├── Decor_Items/   # Props
│       │   │       └── Bombs/         # Mine sprites + sequences
│       │   ├── top-down-tank-game-user-interface/
│       │   │   └── PNG/               # UI element groups
│       │   ├── Icons/                 # Pickup/ability icons
│       │   ├── SFX/                   # Sound effects
│       │   └── tank_arena_manifest.json  # Generated asset index
│       └── Warrior/                   # Legacy RTS warrior sprites
│
├── Scripts/
│   ├── generate_tank_asset_manifest.py  # Asset manifest generator
│   └── generate_warrior_sprites.py      # Warrior sprite compositing
│
├── Incursion.xcodeproj/              # Generated Xcode project
├── Incursion.entitlements            # Game Center entitlement
├── project.yml                       # XcodeGen project definition
├── .gitignore                        # Build artifacts, DS_Store
└── firebase-debug.log                # Firebase debug output
```

## Line Count Summary

| Module | Files | Lines | % of Total |
|---|---|---|---|
| App | 7 | 1,704 | 12.1% |
| Game | 12 | 6,691 | 47.5% |
| Renderer | 7 | 5,171 | 36.7% |
| Editor | 4 | 518 | 3.7% |
| **Total** | **30** | **14,084** | **100%** |

```mermaid
pie title Source Code Distribution
    "Game Logic" : 6691
    "Renderer" : 5171
    "App/UI" : 1704
    "Editor" : 518
```

## Largest Files

| File | Lines | Description |
|---|---|---|
| `TankArenaScene.swift` | 2,782 | Main arena renderer |
| `TankArenaSimulation.swift` | 1,690 | Simulation engine |
| `GameSimulation.swift` | 1,630 | Legacy RTS sim (unused in arena) |
| `PlayScene.swift` | 1,509 | Legacy RTS renderer |
| `TankArenaNetworkSession.swift` | 975 | Network layer |

## Build Configuration

### `project.yml` (XcodeGen)

```yaml
name: Incursion
settings:
  base:
    SWIFT_VERSION: 6.0
    MACOSX_DEPLOYMENT_TARGET: 14.0
    PRODUCT_BUNDLE_IDENTIFIER: com.welshofer.incursion
    MARKETING_VERSION: 0.1.0
```

**Key settings:**
- **Swift 6.0** with strict concurrency checking
- **macOS 14.0** minimum deployment target
- **Automatic code signing** with team QGNJVQUKK7
- **Game Center entitlement** enabled

### Resource Handling

Tank arena sprites are bundled as a **folder reference** (not individual file references):
```yaml
- path: Resources/Sprites/TankArena
  type: folder
  buildPhase: resources
```

This preserves the directory structure at runtime, allowing path-based sprite resolution from the manifest.

### Document Type

The app registers as an editor for `.rtsmap` files:
- UTType: `com.welshofer.incursion.rtsmap`
- Conforms to: `public.json`
- Handler rank: Owner

## Dependencies

The project has **zero external dependencies**. All functionality is built using Apple frameworks:

| Framework | Usage |
|---|---|
| SwiftUI | App UI, lobby, scoreboard |
| SpriteKit | Game rendering, editor |
| GameKit | Multiplayer networking, Game Center |
| Foundation | Data types, serialization, compression |

## Git Branch Structure

| Branch | Purpose |
|---|---|
| `main` | Stable release branch |
| `feat/water-mines-destruction-vfx` | Current: water/bridge terrain, mines, tank destruction VFX |
| `claude/improve-sprite-depth-*` | Wall tile visual improvements |
| `feat/projectile-trails-and-reload-balancing` | Tracer trails, reload balance |
