# Incursion renderer comparison — September 6, 2026

Status: dense-geometry baseline complete; sustained reduced-mesh runs paused
because macOS locked. No engine migration decision is based on the incomplete runs.

## Conditions

Apple M5 Max, 40 GPU cores, 128 GB RAM, macOS 26.6.2. RealityKit app compiled in
Release; Godot 4.7.2 official optimized editor binary running the project with the
Metal Forward Mobile renderer. Godot has not yet been tested as an exported
release game. Both draw at 2560 × 1440 actual viewport pixels with a 48-unit camera
width, 35° elevation and 45° azimuth. Neither uses antialiasing or resolution scaling.

The shared scene contains 32 moving tanks, 1,664 animated tread links, 100 shells,
four explosions/shot bursts per second, smoke, dynamic fog textures and positional
audio. Geometry, transforms and source assets match; native lighting and particle
implementations differ. These are rendering tests, excluding combat AI/networking.

## Existing geometry: 60-second baseline

The first 20 seconds are excluded from frame averages. Captures introduce overhead
and contain shorter attributed windows after Instruments initializes.

| Measurement | RealityKit | Godot Mobile / Metal |
| --- | ---: | ---: |
| Application update callbacks/s, unprofiled and profiled portions together | 28.0 | 59.9 |
| 95th-percentile update interval | 50.24 ms | 17.81 ms |
| Process CPU, median percent of one core | 101.4% | 41.5% |
| GPU active time per traced frame, median | 15.44 ms | 13.32 ms |
| Presentation callbacks/s inside Instruments capture | 20.5 | 59.8 |
| Attributed GPU capture window | 2.73 s | 4.80 s |

GPU time above is the union of process-attributed active Vertex/Fragment/Compute
intervals grouped by traced frame. It is not wall-clock frame latency, whole-device
utilization or watts. Presentation callback timing uses trace-relative timestamps;
the absolute `at-time` export uses incompatible clock units in these captures.

Godot draws more frames, so it can use a larger share of the GPU despite taking
less GPU work per frame. The system GPU counters also include other applications.
They cannot establish battery, fan-noise or energy-per-frame improvements.

## Geometry finding

The shared original scene contains **79,751,026 instanced triangles** before camera
culling and shadow passes. One tiny tread shoe uses **13,068 triangles** from the
default beveled box generator. The 1,664 shoes alone account for 21,745,152 triangles.
This is avoidable modeling cost in our prototype.

The bounded variant uses **44 triangles per beveled box** and **352 per sphere**.
It retains all scene objects, tank classes, tread links, camera framing and effects,
while reducing the whole scene to **1,778,802 triangles**, about 45 times fewer.
Its geometry budget and outward face winding are covered by tests.

## Remaining comparisons

- Five measured minutes per engine with bounded geometry, first at 2560 × 1440,
  then at 6016 × 3260 (the large Retina playing viewport).
- Compare Godot Mobile and Forward+ to select the appropriate Metal renderer.
- Check background/hidden-window CPU and GPU behavior.
- Verify actual viewport dimensions, camera agreement and sustained frame cadence.

The harness now holds an idle-display assertion only for the duration of each run.
It cannot unlock the Mac. A stalled renderer invalidates a run instead of producing
an apparently cheap result. The locked-screen run is marked invalid and excluded.

Raw samples and traces remain local under `raw/`; portable aggregates are in
[summary.json](summary.json). Reproduction instructions are in [../README.md](../README.md).
