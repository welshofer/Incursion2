# Incursion 2 playable Godot battlefield

This is the active match renderer. `Benchmarks/Godot` is a separate stress fixture.
The native SwiftUI host opens River Valley in a bundled helper window. There is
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
Every play mode mounts the sibling Crossing.pck before loading battlefield.tscn.
Missing field assets stop the launch. The pack mount preserves the main game's
scripts, including the match sound and effects pools. The release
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
- `battlefield.gd` samples steering at 30 Hz and retains fractional elapsed time.
  Taps leave on the next draw update even between samples. Remote tanks blend
  between the normal 15 Hz snapshots. The local hull and turret can lead the
  latest confirmed pose by one turn step. Swift supplies the speed-dependent
  turn limits. Positions always interpolate between collision-tested points.
  The camera uses 47 degrees of elevation, a 27-degree bearing and a 24-tile
  initial horizontal span. Scroll to zoom from 15 to 34 tiles.
- The shared Valley and Fields scripts under [BridgeStudy/Godot](../BridgeStudy/Godot)
  build the landscape from Swift's remembered grid. The same trees, quays,
  water, landmarks, articulated Blender tanks and screen-space mist appear in
  Free Drive, bot battles, training and Game Center matches. The smaller range
  uses its original bridge model.
- The field equipment script displays the rotating turret and wreck, ownership
  rings, six supply badges and a primer that changes color when a mine arms.
  The simulation decides visibility, capture, collection and detonation.
- The older scene fixtures and baked tank models are retained for reference
  tests. Active layout changes belong in the Swift Crossing implementation
  and its two JSON inputs in BridgeStudy/Art.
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
- The native match HUD settings and training feedback feed the compact
  instruments in [match_sights.gd](../BridgeStudy/Godot/match_sights.gd).
  The brass dot follows the gun while it traverses. Tab opens the field chart.
  Esc opens the pause menu, with the lobby action at the top. On a live network
  match, opening a menu idles local controls while the host keeps simulating.

The bridge limits input messages and keeps at most one snapshot send in flight.
Disconnecting or leaving stops the session and child; a child that loses its native
parent connection exits. The native Return button sends an explicit window
restoration command before activation, preserving the previous window mode. The
native lobby is hidden during matches and restored on leave, results or failure.
The native app has one window; Dock/reopen requests return to the active battlefield.
Losing focus stops rendering/audio, clears controls, and
reduces child event polling to 5 Hz. Returning forces a fresh fog/terrain frame.

## Commands and feedback in build 7

Swift advances at 30 Hz and ordinarily sends one fresh snapshot every two
ticks. An action decision can trigger an earlier update. A busy bridge sends
the newest pending snapshot when the current write finishes. The native app
asks macOS to keep its clock responsive while the match runs in the separate
Godot window. Pausing solo, leaving a match or finishing it releases that
request. Multiplayer keeps the clock running for the other players. Normal
Mac sleep is allowed throughout.

Godot samples movement at 30 Hz and sends a tap on the next render update.
For the local player, it previews up to one tick of hull and turret rotation
using the class limits supplied by Swift. Position, collision, fog, shot
direction and damage all come from Swift. The sight checks both the displayed
and authoritative barrels before indicating alignment.

The renderer attaches a match-local ID, observed tick, life number and optional
artillery point to each fire, mine or ability press. The client repeats unconfirmed
taps for at most six ordinary input packets or 200 ms. The host keeps a 64-ID
replay window per human, accepts reordered IDs and rejects commands older than
eight host ticks. A tap during a reload or cooldown cannot cross into readiness.
Movement may survive two missing packets. Trigger, ability and mine edges never
carry forward with it. A sustained trigger can still fire on each class reload.

Only the originating player's restricted full and dynamic views include the
outcome. The instrument flashes SENT, then FIRED, PLACED, ACTIVE or a reason for
rejection. EXPIRED means the host rejected an old request. NO ACK means no
answer arrived within 600 ms. F3 shows local press-to-draw and reply timings.
The firing pose comes from the tick that launched the shell. A large aim error
shows the angle at discharge so a turning shot is distinguishable from a lost tap.

