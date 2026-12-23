# Incursion 2

Incursion 2 is a tactical tank game for macOS 15 and later. Scout the riverbanks,
pick a crossing and use cover while your cannon reloads. Drive against bots or
play a match with friends through Game Center.

![The Vanguard faces a Juggernaut at the center bridge in River Valley.](Docs/Playtest/River-Valley.png)

## Play on a Mac

The invitation-only beta is listed as **Incursion 2 – The Crossing** in
[TestFlight](https://testflight.apple.com/). With an invitation, open the link
on your Mac, install the game and look for **Incursion 2** in Applications.
You can also [build from this source](#build-and-play).

| In the lobby | What you can play |
| --- | --- |
| The Crossing | Solo practice or a skirmish on the new maps |
| Deploy Solo | Full matches against bots, including objectives and abilities |
| Training Range | Guided lessons with stationary targets |
| Play With Friends | Game Center multiplayer in the signed build |

## Play The Crossing

Choose **The Crossing** in the Mac lobby to explore the new 3D battlefields solo.
Press **1** for River Valley, **2** for Canyon Pass or **3** for the original range.
Use **M** to mark a route or change your starting point, **Tab** to switch tanks,
and **B** to face bots. The Vanguard reloads in 7.5 seconds and the Juggernaut in 10.

![A Juggernaut skirmish on the Canyon Pass railway.](Docs/Playtest/Canyon-Pass.png)

The [standalone demo and editable Blender models](BridgeStudy/README.md) are also
available separately. On an Apple silicon Mac with the tools below installed, run
`bash BridgeStudy/build.sh` and open `BridgeStudy/Play The Crossing.command`.

## Current battlefield

- Godot Forward+ / Metal battlefield with authored class models, independently traversing
  turrets, cannon recoil, animated treads, cliffs, concrete cover and pillboxes.
- Angled camera follows the player and supports scrolling to zoom.
- 64 × 64 River Valley and Canyon Pass battlefields, with short (10 kills / 12 minutes)
  or strategic (50 kills / 30 minutes) rounds. Spawn areas stay outside pillbox range.
- Existing slow tank handling, class reloads, bots, mines, smoke, radar, artillery,
  capture rules, positional audio, and health/reload HUD.
- Unexplored terrain stays black. Explored terrain is remembered and dimmed when
  out of sight; enemies and new changes require current visibility.

The battlefield uses authored armor surfaces, blended terrain materials, animated
water, tread effects and layered tank audio. Cached lobby portraits show the actual
3D class models. Training includes six core actions plus class-specific ability
practice with stationary, non-firing targets.
The native SwiftUI lobby now launches an actual Godot match window. Swift keeps
the combat and Game Center authority; Godot owns presentation and input. Rendering
and audio suspend when the battlefield loses focus. Solo also pauses; an online
host continues simulation and networking. Shells stop at solid cover without
ricocheting, including fast shots and barrels adjacent to walls.

See the [engine decision](Docs/EngineDecision.md),
[controlled comparisons](Benchmarks/Results/Comparison.md), and
[integration notes](GodotGame/README.md). The RealityKit and SpriteKit renderers
remain reference implementations. The splash artwork remains the visual target;
delivered assets and remaining acceptance are recorded in the
[implementation status](implementation-status.md).

## Build and play

Incursion 2 has its own Git history, Xcode project and bundle identifier
`com.welshofer.incursion2`. Building it does not require Incursion 1.

Requires macOS 15 or later, Xcode, XcodeGen and Godot 4.7.2.
[Prepare the local Godot runtime](GodotGame/README.md#runtime-setup), then run:

```sh
xcodegen generate
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 \
  -configuration Debug -derivedDataPath DerivedData/Local \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

Open `Incursion2.xcodeproj` in Xcode and run the Incursion2 scheme, or
launch `DerivedData/Local/Build/Products/Debug/Incursion2.app`.
Choose **Deploy Solo** to play against bots, or **Training Range** to practice.

Development builds bundle the Godot editor runtime. The
[TestFlight build](Distribution/README.md#sign-for-testflight) uses the Godot
release template and supports Game Center in **Play With Friends**. Local packages
are for solo testing. See [implementation status](implementation-status.md) for
the remaining two-Mac multiplayer checks.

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
| F3 | Rendering/input diagnostics |

Capture a pillbox by reducing its health to zero; the player landing the final hit
takes ownership and it rebuilds after five seconds. Mines arm shortly after
placement and can damage their owner.

## Validation and multiplayer

```sh
bash Scripts/verify.sh --derived-data DerivedData/Verification
```

Run from the repository root after preparing the pinned Godot runtime. This is the
same entry point used by CI: it generates/builds the app and imports assets, runs
all `GodotGame/tests/*_tests.gd` in separate headless processes, discovers Python
tests in `Scripts/tests` and `Benchmarks/scripts`, then runs the native suite.
It stops on failed commands or Godot script/parse errors, including errors reported
with a zero exit status. Each run retains logs, an executed-stage table and the
discovered/executed Godot suite lists under `Benchmarks/.logs/verify/run.*`.
Use `--logs DIRECTORY` to select another log parent; `GODOT_EXECUTABLE` can select
an existing Godot 4.7.2 runtime. Graphical capture scripts, listening, signing and
two-Mac acceptance remain separate and are not established by a headless pass.


The test suite covers inherited combat, networking serialization, interpolation,
fog visibility, collision, and the new camera/input/spawn safety regressions.
The bridge integration test launches the bundled Godot process headlessly and
checks real movement, turret alignment, firing, mines, visibility and focus pause.
F3 in the battlefield shows rendering update rate, physical viewport dimensions,
camera width and input coordinates. This is not a displayed-frame timing measure.

Game Center networking code is carried forward, but multiplayer requires its own
Incursion 2 App Store Connect/Game Center configuration and a signed build. Online
matches have not yet been validated for this new bundle. Solo play works locally.

The [documentation index](Docs/README.md) separates current Incursion 2 guides
from inherited Incursion 1 references.
