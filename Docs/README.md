# Incursion 2 documentation

Incursion 2 is an independent macOS 15+ project. The native SwiftUI lobby launches
Godot Forward+ over Metal through `GodotMatchBridge`. `TankArenaMatchDriver` owns
the authoritative Swift simulation at 30 Hz; Godot handles presentation and input.
The project and scheme are `Incursion2` in `Incursion2.xcodeproj`, with bundle ID
`com.welshofer.incursion2`. Incursion 1 remains separate and preserved.

## Current guides

| Guide | Use it for |
|---|---|
| [Project overview](../README.md) | Setup, build, play and validation commands |
| [Plan for Builds 8–11](Builds-8-11.md) | Proposed bot, armor, gameplay, performance and release milestones |
| [Build 7 combat baseline](../Benchmarks/Results/Build7Combat.md) | Bot match data and measured front, side and rear damage |
| [Agent instructions](../AGENTS.md) | Repository boundaries and core ownership |
| [Godot runtime](../GodotGame/README.md) | Runtime setup, bridge protocol, assets and verification |
| [Implementation and acceptance status](../implementation-status.md) | Delivered work and remaining acceptance |
| [Distribution](../Distribution/README.md) | Local packages, signed friends builds and acceptance checklists |
| [Engine decision](EngineDecision.md) | Why Godot was selected and subsequent delivery |
| [Art direction](ArtDirection.md) | Visual goals and gameplay constraints |
| [Benchmark guide](../Benchmarks/README.md) | Measurement protocols and their limits |

## Historical Incursion 1 references

These describe the inherited SpriteKit/RTS and revival implementations. Their
build commands, app identity, tuning values and API examples are historical;
use the current guides above for Incursion 2 work. The reference code and project
knowledge are retained for migration and comparison.

| Reference | Historical subject |
|---|---|
| [Architecture](Architecture.md) | Layer diagram and data flow |
| [Game simulation](GameSimulation.md) | Original simulation loop and combat |
| [Networking](Networking.md) | Earlier GameKit replication and prediction model |
| [Rendering](Rendering.md) | SpriteKit scene graph, pooling, fog and camera |
| [Map generation](MapGeneration.md) | Procedural arena generation |
| [Bot AI](BotAI.md) | Earlier state machine and pathfinding |
| [Asset pipeline](AssetPipeline.md) | Sprite-pack manifest generation |
| [Map editor](MapEditor.md) | Legacy RTS document editor |
| [Configuration](Configuration.md) | Earlier match rules and tuning |
| [Data types](DataTypes.md) | Earlier core type reference |
| [Project structure](ProjectStructure.md) | Earlier file tree and build configuration |
| [V1 backlog](TankArenaV1Backlog.md) | Original product milestones |
| [Revival build](RevivalBuild.md) | September 6 SpriteKit revival milestone |
| [Project review](ProjectReview-2026-09-06.md) | Dated pre-successor findings and art proposal |

Historical artwork prompts remain in [RevivalArtPrompts.md](RevivalArtPrompts.md),
[RevivalTerrainPrompts.md](RevivalTerrainPrompts.md) and the review assets. They
record how those assets were generated; they are not instructions for the current
renderer.