In a scored battle, destroy a turret to capture it. After the rebuild, stay alive
within five tiles for 30 seconds to earn one defense. The clock pauses when away
or challenged by a visible rival. A takeover resets that turret's progress.
Only the owner gets progress details. Defense credit is separate from kills,
time limits and standings. Rematches alternate each opposing pair of starts,
including the original turret and hull headings. Training and Free Drive have
no defense timer. A manual reset mid-skirmish keeps the selected route.

## Armor and visibility in Build 8

Swift computes the first swept shell contact once for both guns and tanks.
The signed projection onto the target hull's forward axis, divided by the
0.68-tile hit radius, runs from −1 at the engine to +1 at the nose. The
multiplier interpolates from the side value to the configured end value.
**Front** begins at +0.5 and **rear** at −0.5. These thresholds only
choose the label. Damage changes continuously across them before rounding.
Blasts and structure damage keep their own rules.

- `visibleCover` stops the sight at the first currently visible solid tile
  along the authoritative barrel. The mouse brackets still mark the
  requested point. No hidden target or remembered obstruction is a lock.
- `combatCues` is a recipient's recent history, capped at 16 events and
  24 ticks. Each ID belongs to one match and player. Only the victim
  receives a hull-relative bearing. A shooter needs sight of the tank and
  impact to receive the armor label. Godot ignores duplicates, old lives,
  stale ticks and missed sounds while inactive. The gun's breech, loading
  and ready sounds follow the host's 8%, 66% and complete reload stages.
- The [Game Center driver](../Sources/Godot/TankArenaPeerView.swift) assigns
  each peer IDs for visible transient objects. Only the acting peer gets
  an extra receipt packet. Each peer gets a reliable update when they see
  changed terrain. Dynamic snapshots repeat that change for 30 ticks in
  case the reliable packet arrives late. A blind shot cannot announce a
  broken barricade to its shooter.
- Only the local route picker prepares the small bridge and reuses static
  River Valley and Canyon Pass scenery. Fog, destructible cover state,
  vehicles and equipment still come from the new deployment. Regular
  matches and Training do not reserve the other fields.

See [Build 8 measurements](../Benchmarks/Results/Build8.md) for the
armor comparison, packet tests and deployment timings.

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
Training Ground has stationary targets and nine core lessons, including
blocked, front, rear and blind shots. Ability and cooldown practice bring
the total to 11 for Scout and Vanguard, and 14 for Juggernaut with its
artillery preview, cancellation and confirmation. Restart training from
the in-game menu. Each class retains its own reload/traverse speed. Heavy artillery
requires choosing and confirming a ground point. The range/aim indicator explains
why a shot is not ready.

Open Escape for rebindable controls and independent HUD sizing. C toggles battlefield
inspection by default; pan with drive/turn keys, return with C. Inspection neither
moves/fires the tank nor moves its audio listener. Explored fog remains in effect.

The game loads the Scout, Vanguard and Juggernaut from the shared
[Blender models](../BridgeStudy/Models). The mine, supply case and rotating
battery come from the same directory. See the [art workflow](../BridgeStudy/README.md)
for the Blender sources and Python environment. To rebuild the native portraits
after a vehicle edit, run this from the repository root.

```sh
Benchmarks/.tools/bridge-art/env/bin/python BridgeStudy/Art/portraits.py
```

The script imports the three playable GLBs and renders transparent 512 × 312
portraits into `Resources/Sprites/TankArena/Previews`. Commit those PNGs and
their hash manifest together. The native tests check their source hashes, sizes,
alpha, framing and cache reuse. `Scripts/author-tank-assets.sh` also rebuilds
the older Godot models used in the benchmark and reference tests.

Shared layouts are regenerated by `Scripts/author-maps.py`. Terrain material maps
and the explosion flipbook have original generation prompts alongside them.
`Scripts/author-audio.py` regenerates original class/impact/reload/diesel/track audio.

`Benchmarks/scripts/run_playable.py` measures this scene with a fixed viewport and
camera, real native simulation, scenery/HUD and effects. It records render cadence
separately from display presentation. Zero GPU timing support is reported as
unavailable; an Instruments trace is retained for GPU/presentation analysis.
