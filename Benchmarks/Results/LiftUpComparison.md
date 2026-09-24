# Playable artwork comparison — 7 September 2026

The updated tank and terrain artwork kept approximately 60 render updates per second on the M5 Max at an unchanged camera span and viewport. Its median GPU active time increased by 0.24 ms. This short run does not establish performance on other Macs or at full-screen 6K resolution.

| Measurement | Previous tank/terrain art | Updated tank/terrain art | Final packaged app |
|---|---:|---:|---:|
| Render interval, median | 16.67 ms | 16.66 ms | 16.66 ms |
| Render interval, p95 | 17.16 ms | 17.31 ms | 17.17 ms |
| Render interval, p99 | 17.43 ms | 17.88 ms | 17.44 ms |
| Render CPU work, median | 1.00 ms | 0.92 ms | See JSON |
| Metal GPU active time, median | 3.86 ms | 4.11 ms | Not traced |
| Metal GPU active time, p95 | 4.08 ms | 4.30 ms | Not traced |
| Metal GPU active time, p99 | 4.17 ms | 4.36 ms | Not traced |
| Visible draw calls, median | 233 | 225 | See JSON |
| Swift process CPU, median | 6.65% | 6.70% | 7.30% |
| Godot process CPU, median | 30.75% | 32.90% | 31.80% |
| Thermal state during trace | Nominal | Nominal | Not traced |

CPU percentages are fractions of one CPU core, not percentages of the entire Mac. GPU active time is the union of overlapping Godot encoder execution intervals per Instruments frame, excluding the first and last partial frames. It is not a utilization percentage or a power measurement.

## Controlled workload

- Apple M5 Max, macOS 26.6.2, Godot 4.7.2 Forward+ over Metal.
- Real native 30 Hz simulation and authenticated bridge, real battlefield/HUD, Canyon Pass, four tanks, animated treads, ground marks and four shot/explosion pairs per second.
- Both art passes: **1920 × 1080 physical pixels, 36-tile horizontal camera span**, foreground, identical motion route, full terrain visibility for the benchmark only, full effects and HUD scale 1.0. Normal matches retain fog of war.
- Ten seconds of warmup, fifteen seconds of clean cadence/CPU samples. A separate ten-second Game Performance capture starts after the clean sample window, so Instruments attachment does not contaminate those frame percentiles.
- The baseline copies the same native app and current Godot project, then substitutes only the tank constructor and terrain shader from `4f204b061e7de61da12208e69a78538dc0756412`. Pillboxes, particles, terrain layout, effects rate and camera remain identical.
- The final packaged pass uses the release template and exported PCK. It includes the subsequent particle UV correction found during screenshot review; it is a package/visual smoke test, not another isolated art comparison.

## Interpretation and limits

The GPU cost increased modestly while static tank mesh baking kept draw calls below the previous geometry. These measurements do not justify another engine migration. They also do not prove capacity for many more tanks, long battles or higher pixel counts.

The Godot Metal GPU timer returned unsupported zero values, so it is explicitly marked unavailable; the GPU numbers above come from Instruments instead. `frame_post_draw` measures rendering cadence, not display scanout. The traces contain presented-handler events, but their timestamps were not promoted to a verified display-presentation metric. Watts/energy and a mainstream Apple Silicon Mac still need measurement. Nominal thermal state alone does not prove low power consumption.

Only one paired pass was taken; small differences can reflect normal system variation. Earlier exploratory runs with window occlusion or tracing inside the sample window are excluded. Current and packaged screenshots were reviewed; the particle texture-sheet grid was corrected and verified absent in the packaged screenshot.

## Historical reproduction protocol

These commands describe the short artwork experiment, not a new long-match test.
Use the harness and compatible app-side benchmark implementation from commit
`6ee4a17` in an isolated checkout, with its prepared development bundle and the
art substitution below. Do not run this recipe with the current harness: its
normal workload, 30-second warmup, 600-second sample and trace overlapping the
sample window define a different experiment. Duration flags alone do not restore
the old trace schedule.

The saved aggregates record commit `4f204b061e7de61da12208e69a78538dc0756412`
with `working_tree_dirty: true` for all three passes. The later `6ee4a17`
snapshot retains the historical 10–25-second sample window and trace after
second 26; it is a protocol reference, not proof of the exact measured source.
Exact reproduction also requires the original prepared bundles/uncommitted art
and retained raw evidence. A fresh build of that snapshot is a new measurement.

For current measurements, use the explicit workload, timing, strategic-round and
paired tracing instructions in [LongMatchMatrix.md](../LongMatchMatrix.md).

Historical commands (run only with the compatible snapshot and prepared apps):

```sh
python3 Benchmarks/scripts/run_playable.py baseline --app /absolute/path/Incursion2.app --baseline-art 4f204b061e7de61da12208e69a78538dc0756412 --trace
python3 Benchmarks/scripts/run_playable.py current --app /absolute/path/Incursion2.app --trace
python3 Benchmarks/scripts/summarize_metal.py Benchmarks/Results/raw/baseline
python3 Benchmarks/scripts/summarize_metal.py Benchmarks/Results/raw/current
```

The isolated art baseline needs a development bundle containing `GodotGame`; an exported PCK bundle can run the current/package workload. Each run name must be new. The foreground battlefield closes automatically after 40 seconds.

Sanitized aggregates: [LiftUpComparison.json](LiftUpComparison.json). Local raw traces, frame samples, screenshots and process samples are retained under ignored `Benchmarks/Results/raw/final-baseline`, `final-current` and `packaged-final`; full traces are not committed because they can contain process and environment information.
