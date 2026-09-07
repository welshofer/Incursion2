# Engine decision — September 6, 2026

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

## What remains playable today

The normal macOS app still uses Swift/SwiftUI and RealityKit. It now uses bounded
beveled boxes and spheres, fixing the prototype's excessive mesh density while
keeping objects, camera framing and game rules. Dense meshes remain available for
reference benchmarks. The Godot project in `Benchmarks/Godot` is a rendering stress
scene; it does not yet implement the playable game's combat or multiplayer.

The existing Swift implementation preserves slow movement and turret traverse,
class reload times, mines, pillbox capture, cover/concealment and explored/current
fog. Its camera and mouse targeting share the actual submitted projection matrix.
These rules and regression tests are the migration specification.

## Next playable slice

1. Prove the simulation integration first. The combat core largely depends only
   on Foundation; evaluate retaining it behind a thin native adapter before
   rewriting rules. Replay the same inputs and compare snapshots, collision,
   reloads, damage, captures, mines and visibility. Keep network authority separate
   from rendering.
2. Make one actual 64 × 64 match playable in Godot: WASD driving, independent
   mouse turret aiming, four tanks, health/reload indicators, objectives and fog.
   Test aiming at the center and edges while zooming, resizing and moving the camera.
3. Replace a representative area of procedural placeholders with authored tank,
   rock, tree, wall and terrain assets. Establish model/texture budgets and reusable
   materials. Add animated tracks, recoil, muzzle flash, impact debris, smoke and
   layered spatial audio. Keep the original map framing and tactical speeds.
4. Separate the simulation clock from visual frame delivery. Suspend unnecessary
   visual/audio work when hidden and throttle background presentation. A multiplayer
   host must continue simulation and networking when its window is hidden.
5. Repeat measurements in an exported release build and on a mainstream Apple
   Silicon Mac. Resolve displayed-frame timing at 6K, verify idle CPU/GPU behavior,
   and test a two-player session before calling it ready for friends.

Retain the native lobby and Game Center code until the integration choice is
proven. Godot does not automatically inherit SwiftUI windows, Game Center setup,
network authority or the existing multiplayer protocol. No full migration or
multiplayer release is represented as complete by the rendering benchmark.
