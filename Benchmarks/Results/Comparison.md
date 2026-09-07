# Incursion renderer comparison — September 6, 2026

## Decision

**Use Godot Forward+ over Metal for the next playable Incursion 2 slice.** The
controlled scene shows substantially lower CPU cost and steadier application
updates than our RealityKit implementation. At 6016 × 3260, Forward+ used about
70% less process CPU while delivering 60 updates/s versus RealityKit's 34.7.
Median GPU work per traced frame was similar. This supports an engine direction;
it does not certify displayed 60 FPS, quiet fans, or readiness for friends' Macs.

![Measured renderer comparison](comparison.png)

## Controlled foreground results

Every long run lasts 320 seconds, excluding 20 seconds of warmup. Forward+ at
1440p is a shorter screening run: 80 seconds total, 60 measured. All foreground
samples retained the requested physical pixel dimensions and 100% active state.
CPU and update statistics include the short late Instruments capture and its
overhead. GPU statistics come only from that capture.

| Actual viewport | Renderer | Measured duration | Updates/s | p95 update interval | Median CPU, % of one core | Median GPU active ms / traced frame |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2560 × 1440 | RealityKit | 5 min | 37.2 | 38.13 ms | 133.2% | 4.90 |
| 2560 × 1440 | Godot Mobile | 5 min | 59.9 | 21.62 ms | 43.3% | 5.54 |
| 2560 × 1440 | Godot Forward+ | 1 min screening | 59.9 | 20.76 ms | 32.7% | 5.24 |
| 6016 × 3260 | RealityKit | 5 min | 34.7 | 39.14 ms | 126.0% | 6.39 |
| 6016 × 3260 | Godot Mobile | 5 min | 60.0 | 19.58 ms | 43.2% | 7.50 |
| 6016 × 3260 | Godot Forward+ | 5 min | 60.0 | 19.66 ms | 38.2% | 6.30 |

Forward+ reduced the scene's reported draw calls from roughly 6,400 to 860.
Its automatic instancing is a useful fit for repeated scenery and tank parts;
Godot documents that this automatic path is specific to Forward+. Mobile can use
manual MultiMesh instancing. See the [official optimization guide](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html).
The advantage measured here belongs to these implementations and this workload,
not every possible scene or engine configuration.

## Same workload and framing

Apple M5 Max, 40 GPU cores, 128 GB RAM, macOS 26.6.2. RealityKit is an optimized
Release build. Godot is the official 4.7.2 optimized editor binary running the
project (its game window is labeled DEBUG), rather than an exported release game.
Both Godot configurations use Metal.

The scene contains the actual 64 × 64 River Valley layout, 32 moving tanks,
1,664 animated tread links, 100 moving projectiles, and four bursts per second:
256 sparks, 96 smoke particles, and 32 shot particles per burst. Both engines use
native particle systems. Shared fog textures change at 10 Hz; shared audio cues
play at the same rate with positional placement.

Both cameras retain a **48-unit horizontal world span**, 35° elevation and 45°
azimuth. Meshes, transforms and source textures come from the same exported fixture
within each resolution pair; fixture SHA-256 values are retained in the aggregates.
Both use a shadowed directional light plus fill, no MSAA, and native resolution.
Lighting, exposure, shadow implementations and stochastic particle distributions
are not pixel-identical. This is a rendering stress scene using prototype assets,
not a production art comparison.

The benchmark excludes combat AI, collision, network traffic and computation of
line of sight. Its animated fog uses prepared masks. Those costs still need testing
in the playable integration. Godot's cursor ray/projection checks stayed within
0.001 physical pixel at the tested center and edge points; visual targeting and
input behavior still need validation in the eventual playable port.

## Background behavior needs explicit handling

Each short run starts in the foreground for 50 seconds, then removes the window
from view for 30 seconds. CPU below uses the final 20 seconds of that hidden period.
These check each app's behavior; hiding and minimizing are different macOS actions.

| Renderer / action | Hidden update callbacks/s | Median hidden CPU, % of one core |
| --- | ---: | ---: |
| RealityKit / hide application | 41.7 | 150.5% |
| Godot Forward+ / minimize window | 60.0 | 20.8% |

Neither stopped updating automatically in this harness. Explicit suspension of
visual updates, particles and audio is a requirement for the playable build.
Multiplayer simulation and networking must keep running independently; hiding the
host's window must not pause everyone else's match. The current normal RealityKit
session still advances its fixed simulation tick from rendering callbacks, so that
integration also needs attention. No claim of fixed background power use is made.

## Geometry fix applied to Incursion 2

The original scene had **79,751,026 instanced triangles** before culling and shadow
passes. RealityKit's default rounded box used **13,068 triangles per tread shoe**;
1,664 shoes alone accounted for over 21 million triangles.

Bounded meshes use **44 triangles per beveled box** and **352 per small sphere**.
The same scene now contains **1,778,802 triangles**, about 45 times fewer. Normal
Incursion 2 gameplay now uses these meshes too. Object counts, tank classes and
camera framing are unchanged. Tests cover mesh budgets, bounds and outward box
faces, including the asset factory used by normal gameplay.

Earlier dense-geometry timing runs did not record foreground activation and are
excluded from the published aggregates. We therefore report the triangle reduction
as a geometry result, without inventing a controlled before/after FPS improvement.
Locked-screen, resized and interrupted runs are also excluded.

## Measurement limits and remaining acceptance checks

- Update callbacks are not displayed FPS. At 1440p the short presentation callback
  samples were 25.4/s for RealityKit, 55.0/s for Mobile and 59.9/s for Forward+.
  Profiling affected those samples. At 6K, all captures contained mixed callback
  status codes; their status-2-only cadence is **not a reliable displayed-FPS
  estimate**. Raw status counts remain available and those samples are flagged.
- GPU numbers are unions of process-attributed active Vertex/Fragment/Compute
  intervals grouped by traced frame. They are not whole-frame latency, utilization,
  or energy. Attributed windows range from about 2.3 to 7.1 seconds after profiler
  startup; this is not five minutes of continuous GPU timing.
- Godot's Metal GPU-time API returned unavailable zeros. Instruments supplies the
  GPU values above. System GPU counters include other applications and are retained
  as context only. CPU percentages refer to one logical core.
- RealityKit reported nominal OS thermal state. Watts, fan speed and energy per
  frame were not measured; powermetrics requires administrator access here.
- This is one machine and one run per sustained configuration. An exported Godot
  release build, repeat runs, reliable full-resolution presentation timing and a
  mainstream Apple Silicon Mac are required before a release performance claim.

## Reproduce and inspect

See [../README.md](../README.md) for commands and workload details. Portable data:
[summary.json](summary.json), [PDF figure](comparison.pdf). Raw CSVs, screenshots
and Instruments captures remain local under `raw/` and are excluded from Git.
[incursion1-preservation.json](incursion1-preservation.json) records that all 1,182
original file contents and the Incursion 1 commit remain unchanged.

The Godot project under `Benchmarks/Godot` is a runnable rendering benchmark.
The playable application still uses Swift/SwiftUI and RealityKit; combat,
Game Center and multiplayer have not been ported to Godot.

The rebuilt Release app succeeds and all **38 Debug tests pass**. The final
post-build gameplay visual check was blocked when the Mac locked after the timed
runs. This does not invalidate the earlier completed foreground measurements.
See [validation.json](validation.json) for the verification record.
