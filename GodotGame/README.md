# Incursion 2 playable Godot battlefield

This is the active match renderer. `Benchmarks/Godot` is a separate stress fixture.
The native SwiftUI lobby opens this project in a bundled helper window. There is
one authoritative Swift match and no RealityKit scene in the normal match path.

## Runtime setup

Use the official Godot **4.7.2** macOS universal build. From the repository root:

```sh
bash Scripts/install-godot.sh
```

The installer pins the version and verifies the archive SHA-256 before installing
`Benchmarks/.tools/Godot.app/Contents/MacOS/Godot` (ignored by Git). Alternatively,
set `GODOT_EXECUTABLE` to an existing matching executable. The
[official download service](https://downloads.godotengine.org/?version=4.7.2&flavor=stable&slug=macos.universal.zip&platform=macos.universal)
is the upstream release reference.

Run `Scripts/build-godot-app.sh` from this repository. It generates Xcode and
builds `DerivedData/Build/Products/Release/Incursion2.app`. Normal Xcode builds
also run `Scripts/bundle-godot.sh`: import assets, check scripts, copy the game,
import caches and runtime into the app, and sign the helper's app identity.
Local unsigned builds use an ad-hoc helper signature.

In TestFlight the helper is `Contents/MacOS/IncursionBattlefield`. It inherits
the app sandbox and opens `Contents/Resources/IncursionBattlefield.pck`.
`launch.gd` enters the stock battlefield by default. For **The Crossing** it
mounts the fixed sibling `Crossing.pck` before loading the scene. The release
runtime disables the editor's command-line project path overrides.

Development builds use the official editor runtime. For a release-template/PCK
build, signed TestFlight friends build, or optional notarized direct solo edition,
see [Distribution/README.md](../Distribution/README.md). The packager strips the
editor/project cache, uses the pinned release runtime and preserves engine license
notices. Game Center multiplayer uses the TestFlight/App Store distribution path.

## Ownership and protocol

- `Sources/Godot/TankArenaMatchDriver.swift`: 30 Hz fixed simulation clock, input
  latching, host/client authority, Game Center snapshots and winner callbacks.
  Visual frame delivery cannot advance or slow the simulation clock. Solo pauses
  when unfocused/in the menu; online authority continues with idle local input.
- `GodotMatchBridge.swift`: one private IPv4 loopback TCP listener on an ephemeral
  port. The child authenticates with a per-launch token and version 1 handshake.
  Newline-delimited JSON frames carry the local player's restricted snapshot,
  changed remembered terrain, a changed base64 64 × 64 fog mask and last-seen
  pillbox state. The same native fog model is used for solo and online clients.
- `battlefield.gd`: mouse/keyboard input at 30 Hz, interpolation of 15 Hz snapshots,
  camera ray/aim conversion, scene lifetime and objective/effect presentation.
  The fixed camera uses a 35-degree elevation and 45-degree azimuth. Default
  horizontal span is 36 tiles; scroll range is 18–64. No dynamic resolution scaling.
- `scene_assets.gd`: imports the terrain fixture and replaces its prototype props
  with shared meshes from `battlefield_models.gd`: beveled armor, detailed tracked
  chassis, irregular stone, masonry, leafy trees and marked supply cases. The
  material atlas derives its palette from the splash artwork; its exact generation
  prompt is saved beside `assets/battlefield-materials-v1.png`.
  Static placement matches `Incursion2Battlefield.generate()`; update the
  asset fixture if the map layout changes. Unknown props remain hidden and changed
  terrain only replaces remembered scenery after it is seen again.
- `terrain.gdshader`: current/explored fog shading directly on opaque terrain/props.
  There are no thousands of transparent fog tiles.
- `effects.gd`: bounded reusable GPU particle and positional audio pools. Ability
  smoke uses continuous GPU emitters; radar and artillery have terrain rings.
  The listener follows the local tank at ground level rather than the elevated
  camera, restoring shot/explosion audibility. A quiet looping engine changes pitch
  with speed, acceleration and pivoting. Nearby enemies can be heard through fog
  within 12 tiles; their audio-only contacts contain eight-way bearings and strength,
  never identities or exact positions. The simulation still restricts visual state.
  Engine rumble has its own persistent volume control and stops on pause/focus loss.
  `engine.wav` and `pickup.wav` are synthesized locally from tones, with no external
  recorded samples.
- `hud.gd`: health followed by cannon readiness, ability/mine counts, scores, timer,
  tactical map and persistent local settings. Floating health bars follow visible
  tanks; your cannon readiness sits directly below your health. Both tracks have
  the same width, share a left edge and fill left to right, with a constant screen
  size across camera zooms. Supply labels explain benefits; authoritative collection
  records drive pickup messages and sounds. Active protection/speed/firepower have
  countdowns. F3 toggles rendering/input diagnostics.

The bridge limits input messages and keeps at most one snapshot send in flight.
Disconnecting or leaving stops the session and child; a child that loses its native
parent connection exits. The native Return button sends an explicit window
restoration command before activation, preserving the previous window mode. The
native lobby is hidden during matches and restored on leave, results or failure.
The native app has one window; Dock/reopen requests return to the active battlefield.
Losing focus stops rendering/audio, clears controls, and
reduces child event polling to 5 Hz. Returning forces a fresh fog/terrain frame.

## Verification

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


`GodotMatchTests` launches the bundled child with `--headless` and drives a real
match over the bridge: movement, hull turn, rendered turret direction, shots, mines,
fog, coordinate projection and focus pause/resume. It also checks the actual HUD
and floating reload-bar values through firing, partial reload and readiness again,
after Swift JSON serialization and Godot decoding. A separate deterministic clock
test compares 120 Hz and 10 Hz callers and checks pause without a catch-up jump.
`TankArenaShellCoverTests` exercises fast rounds, legacy bounce counters, adjacent
muzzle cover, all classes, multiple cover types and unobstructed tank damage. Tank
rounds now travel twice as fast in Incursion 2; Scout/Vanguard/Juggernaut reloads
remain 5/7.5/10 seconds. `TankArenaPickupFeedbackTests` checks all six benefits,
no-benefit cases, event serialization and collector-only feedback.
The battlefield tests verify hidden engine contacts, distance falloff, destruction
and backward-compatible serialization. The actual bundled renderer test checks
listener placement, engine pitch rise/fall, directional playback and suspension.
The rest of the inherited simulation, visibility and protocol suite remains active.

Tank chassis now block one another, including spawn-protected vehicles. Glancing
contacts slide and occupied spawns select nearby free ground. These contacts use
class-sized hull footprints while preserving the existing rounded terrain collider.
`TankArenaVehicleCollisionTests` covers all class pairs, head-on contact, reversing,
glancing against cover, destroyed tanks and occupied respawns.

Cannon shots sweep their full path (including the muzzle) against all authoritative
tanks, pillboxes and solid terrain, independently of fog. The nearest contact wins;
protected tanks and friendly pillboxes stop shells without taking friendly/protected
damage. Shots have a 22-tile gameplay range, including the muzzle offset, and damage
uses actual travelled distance plus tank armor. Range is deliberately independent
of the 10-tile sight radius; it is not a real-world distance conversion.
`TankArenaBlindFireTests` verifies hidden hits and capture, range limits, fast contact
ordering, protected bodies and point-blank kill credit. Snapshot restoration retains
pillbox ownership/health as well as tanks and shells.

Headless checks do not prove displayed frame pacing or audio quality. Live checks
must cover native lobby/deploy/leave, all viewport edges, mouse aiming after zoom
and resize, effects, focus suspension and a two-player Game Center session.

Runtime log: `~/Library/Application Support/Incursion2/Logs/renderer.log`.
Godot settings/cache: `~/Library/Application Support/Incursion2/Battlefield/`.
Incursion 1 is not modified or used as a build/cache directory.

Live Release mouse, resize and suspension checks are recorded in
[`Benchmarks/Results/PlayableValidation.md`](../Benchmarks/Results/PlayableValidation.md).

## New player features and authored content

Choose River Valley or Canyon Pass and short or strategic rounds in the lobby.
Training Range has stationary, non-firing targets, six core actions and class-specific
ability/cooldown practice: eight lessons for Scout/Vanguard and eleven for Juggernaut,
including artillery preview, cancellation and confirmation. Restart training from
the in-game menu. Each class retains its own reload/traverse speed. Heavy artillery
requires choosing and confirming a ground point. The range/aim indicator explains
why a shot is not ready.

Open Escape for rebindable controls and independent HUD sizing. C toggles battlefield
inspection by default; pan with drive/turn keys, return with C. Inspection neither
moves/fires the tank nor moves its audio listener. Explored fog remains in effect.

Authored class models are under `assets/models`. Regenerate models and their native
lobby portraits together from the repository root:

```sh
GODOT_EXECUTABLE="/absolute/path/to/Godot.app/Contents/MacOS/Godot" \
  Scripts/author-tank-assets.sh
```

The pipeline imports assets, runs `tools/author_models.gd` headlessly, then runs
`tools/author_tank_previews.gd` with a real Forward+/Metal context. Preview export
requires a graphical macOS session; it must not use `--headless`. To refresh only
portraits after a material change without rebaking geometry:

```sh
"/absolute/path/to/Godot.app/Contents/MacOS/Godot" --path GodotGame --rendering-driver metal \
  --script "$PWD/GodotGame/tools/author_tank_previews.gd"
```

The three 512 × 312 transparent PNGs in `Resources/Sprites/TankArena/Previews`
photograph the actual baked tanks with one orthographic camera, blue team paint,
the battlefield lighting and resting treads. The shared camera preserves physical
class size differences and keeps the full barrel in frame. Native class cards use
these cached images at 104 points high with no additional screen rotation or live
3D renderer. Export also writes input/image hashes to `manifest.json`;
`TankArenaClassPortraitTests` rejects stale portraits after model/material changes
and checks the packaged image sizes, transparency, framing and cache reuse. Commit
the updated previews and manifest whenever regenerating tank assets.
Shared layouts are regenerated by `Scripts/author-maps.py`. Terrain material maps
and the explosion flipbook have original generation prompts alongside them.
`Scripts/author-audio.py` regenerates original class/impact/reload/diesel/track audio.

`Benchmarks/scripts/run_playable.py` measures this scene with a fixed viewport and
camera, real native simulation, scenery/HUD and effects. It records render cadence
separately from display presentation. Zero GPU timing support is reported as
unavailable; an Instruments trace is retained for GPU/presentation analysis.
