# Engine assessment — September 6, 2026

## Recommendation

Evaluate Godot with one representative Incursion battlefield before investing
further in the RealityKit renderer. The user's goal is a detailed, tactical 2.5D
tank game that runs comfortably on ordinary friends' Macs. Smooth callbacks on
an M5 Max do not establish an acceptable GPU or energy budget.

Keep this independent Incursion 2 repository as the prototype and migration
baseline. Incursion 1 stays untouched.

## Options

| Option | Fit | Migration cost |
| --- | --- | --- |
| Godot, fixed-camera 3D | Preferred candidate for continuous turret rotation, authored models, terrain, lighting and particles. Includes an editor, model import, profilers and batching/instancing tools. | Port or bridge the Swift simulation; adapt the SwiftUI lobby and Game Center integration. Existing gameplay rules and tests provide specifications, not a drop-in Godot game. |
| Godot, isometric 2D | Suitable for the classic sprite-based reference style, with tilemaps and a dedicated 2D pipeline. | Same gameplay integration work, plus directional hull/turret artwork and consistent pre-rendered lighting. |
| OpenRA | Purpose-built for classic 2D/2.5D RTS games, including macOS, multiplayer, fog and capturable structures. | Its army-command model needs substantial adaptation for directly driving one tank with WASD and independently aiming a turret. |
| SpriteKit | Lowest migration cost for an isometric sprite renderer while keeping native Swift/SwiftUI and existing Game Center code. | Requires a sprite asset pipeline and custom isometric presentation; less suitable for the full 3D reference direction. |
| RealityKit prototype | Already preserves the Swift simulation and UI and demonstrates the viewing angle. | Scene batching, asset authoring, projection reliability and explicit rendering/power controls still need work. It is not yet an accepted production renderer. |

Godot's engine offers 2D and 3D workflows, macOS Metal rendering, scene/model
import, and an MIT license: [official features](https://godotengine.org/features/).
Its [3D optimization guide](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html)
describes instancing and the cost of transparency. OpenRA describes its classic
RTS focus and features on its [official about page](https://www.openra.net/about/).
These capabilities justify evaluation; they do not prove a port will be faster.

## What the prototype exposed

- Aim originally used a separately calculated camera scale and the ground plane,
  while the gun and projectile visuals used different heights. At an oblique
  camera angle that creates visible targeting offsets.
- RealityView's picking helpers disagreed with the displayed orthographic view;
  a numerical round-trip check passed while the visible marker remained wrong.
  Rendering and aiming now share an explicit orthographic camera matrix, using
  RealityKit's reversed depth convention and one barrel/shell/marker height.
  Native app checks confirmed cursor/marker alignment, including after zooming.
  Regression tests compare aiming with the actual matrix submitted to rendering.
- A 10-second Instruments capture on the user's M5 Max contained about 4.4 seconds
  of attributed GPU work. Incursion 2's fragment-channel active intervals occupied
  about 1.23 seconds of that window, with 0.48 seconds of vertex intervals. These
  are channel activity intervals, **not total GPU utilization or power readings**.
- The process used roughly 300–410 MB RSS and 50–55% of one CPU core in brief
  process samples. The capture reported nominal OS thermal state. Neither reading
  contradicts the user's fan/noise experience or establishes good energy use.
- CPU callback rates around 60 Hz were insufficient evidence. We must measure
  presented frames, frame-time distribution, GPU work and sustained energy use.
- The user's Activity Monitor screenshot showed 37.8% GPU and 33.5% CPU for the
  older Incursion 2 process. This is unacceptable as the budget for a sparse scene.
- The revised prototype disables 4× multisample antialiasing, camera grain and
  extended dynamic range; those costs are unnecessary for this first scene at the
  user's large Retina viewport. This is a mitigation, not proof of production
  performance or an argument against evaluating a dedicated game engine.
- The explicit projection fix also changed framing: the current default shows
  less terrain than the previous orthographic-camera implementation. This is a
  confounding variable for performance comparisons. No overall improvement is
  established until both versions show the same world area at the same output
  resolution and visual settings. Zooming in is not an accepted optimization.
- The prototype has many separately modeled tread links, foliage pieces and wall
  stones, and uses transparency for fog and remembered scenery. This construction
  needs batching/instancing or baked assets regardless of which engine is chosen.

## Acceptance scene for the engine evaluation

Use the same 64 × 64 terrain layout, 32 moving tanks with independently traversing
turrets, representative trees/ruins/bridges, 100 active projectiles, smoke, radar
and explored/current fog. Keep camera angle, viewport, visual quality and gameplay
speed comparable. Test 2560 × 1440 and the user's full window, both in foreground
and after switching away. Cap normal rendering at 60 frames per second.

Record median and 95th-percentile presented frame time, CPU and GPU time, draw
calls, visible triangles, memory and sustained energy/thermal behavior over at
least five minutes. Aim for 60 FPS with headroom on a mainstream Apple Silicon Mac,
and low idle/background load. Verify cursor targeting at the center and edges,
after resizing, zooming, and moving the camera. Decide from the comparison before
migrating networking, UI or the complete art pipeline.
