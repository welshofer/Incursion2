# Incursion 2 playable Godot battlefield

This is the active match renderer. `Benchmarks/Godot` is a separate stress fixture.
The native SwiftUI lobby opens this project in a bundled helper window. There is
one authoritative Swift match and no RealityKit scene in the normal match path.

## Runtime setup

Use the official Godot **4.7.2** macOS universal build. The existing local runtime
is `Benchmarks/.tools/Godot.app/Contents/MacOS/Godot` (ignored by Git). For a fresh
checkout, download the archive from the [official Godot download service](https://downloads.godotengine.org/?version=4.7.2&flavor=stable&slug=macos.universal.zip&platform=macos.universal),
extract it into `Benchmarks/.tools`, or set `GODOT_EXECUTABLE` to its executable.

Run `Scripts/build-godot-app.sh` from this repository. It generates Xcode and
builds `DerivedData/Build/Products/Release/Incursion2.app`. Normal Xcode builds
also run `Scripts/bundle-godot.sh`: import assets, check scripts, copy the game,
import caches and runtime into the app, and sign the helper's app identity.
Local unsigned builds use an ad-hoc helper signature.

This first integration bundles the optimized official **editor binary**, running
the game project. It is not an exported release template or a notarized distributable.
The window's DEBUG suffix refers to Godot's game runner, even when Swift is built
in Release. A later packaging pass should produce a release template/PCK and
validate signing for the entire application. Engine and dependency license notices
are bundled under `licenses/`.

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
- `scene_assets.gd`: imports shared bounded meshes/materials from the prototype
  fixture. The twelve hidden templates cover all four colors and three classes.
  The static mesh placement matches `Incursion2Battlefield.generate()`; update the
  asset fixture if the map layout changes. Unknown props remain hidden and changed
  terrain only replaces remembered scenery after it is seen again.
- `terrain.gdshader`: current/explored fog shading directly on opaque terrain/props.
  There are no thousands of transparent fog tiles.
- `effects.gd`: bounded reusable GPU particle and positional audio pools. Ability
  smoke uses continuous GPU emitters; radar and artillery have terrain rings.
- `hud.gd`: health followed by cannon readiness, ability/mine counts, scores, timer,
  tactical map and persistent local settings. Floating health bars follow visible
  tanks; your cannon readiness sits directly below your health. Both tracks have
  the same width, share a left edge and fill left to right, with a constant screen
  size across camera zooms. F3 toggles rendering/input diagnostics.

The bridge limits input messages and keeps at most one snapshot send in flight.
Disconnecting or leaving stops the session and child; a child that loses its native
parent connection exits. The native Return button sends an explicit window
restoration command before activation, preserving the previous window mode. Losing focus stops rendering/audio, clears controls, and
reduces child event polling to 5 Hz. Returning forces a fresh fog/terrain frame.

## Verification

```sh
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 \
  -configuration Debug -derivedDataPath DerivedData \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

`GodotMatchTests` launches the bundled child with `--headless` and drives a real
match over the bridge: movement, hull turn, rendered turret direction, shots, mines,
fog, coordinate projection and focus pause/resume. It also checks the actual HUD
and floating reload-bar values through firing, partial reload and readiness again,
after Swift JSON serialization and Godot decoding. A separate deterministic clock
test compares 120 Hz and 10 Hz callers and checks pause without a catch-up jump.
`TankArenaShellCoverTests` exercises fast rounds, legacy bounce counters, adjacent
muzzle cover, all classes, multiple cover types and unobstructed tank damage.
The rest of the inherited simulation, visibility and protocol suite remains active.

Headless checks do not prove displayed frame pacing or audio quality. Live checks
must cover native lobby/deploy/leave, all viewport edges, mouse aiming after zoom
and resize, effects, focus suspension and a two-player Game Center session.

Runtime log: `~/Library/Application Support/Incursion2/Logs/renderer.log`.
Godot settings/cache: `~/Library/Application Support/Incursion2/Battlefield/`.
Incursion 1 is not modified or used as a build/cache directory.

Live Release mouse, resize and suspension checks are recorded in
[`Benchmarks/Results/PlayableValidation.md`](../Benchmarks/Results/PlayableValidation.md).
