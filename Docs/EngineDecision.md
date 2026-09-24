# Engine decision — September 6, 2026

## Outcome update — 23 September 2026

The [8 September local acceptance](../Distribution/LocalAcceptance-20260908.md)
records authored models/materials, cliffs, cover, recoil and matching class portraits,
plus a locally verified release-template/PCK package. Those parts of the original
remaining-work list below are delivered. Development builds still use the editor
runtime. Signed two-Mac/TestFlight acceptance, optional notarization, mainstream-Mac
measurements, energy and verified display presentation remain unverified; see the
[current status](../implementation-status.md). The original decision and measurement
limits below are preserved as the September 6 record.

## Recommendation

**Build the next playable Incursion 2 slice with Godot Forward+ over Metal and a
fixed, elevated 3D camera.** Keep this independent repository as the migration
baseline. Incursion 1 remains untouched.

The [completed renderer comparison](../Benchmarks/Results/Comparison.md) uses the
same 64 × 64 map, 32 tanks, 1,664 animated tread links, 100 projectiles, smoke,
explosion particles, fog textures and positional audio. Camera width and physical
pixel dimensions are controlled. At 6016 × 3260, Forward+ sustained 60 application
updates/s against RealityKit's 34.7, with median CPU at 38.2% versus 126.0% of one
logical core. GPU active time per traced frame was similar, about 6.3–6.4 ms.

Forward+ also reduced draw calls substantially in this scene. Godot documents
its [automatic instancing](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html)
and [renderer tradeoffs](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html).
Those tools suit repeated scenery and the intended richer effects. Mobile remains
an option to test on less capable Macs; it is not assumed faster from its name.

This is a choice of development direction, not release acceptance. Full-resolution
presentation captures contained mixed statuses; application callbacks cannot be
advertised as displayed FPS. Energy/fan noise and performance on friends' machines
remain unmeasured. Neither engine automatically stopped this workload after its
window was removed from view. Details and raw-data qualifications are in the report.

## Playable integration delivered

The normal match path now uses `GodotGame` with Forward+ over Metal. The native
SwiftUI lobby launches a bundled helper process with an authenticated loopback
connection. `TankArenaMatchDriver` retains the tested Swift simulation at 30 Hz;
Godot receives visibility-filtered snapshots at 15 Hz and interpolates presentation.
Game Center callbacks retain host authority and per-player visibility filtering.

The playable 64 × 64 River Valley includes tank driving, independent mouse aim,
slow class traverse/reloads, animated tracks, projectiles, GPU muzzle/impact/smoke
particles, positional shot/explosion audio, mines, radar, artillery warnings,
pillbox ownership, explored/current fog and a health/reload HUD. Shells hit the
first solid cover cell and are consumed. They never ricochet around buildings.

Godot suspends rendering/audio and caps background polling at 5 Hz when unfocused.
Solo simulation pauses too. An online host continues its simulation and networking.
The previous renderer remains available only for the benchmark/reference code.

## Remaining work recorded on September 6

- Replace procedural prototype meshes with authored models, blended terrain,
  animated water and richer sound layers that match the splash artwork.
- Package an exported Godot release runtime/PCK and sign/notarize the complete app.
  This local playable build bundles the optimized official editor binary as a game
  runner, the same runtime family used for the engine comparison.
- Test Game Center with two independently signed Incursion 2 installations.
  Preserving protocol/code is not proof of a live multiplayer session.
- Repeat comparable measurements on the final asset set and a mainstream Apple
  Silicon Mac, including displayed-frame pacing and energy/fan behavior.

See [GodotGame/README.md](../GodotGame/README.md) for build instructions, bridge
ownership, automated verification and local runtime limitations.
