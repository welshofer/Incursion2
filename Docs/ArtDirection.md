# Incursion 2 visual direction

The user's September 6 references establish an elevated, diagonal three-quarter
view, visible building and vehicle sides, strong ground shadows, detailed foliage,
irregular shorelines, and terrain that feels continuous between grid cells.

Reference images: [woodland battle](ArtReferences/woodland-battle.png),
[coastal battle](ArtReferences/coastal-battle.png),
[modern terrain](ArtReferences/modern-terrain.png).

The current camera uses an orthographic projection, a 35° elevation above the
ground, and a 45° horizontal rotation. The ground itself is level; the camera
creates the apparent slope. Recessed water, bridge edges, trees, stone walls, and
tank side geometry create actual depth. Rendering and mouse aiming share one
explicit camera matrix, including after window resizing and zooming.
Barrels, shells and the aim indicator share that height to avoid a vertical offset.

## Delivery update — 23 September 2026

The [8 September local acceptance](../Distribution/LocalAcceptance-20260908.md)
records authored tank armor, terrain materials, cliffs, cover, recoil and matching
3D lobby portraits. The [runtime guide](../GodotGame/README.md) documents the asset
pipeline, water, tread effects and layered audio. This is delivered capability,
not a claim that subjective art or sound acceptance is complete. The original
September 6 goals below remain the visual reference; check
[current status](../implementation-status.md) before treating them as open tasks.

## Original September 6 art goals

Replace the prototype surfaces and repeated forms:

1. Blend grass, mud, roads, and shoreline materials with irregular boundaries.
2. Replace rounded foliage and rocks with authored, textured models and varied
   silhouettes, while preserving readable collision and concealment footprints.
3. Add directional shadows, ground contact detail, animated water, tread marks,
   dust, smoke wisps, and muzzle smoke using a consistent lighting direction.
4. Add cliffs and gentle height variation as visual geometry first; any elevation
   that changes travel or line of sight needs explicit simulation rules and tests.

Keep the slow, weighty handling already established for the tank classes. Do not
increase vehicle speed to compensate for frame timing or camera foreshortening.
Keep spawn areas outside pillbox firing range. Fog retains a remembered, dim map;
enemy positions and newly changed objects still require current visibility.
