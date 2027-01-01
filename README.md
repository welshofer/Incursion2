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

## Play The Crossing

Free Drive opens directly at the center bridge in River Valley. You're driving the
blue Vanguard. Move with **W / S**, steer with **A / D**, aim the turret with
the mouse and click to fire. Target tanks hold their positions in Free Drive.
Neutral turrets guard the approaches and will fire if they see you. Press
**B** to start a live battle with bots, or press **Esc** and choose
**Lobby / Friends** to set up a match.

| In Free Drive or its skirmish | Action |
| --- | --- |
| 1 / 2 / 3 | River Valley, Canyon Pass, original bridge range |
| Tab | Open the field map, place a waypoint or choose a starting route |
| N | Next route |
| T | Change tank |
| B | Start a battle or return to Free Drive |
| R | Restart the round |
| F | Hide or show instruments |

These are the default shortcuts. If you assign one to another control, your
binding takes priority. Press **Esc** in Free Drive or a skirmish for field
commands, including **Switch Sides** after a battle. You can also click a field
or starting route on the field map. Changing the tank, route, field or battle
mode starts a fresh round.
In full matches the map lets you set a waypoint while the host controls the battlefield.

In **Play Solo** and **Play With Friends**, every tank starts in a different
corner, at least 42 tiles from its nearest opponent. In a **B** skirmish you
start on the approach to your selected crossing. Even on the small bridge map,
opponents start beyond cannon range. You have time to pick a route and set a
mine before making contact.

| In the lobby | What you can play |
| --- | --- |
| Play Solo | A scored match against bots |
| Play With Friends | Game Center multiplayer in the signed build |
| Free Drive | Practice, change routes or press B for a skirmish |
| Training | Guided lessons with stationary targets |

When someone reaches the kill target or time runs out, all hits from that
simulation tick count. The player with the most kills wins. A tie for the
lead is a draw, regardless of deaths or turret defenses.

The Scout reloads in **5 seconds**, the Vanguard in **7.5** and the Juggernaut
in **10**. Their special abilities are smoke, radar and artillery respectively.

Watch the cannon, ability and mine panels when you
press a control. **SENT** means the game is waiting for the host. **FIRED**,
**ACTIVE** and **PLACED** confirm what happened. **RELOAD** means the shot
didn't fire. Tap again when the gun is ready, or hold fire to shoot on each
reload. The barrel can still be turning when a shot leaves the tank.

### Try a flank in Build 8

Drive nose-first into a duel. Back away while the other tank reloads so
your thickest armor still faces its gun. If you can get alongside, aim at
the **back end of the hull**. A close Vanguard shot into the same flank
can deal **25 HP near the nose, 32 in the middle and 39 near the engine**.
A centered shot from directly behind deals 40. Turning your turret leaves
the armor facing the same way.

In **Training**, return to the gold marker and try both stationary
Vanguards. Watch their health bars and the **FRONT ARMOR** or **REAR
ARMOR** label by your own tank. A red diamond marks visible cover in the
barrel's path. You can still fire into fog. A blind hit stays unconfirmed.

![A Scout approaching the central quarry road in Canyon Pass.](Docs/Playtest/Canyon-Pass.png)

The [Blender sources and standalone study](BridgeStudy/README.md) are available
separately. Use the Incursion2 scheme for the complete game.

## Current battlefield

- Godot Forward+ / Metal battlefield with authored class models, independently traversing
  turrets, cannon recoil, animated treads, cliffs, concrete cover and pillboxes.
- Angled camera follows the player and supports scrolling to zoom.
- 64 × 64 River Valley and Canyon Pass battlefields, with short (10 kills / 12 minutes)
  or strategic (50 kills / 30 minutes) rounds. Spawn areas stay outside pillbox range.
- Deliberate tank handling, class reloads, bots, mines, smoke, radar, artillery,
  capture rules, positional audio, and health/reload HUD.
- Unexplored terrain stays black. Explored terrain is remembered and dimmed when
  out of sight; enemies and new changes require current visibility.

The battlefield uses authored armor surfaces, blended terrain materials, animated
water, tread effects and layered tank audio. Cached lobby portraits show the actual
3D class models. Training includes a firing lane, mine placement,
turret capture and class-specific ability practice with stationary targets.
The native SwiftUI lobby now launches an actual Godot match window. Swift keeps
combat and Game Center authority. Godot owns presentation and input. Rendering
and audio suspend when the battlefield loses focus. Solo also pauses. An online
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
Press **B** to play against bots. **Esc → Lobby / Friends** opens match setup.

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
| M | Drop a mine behind the hull. Start with three per life. |
| Scroll | Zoom camera |
| Tab | Field map and waypoints |
| C | Inspect the battlefield or return to the tank |
| Esc | Pause/settings |
| F3 | Rendering/input diagnostics |

## Holding a crossing

Each large map has four neutral gun turrets, also called pillboxes. The player
who lands the last hit captures the gun. It takes five seconds to rebuild.
Once it's back, it shoots at enemies in sight and credits the owner for hits.
Rivals can capture it again. Trees can conceal an approach.

In a scored battle, stay within five tiles of your rebuilt turret
for 30 seconds to earn a defense. The countdown pauses if you leave, die
or a visible rival contests the area. A takeover resets it. Defenses appear
separately from kills on the results screen. [See the contested turret
in River Valley](Docs/Playtest/Defense.png). On a rematch, opponents trade
starting positions. In a finished skirmish, press **R** or choose
**Esc → Switch Sides**.

For a quick practice run, press **Esc → Lobby / Friends → Training**. The
first neutral turret is already in view and holds fire. Watch its label
change from **NEUTRAL TURRET** to **YOUR TURRET** when you capture it.

![A captured turret turns toward the opposing Juggernaut during a staged River Valley test.](Docs/Playtest/Turret.png)

Press **M** to lay a mine behind you. Only you can see it. After a third of a second
it can hurt any tank, including yours. Untriggered mines expire after 30 seconds.

Drive over supply cases for health, a shield, a speed boost, ammunition to shorten
an active reload, extra firepower or an area blast. Each large battlefield has
two locations for each of the six power-ups.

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
