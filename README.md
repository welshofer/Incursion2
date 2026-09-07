# Incursion 2

A standalone macOS tank game exploring a 2.5D battlefield: a fixed, elevated
orthographic camera over a real 3D scene, with deterministic 2D combat underneath.

This repository was copied from the current Incursion 1 working snapshot, including
its latest local changes, on September 6, 2026. It has independent Git history,
an independent Xcode project, and bundle identifier `com.welshofer.incursion2`.
The original `/Users/welshofer/Developer/incursion` project remains separate.

## First playable scene

- RealityKit battlefield with modeled tank hulls, independently traversing turrets,
  moving tread links, stone cover, crates, trees, pillboxes, and recessed water.
- Angled camera follows the player and supports scrolling to zoom.
- 64 × 64 River Valley map with three crossings and four pillbox objectives placed
  outside every spawn's firing range.
- Existing slow tank handling, class reloads, bots, mines, smoke, radar, artillery,
  capture rules, positional audio, and health/reload HUD.
- Unexplored terrain stays black. Explored terrain is remembered and dimmed when
  out of sight; enemies and new changes require current visibility.

The 3D models are original procedural prototype assets. Ground textures, splash
art, audio, and interface styling are inherited starting points. This is the first
playable rendering milestone; textured production models, terrain blending,
water animation, richer effects, and broader performance tuning remain ahead.
The old SpriteKit renderer is retained as a migration reference. The RealityKit
prototype has not met the user's GPU/energy expectations; see the
[engine decision](Docs/EngineDecision.md) and the
[completed controlled comparisons](Benchmarks/Results/Comparison.md). Godot Forward+
is the selected direction for the next playable slice. The normal app now uses
bounded geometry to remove excessive mesh density; its renderer remains RealityKit.

## Build and play

Requires macOS 15 or later and Xcode with the macOS 15+ SDK. Install XcodeGen if
needed, then run from this repository:

```sh
xcodegen generate
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 \
  -configuration Debug -derivedDataPath /tmp/incursion2-derived \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

Open `Incursion2.xcodeproj` in Xcode, select the Incursion2 scheme, and run; or
launch the built app at `/tmp/incursion2-derived/Build/Products/Debug/Incursion2.app`.
Choose **Deploy Solo** to play against bots.

| Control | Action |
| --- | --- |
| W / S | Forward / reverse |
| A / D | Turn hull |
| Mouse / arrow keys | Aim turret |
| Click / Space | Fire |
| E | Smoke (light), radar (medium), artillery (heavy) |
| M | Drop a mine; three per life |
| Scroll | Zoom camera |
| Tab | Show/hide tactical map |
| Esc | Pause/settings |

Capture a pillbox by reducing its health to zero; the player landing the final hit
takes ownership and it rebuilds after five seconds. Mines arm shortly after
placement and can damage their owner.

## Validation and multiplayer

```sh
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 \
  -configuration Debug -derivedDataPath /tmp/incursion2-derived \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

The test suite covers inherited combat, networking serialization, interpolation,
fog visibility, collision, and the new camera/input/spawn safety regressions.
Debug builds log frame delivery, CPU update duration, and simulation versus wall
time under the `com.welshofer.incursion2` / `Performance` logging category.

Game Center networking code is carried forward, but multiplayer requires its own
Incursion 2 App Store Connect/Game Center configuration and a signed build. Online
matches have not yet been validated for this new bundle. Solo play works locally.

Historical Incursion 1 documents under `Docs` describe the inherited baseline;
this README describes the current Incursion 2 milestone. No remote is configured.
