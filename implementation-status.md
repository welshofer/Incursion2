# Incursion 2 implementation and acceptance status

Updated 1 January 2027 UTC. The [September audit](audit/CHANGELOG.md) and
the older implementation plans below are historical records.

## Mac beta · 0.1.0

### Internal playtest changes since build 14

| Build | What to check |
|---|---|
| 16 | While waiting for a stalled host, the reconnect message and Leave Match should be readable side by side. If settings failed to save, retry or explicitly leave without saving. |
| 15 | Leave a squad with a build mismatch. Its warning should disappear, and a late disconnect from that squad must not remove anyone from a new one. Your map, class and round length stay selected. |

Use the same build on both Macs for the [Game Center checks](Distribution/README.md#two-mac-acceptance-record).
Build numbers here identify source changes, not external beta approval.

### Build 14 · TestFlight candidate

This candidate uses the game from `b65878c`. Apple already had build 13;
the build number does not imply that later roadmap modes are included.
Custom controls take priority in Free Drive, with displaced actions in the
Escape menu. All kills on the final tick count and tied leaders draw.

For this pass, use **0.1.0 (14)** on both Macs for the [Game Center
checks](Distribution/README.md#two-mac-acceptance-record) and [player
sessions](Distribution/README.md#build-8-playtest). Record results separately
from Build 8. Upload, tester availability and installation are distinct steps.

### Build 8 · Opponents and armor

The Crossing still opens on the River Valley bridge. **B** starts a bot
skirmish on the selected approach. A full match uses separated corner
starts. Each tank keeps its original handling and reload. Players can
still take turrets, earn defenses, place mines and use all six supplies.

- **Opponents** recover from corners, find a firing angle around cover,
  give up on failed retreats and choose among three crossing routes.
  Scouts use smoke and aim for the rear. Vanguards scan lost contacts.
  Juggernauts reverse under cover and use artillery against defenders.
- **Direct hits** use the first point of contact along the hull. A close
  Vanguard shot into the same flank deals 25, 32 or 39 HP near the nose,
  center or engine. Centered front and rear shots retain 24 and 40 HP.
  Training teaches these differences and how to read blocked and blind
  shots. The lower rail and sounds follow actual reload progress.
- **Privacy** applies to cues, impacts, terrain updates and peer IDs.
  [Packet tests](Tests/TankArenaCombatCueTests.swift) cover loss,
  duplicated and reordered hits, concealed engagements and unobserved
  changes to cover. Compatibility still checks the shared rules hash.
- **Verification** passed 187 Swift tests, 18 Godot suites and 24 Python
  tests. The [48-round comparison](Benchmarks/Results/Build8.md) found
  no scoreless games or minute-long quiet spells. All 192 tanks spotted
  another player. With all 12 rosters, the Juggernaut won 439 of 576
  games and the Scout won 27. The two Vanguards combined won 73.
  Class balance, corner hits and match enjoyment need human play.
- **Controls and performance** recorded one decision for every one of
  444 taps. Three ten-minute matches sustained 30 ticks and 15 local
  states per second. Godot used a median 1,097 MiB in battle and 1,514 MiB
  during switches. Field switching p95 fell from 119 to 34 ms. Two
  battle frames exceeded 100 ms and display intervals varied with
  uncertain foreground status. See [the run record](Benchmarks/Results/Build8.md#release-measurements).

The signed upload, group availability, installation and live Game Center
acceptance are separate stages. Use the [Build 8 checklist](Distribution/README.md#build-8-playtest)
on both Macs before accepting multiplayer results.

### Build 7 · Previous release

The active game is still The Crossing. The SwiftUI lobby launches Godot
Forward+ on Metal. Swift owns the 30 Hz simulation, visibility, damage and
Game Center decisions. Reloads remain 5 seconds for the Scout, 7.5 for the
Vanguard and 10 for the Juggernaut. The local Apple Silicon package is for
solo testing. Signed multiplayer builds are distributed through TestFlight.

- **Steering and aiming.** The native match clock now requests timely
  wakeups while the visible Godot window is playing. Input sampling carries
  fractional time across frames. The local tank previews one tick of hull
  and turret rotation. A shot uses the actual muzzle bearing on the firing
  tick. A warning explains a shot taken while the turret was still turning.
- **Action confirmation.** Fire, mine and ability presses have individual
  IDs, short retry windows and private host decisions. The HUD shows whether
  Swift accepted each press, rejected it or never replied. A quick tap while
  reloading cannot become a delayed shot. Holding the trigger still works.
  See the [command protocol](GodotGame/README.md#commands-and-feedback-in-build-7).
- **Turret defense.** After the captured turret rebuilds, hold within five
  tiles for 30 seconds. The timer pauses if the owner dies, moves away or
  faces a visible challenger in the zone. A takeover clears progress.
  Defenses earn separate results credit and leave the win rules unchanged.
  Rematches swap opposing starts and headings. Training and Free Drive
  keep their practice rules.
- **Verification.** 152 Swift tests, 17 Godot suites and 19 Python tests
  passed. An unsigned Release build compiled for arm64 and x86_64. The
  [local playability checks](Benchmarks/Results/Build7.md) cover the
  Apple Silicon package, simulated loss and reordering, and the packaged
  turret indicators. A signed two-Mac Game Center test remains open.
- **Playability.** In three pairs of local input runs, the typical time to
  see the hull turn fell from 85 to 16 ms and the turret from 99 to 16 ms.
  All 444 taps produced a feedback frame and an authoritative outcome.
  Two ten-minute build 7 battles delivered 9,000 updates apiece. There was
  one render pause of 176 ms. Godot's physical footprint leveled off near
  1,200 MiB in both versions. The [comparison](Benchmarks/Results/Build7.md#ten-minutes-in-battle)
  includes one complete matched pair and one more build 7 sample.

### Earlier builds

- **Build 5 separates opponents at deployment.** Solo and Game Center use
  four corner approaches. The closest pair starts 43 tiles apart in River
  Valley and 42 in Canyon Pass. All seven route skirmishes start at least
  26 tiles apart, beyond the 22-tile cannon range. Free Drive keeps the
  bridge view and moves the stationary targets out of sight and earshot.
- Verification passed 133 native tests, 16 Godot suites and eight Python
  tests. Local checks covered one to four human slots, the first full and
  dynamic snapshots, all three classes, a restart after contact and ten
  seconds of driving four Juggernauts without turret fire. Five opening
  scenes were checked using the signed archive's two Godot packs. A live
  two-Mac Game Center match remains outstanding.
- **Free Drive opens at the River Valley bridge.** The Swift app puts the player
  in a Vanguard on launch. B starts a bot battle. Esc opens the route back to
  Lobby / Friends for scored rounds, Game Center and Training. All those modes
  use The Crossing's Blender artwork, shaders and camera.
- Both 64 × 64 maps have four capturable turrets and twelve supply cases. The
  small bridge has two guns and six cases. Free Drive keeps target tanks
  stationary while its turrets defend their positions. Training holds fire.
  Class reload times remain 5, 7.5 and 10 seconds.
- Full-health turret tests on both large maps in Free Drive and battle verified
  return fire, capture with four Juggernaut shots, a 150-tick rebuild and a hit
  credited to the new owner. The tests also checked forest concealment, shield
  collection, mine arming, owner-only visibility and detonation on an opponent.
- Regression tests now check all ten gun positions for capture and recapture.
  Full snapshots and dynamic messages replicate ownership. Both hide a moving
  player's mine from the pursuing tank even when the two tanks can see each
  other. In each of the three fields the pursuer triggered the mine for 40 damage.
  Separate local checks covered all 30 supplies, self-damage and mine expiration.
- The Mac installed build 4 through TestFlight and launched the game and its
  helper from Applications. Both installed packs, the launch image, map data,
  content and rules hashes matched that signed archive.
- [TestFlight](https://appstoreconnect.apple.com/apps/6851025782/testflight/macos)
  shows live processing and group status for **Incursion 2 – The Crossing**.
  The [archive and upload procedure](Distribution/README.md#sign-for-testflight)
  describes the universal release, its sandbox and the Godot symbol warning.
  Builds 1–3 preceded the direct launch and shared match artwork.

## Delivered implementation

The [second-cycle published outcome](lift-up-plan-20260907-1.md#published-outcome--2026-09-08)
records 25 completed items plus its PERF-1 harness/local measurements, with external
performance validation partial and FUNC-1 signed two-Mac acceptance outstanding.
Delivered work includes strategic rounds, objective-aware bots, class-ability
training, authored battlefield assets and portraits, reliable terminal-result
publication, host-stall recovery, bounded network ingress and release freshness checks.

**Second-cycle REL-1 is complete:** the driver publishes the terminal result before
teardown independently of ordinary snapshot cadence. Do not reopen it from the old
“First move” paragraph. Item IDs below are qualified by their plan because the two
cycles use the same IDs for different work.

| Record | Meaning |
|---|---|
| [First audit: lift-up-plan-20260907.md](lift-up-plan-20260907.md) | Proposals at baseline 8f2757a; [first-cycle outcome below](#historical-first-cycle-status--7-september-2026) |
| [Second audit: lift-up-plan-20260907-1.md](lift-up-plan-20260907-1.md) | Proposals at baseline 6ee4a17; [item outcomes](lift-up-plan-20260907-1.md#item-status) and [publication](lift-up-plan-20260907-1.md#published-outcome--2026-09-08) supersede its action list |
| [September local acceptance](Distribution/LocalAcceptance-20260908.md) | Local solo release, native/Godot checks, visual spot checks and outstanding acceptance |
| [Long-match results](Benchmarks/Results/BurnDownLongMatch-20260908.md) | Four local ten-minute samples; one normal/effects pair per resolution, not a statistical speedup or scanout measurement |
| [Build 7 playability checks](Benchmarks/Results/Build7.md) | Local control, simulated network, deployment, memory and compositor measurements at the default 24-tile camera width |
| [Build 8 results](Benchmarks/Results/Build8.md) | Matches with the same starts and seeds, armor comparison, verified training frames, peer visibility and timing data |

## Remaining acceptance

| Gate | Evidence still needed | Procedure |
|---|---|---|
| Two-Mac Game Center | Install the same TestFlight build on both Macs and test invitations, a complete match, rematch, disconnect and recovery with distinct accounts | [Distribution checklist](Distribution/README.md#two-mac-acceptance-record) |
| Human play | Rotate classes, sides and hosts with a new and experienced player. Record hit interpretation and voluntary rematches before suggesting tactics. | [Build 8 playtest](Distribution/README.md#build-8-playtest) |
| Manual interaction and lifecycle | Complete ability lessons/Escape, sustained driving/inspection, subjective audio, sleep/wake and second-display/Dock recovery | [Latest local limitations](Distribution/LocalAcceptance-20260908.md) and [lifecycle checklist](Distribution/README.md#window-lifecycle-acceptance) |
| Broader performance | Resolve two long frames, finish the four-tank rendered pairs, verify foreground display timing and repeat on mainstream Apple Silicon and fullscreen. Measure a complete rendered strategic round and energy. | [Long-match matrix](Benchmarks/LongMatchMatrix.md) |
| Optional direct solo release | Distribution signing, notarization and downloaded-install acceptance | [Direct distribution](Distribution/README.md#optional-direct-solo-release) |

The September 8 record says the second device/account was not ready; current
availability has not been checked. These are evidence gates, not new code defects.
A local package or passing automated suite does not complete them. Preserve
Incursion 1 and use this project's distinct identity throughout.

## Historical first-cycle status — 7 September 2026

The following record is preserved from the first implementation cycle. Its item
IDs refer only to `lift-up-plan-20260907.md`; its pass counts and pending checks
are dated evidence. Use the index above for the latest outcomes.

Working repository: Incursion 2 only. The original audit remains in `lift-up-plan-20260907.md`. Incursion 1 was not changed.

## Verified foundations

- Remote clean-checkout CI passed for implementation commit `49f93a4` ([run 34164920499](https://github.com/welshofer/Incursion2/actions/runs/34164920499)): pinned Xcode/Godot, native build, **73 Swift tests** and Godot runtime checks.
- The expanded local Swift suite passed **73 tests**, including artillery targeting, authored map routes/spawn clearance, compatibility fingerprints, retry/exhaustion/supersession, mines, fog and the real authenticated Godot bridge.
- Release build passes. Godot runtime regressions pass with the new map loaders, controls, training guide and resolved authored model materials.
- The final local packaged release-template/PCK app (`Distribution/builds/local-003`) passes nested signature verification and a 40-second native-to-PCK playable run. Training launches from its native lobby with the lobby hidden; mine inventory and reload bars update visibly. Headless release-template map loads also pass.
- Live River Valley observation showed the new terrain/pillbox artwork, changing health and reload bars, capture ownership and the restricted battlefield view. This is not the full lifecycle or multiplayer acceptance test.

## Item-by-item

| Item | Implementation and remaining acceptance |
|---|---|
| PERF-1 | Real playable deterministic benchmark, fixed 1920×1080/36-tile span, native simulation, full HUD/scenery, particle stress and Instruments capture. Controlled art comparison completed: roughly 60 render updates/s in both passes, 3.86→4.11 ms median Metal GPU active time. Camera and viewport unchanged. Packaged run passes too. See Benchmarks/Results/LiftUpComparison.md; verified display presentation, watts/energy and mainstream Mac remain pending. |
| PERF-2 | Cached minimap background; markers separate; hidden map skips rebuilds. Runtime regression passes. |
| PERF-3 | Cached tread/hull/turret references; baked static armor assemblies share materials. Model material regression passes. |
| PERF-4 | Scenery visibility updates only changed cells. Runtime regression passes. |
| PERF-5 | Prototype scenery/tank branches skipped before mesh allocation. Fixture/runtime checks pass. |
| FUNC-1 | Two-account/two-Mac checklist prepared in Distribution/README.md. Live signed friends acceptance pending second Apple ID and TestFlight setup. |
| FUNC-2 | Earned mine inventory survives serialization and spending up to the configured carry cap. Tests pass. |
| FUNC-3 | Training range, stationary non-firing targets, six completion milestones, no competitive timer and restart action. Core/runtime tests pass. Packaged UI completed aim, reload, mine, capture and blind-fire lessons (5/6); driving via a sustained human key press remains to check. Restart verified. |
| FUNC-4 | River Valley and Canyon Pass selectable in solo/host lobby; authoritative layouts shared with Godot. Heavy-hull spawn/routes tests pass. |
| FUNC-5 | Ground-targeted artillery preview/confirmation, valid range checks before cooldown spending. Simulation and bridge tests pass. |
| STAB-1 | Fog reappearance cannot invent muzzle flashes. Runtime test passes. |
| STAB-2 | Armed/unarmed mine lifetime expires before detonation. Tests pass. |
| STAB-3 | Mine passes cannot revive dead owners' other mines. Both ordering tests pass. |
| STAB-4 | Validate fixture arrays, bounds, parents, transforms and material references before loading. Runtime tests pass. |
| STAB-5 | Reject nonfinite/out-of-range combat tuning before simulation. Tests pass. |
| REL-1 | Reproducible fresh CI provisioning and Swift concurrency/build fixes. Implementation commit passed remote CI with all 73 tests and runtime checks. |
| REL-2 | Build/rules/map fingerprints on lobby, ready and start; mismatches cannot become ready/deploy. Match IDs make repeated starts idempotent. Fingerprint tests pass; two-device mismatch UI pending. |
| REL-3 | Typed control delivery status, bounded same-packet retries, manual retry after exhaustion, supersession/cancellation. Host enters match only after successful send. Tests pass; GameKit transport acceptance pending. |
| REL-4 | Authenticated bridge heartbeat during pause/background, sleep grace and recoverable failure. Runtime integration passes. |
| REL-5 | Packaged lobby→training, restart, battlefield close→lobby, and full-screen entry/exit verified with no orphan helper. Dock/minimized recovery, second display and sleep/wake remain pending. |
| SEC-1 | Bounded streaming LZ4 decompression and membership check before decoding. Expansion/corruption tests pass. |
| SEC-2 | Snapshot dimensions validated before integer conversion. Overflow/nonfinite tests pass. |
| SEC-3 | Bounded provisional bridge clients; invalid/idle candidates cannot reserve the match connection. Real bad-token-then-good-client test passes. |
| SEC-4 | Checksum-pinned release-template installer, PCK export, inside-out signing, profile checks, TestFlight package and optional notarized solo distribution path. Local package verified; distribution signing/notarization and another-Mac installation pending credentials. |
| USE-1 | Cursor range, traversal, reload and ready feedback from authoritative values. Existing projection/reload integration checks pass. |
| USE-2 | Rebindable physical keys with reserved/conflict guards, save/load/reset, in-game key hints. Runtime tests and packaged M→N rebinding/reset pass. |
| USE-3 | Independent HUD size and scrollable settings. Packaged 1.5 HUD scale, scrolling menu and aligned bars verified; scale restored. Second-display review pending. |
| USE-4 | Explicit Game Center progress, failure/unavailable reasons and retry; direct solo edition disables unavailable multiplayer. Release build passes. |
| USE-5 | Inspection camera pans without driving/firing, preserves fog and keeps the listener at the tank. Packaged entry/return and suppression of firing/mines verified; sustained panning and listening acceptance pending. |
| ATTR-1 | Distinct Scout/Vanguard/Juggernaut authored model resources, worn armor, independent turrets and 52 animated shoes. Static armor baked by material. Runtime material checks and final gameplay comparison pass. |
| ATTR-2 | Original road/soil/grass/shore atlas with normal/roughness companions, terrain blends and macro variation. Explicit mipmaps/VRAM texture import. Live terrain and unchanged-camera comparison verified. |
| ATTR-3 | Authored fortified pillbox and wreck/rebuild resources, ownership ring, concrete walls/roof/gun details. Live capture observed. |
| ATTR-4 | Bounded pooled tread marks plus dry dust/damp spray, actual-displacement driven, lifetime/fog/reduced-effects controls. Runtime checks, visual review and final performance run pass. Particle atlas UV regression found in review was fixed and visually rechecked in the package. |
| ATTR-5 | Original class-specific shots, armor/stone impacts, mechanical ready cue, layered diesel/track loops. Distance attenuation, sector-only hidden engines and separate engine volume retained. Audio/bridge tests pass; listening acceptance pending. |

## Artwork and sound provenance

Terrain and explosion images were generated with the built-in image generation tool; exact prompts are stored beside the PNGs. New audio is original deterministic synthesis from `Scripts/author-audio.py`, with a provenance file in `GodotGame/assets/audio`. Tank and pillbox source geometry is authored in `battlefield_models.gd`, baked by `tools/author_models.gd` into model resources. No third-party commercial game art or sound was imported.

Detailed local results: [Distribution/LocalAcceptance-20260907.md](Distribution/LocalAcceptance-20260907.md).

## External acceptance gates

Do not mark these complete from a successful build: Game Center TestFlight upload/processing, a second Apple ID on another Mac, head-to-head play, distribution certificate/profile signing, optional notarization, downloaded installation, energy/presentation evidence, mainstream-Mac performance, sleep and second-display lifecycle.
