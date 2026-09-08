# Long-match measurement matrix

The initial available-device matrix is complete: [8 September 2026 results](Results/BurnDownLongMatch-20260908.md). All four ten-minute M5 Max samples passed, with one normal/effects pair per resolution. This document remains the protocol for repeated comparisons; mainstream Apple Silicon, energy and verified display presentation are pending external measurement.

Run from the Incursion 2 checkout with a freshly built app. Keep the app foreground, the same map/seed, camera width **36 tiles**, display scale/refresh, effects settings, power source and tracing policy for both sides of each pair. Record app revisions, macOS, chip, physical display dimensions, refresh rate and power mode. Do three alternating A/B pairs per row, allowing thermal state to settle before each. Do not compare traced A against untraced B. `--app` selects the prepared revision; use the same harness implementation in both apps.

| Device | Drawable pixels / mode | Workload | Warmup / sample | Status |
|---|---|---|---|---|
| Available M5 Max | 1920 × 1080 window | normal | 30 / 600 s | One local sample completed |
| Available M5 Max | 1920 × 1080 window | normal-effects | 30 / 600 s | One local sample completed |
| Available M5 Max, user's display | 6016 × 3384 fullscreen, **verify physical size before run** | normal | 30 / 600 s | One local sample completed; exact dimensions verified |
| Available M5 Max, user's display | same fullscreen | normal-effects | 30 / 600 s | One local sample completed; exact dimensions verified |
| Mainstream Apple Silicon Mac | 1920 × 1080 window + its native fullscreen | both | 30 / 600 s each | External device pending |

Repeat these commands for each prepared app and repetition, changing the unique result name:

```sh
python3 Benchmarks/scripts/run_playable.py A-1080-normal-1 --app /absolute/A/Incursion2.app --width 1920 --height 1080 --span 36 --warmup 30 --duration 600 --workload normal --battle-length strategic
python3 Benchmarks/scripts/run_playable.py A-1080-effects-1 --app /absolute/A/Incursion2.app --width 1920 --height 1080 --span 36 --warmup 30 --duration 600 --workload normal-effects --effects-per-second 4 --battle-length strategic
python3 Benchmarks/scripts/run_playable.py A-display-normal-1 --app /absolute/A/Incursion2.app --fullscreen --width 6016 --height 3384 --span 36 --warmup 30 --duration 600 --workload normal --battle-length strategic
python3 Benchmarks/scripts/run_playable.py A-display-effects-1 --app /absolute/A/Incursion2.app --fullscreen --width 6016 --height 3384 --span 36 --warmup 30 --duration 600 --workload normal-effects --effects-per-second 4 --battle-length strategic
```

Use the actual attached display pixel dimensions for fullscreen, including the mainstream Mac. The tool rejects window clamping or a different drawable size. It reports viewport, window and screen pixels plus scale; do not equate logical desktop points to physical pixels. A 1080p window that the system cannot fit is a failed row, not silently a smaller benchmark.

`normal` leaves native spawn locations, vulnerability, fog, three bots and match rules intact. Player 1 follows the repeatable forward/reverse firing route. `normal-effects` adds four synthetic shot/blast pairs per second to that same simulation, clearly separating sustained rendering stress from naturally generated combat effects. `legacy-stress` preserves the earlier full-visibility, invulnerable four-human stationary-opponent setup for historical short comparisons. It is not normal-match evidence. A natural match ending or simulation stall before completion fails the run; retain the failure and report its duration rather than publishing an idle result screen as a long battle. The explicit `--battle-length strategic` option selects the same 50-kill, 30-minute preset available in the lobby and records it in config and summary. Use the same preset for every paired run. Victory conditions remain active; an early finish still fails measurement.

Artifacts live in `Benchmarks/Results/raw/<name>`: exact config, per-frame framework CPU/GPU timings, submission intervals, screenshot, process samples and summary. `ps` CPU is a lifetime-average utilization estimate in percent of one core, not per-frame CPU work. Framework CPU excludes Swift simulation. A zero unsupported Godot GPU timer is marked unavailable; use a Metal/Game Performance trace for real GPU active work. Add `--trace` equally to both sides to capture a ten-second trace starting at the sample boundary. Preserve the trace and report its narrower interval; it does not cover the whole 600-second run.

Verified scanout/presentation and energy remain JSON null until an independent instrument supplies them. Inspect presented-handler/scanout semantics before reporting latency or presented FPS. Use an appropriately authorized energy measurement tool or external meter, document sampling interval, units, system-versus-process scope, baseline/idle subtraction, and retain raw records. Do not infer watts from GPU percentage, thermal state or render cadence. Pair results only if config, actual drawable size, camera span, app provenance and instrumentation agree. Publish p50/p95/p99 CPU/GPU work and render interval separately, native tick progress, failures, repetitions and the remaining unavailable fields.

## Harness verification (2026-09-08)

Local functional smoke only, M5 Max: `perf1-smoke-final` ran the actual bundled Metal scene with normal workload, 2-second warmup and 4-second sample, reporting 1920 × 1080 drawable pixels, 36-tile camera width, native tick 180 and 240 frame samples. The earlier `perf1-smoke-effects` exercised configurable 1280 × 720 with synthetic effects. The normal screenshot was inspected and shows restricted fog visibility. These short runs overlapped native testing and are **not performance comparisons**. Raw evidence remains in the implementer's ignored `Benchmarks/Results/raw/` directories; final paired data must be retained by the integrating run. Energy and verified presentation were null as intended.
