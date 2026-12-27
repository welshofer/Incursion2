# Long-match measurement matrix

The [September 2026 measurements](Results/BurnDownLongMatch-20260908.md) cover
four ten-minute samples at a 36-tile camera width. The
[build 7 comparison](Results/Build7.md) uses the current default of 24 tiles
and samples compositor presentation during selected windows. Keep the two
series separate. Mainstream Apple Silicon, full-run scanout and energy
still need independent measurements.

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

The v3 recorder streams frame rows directly to a partial file. It publishes a complete JSON file at exit, then the runner computes percentiles off the gameplay path. A bridge event carries the Swift simulation step costs, the preceding frame's JSON encoding cost and the current frame's decoding cost. Missing frames, dropped samples and incomplete map cycles invalidate a result. The runner isolates app settings and logs inside the run directory.

Compare `send_gap_ms` at the Swift encoder with `snapshot_delivery` at the Godot receiver. The latter groups samples before and after the first minute of scene time, excluding warmup. The expected live cadence is about 15 snapshots per second. A smooth render interval can hide a stalled simulation. For a memory investigation, add `--resource-probe` on both sides to log Godot's object, node, resource, texture and buffer counters once per second.

The optional `--display-trace` records Instruments Display against the Godot child process. Add `--display-seconds 20 --display-offset 45` for a bounded 20-second capture beginning 45 seconds after warmup. Align the trace's start date with the scene marker and keep only distinct Godot-attributed frames from the Display instrument's displayed surface intervals. Report `presented_span_s` and `presented_window_fraction` alongside the compositor swap interval percentiles. A trace window only supports a claim about that window. Display traces can become very large. Retain the raw traces locally because they include machine metadata.

On macOS, `physical_memory` comes from Darwin's per-process physical footprint counters. `resident_memory` remains a separate RSS measure. Paired process charges are useful for comparing builds but can include shared resources. Compare the first and last minute after warmup, inspect the individual samples for trends and report each process separately.

## Reproducing the Build 8 comparison

The [Build 8 report](Results/Build8.md#release-measurements) separates
completed and interrupted runs. Record whether the game is active during
Display windows. The trace attributes distinct surfaces to the Godot
process and may miss frames when a window is covered. Review the first
and last swap, the frame ID gaps and the CPU-to-display interval as well
as the rate. The CPU interval starts inside the rendering pipeline.

Use the [local package procedure](../Distribution/README.md#build-and-stage)
with clean exports of `6e5a028` and `d67961a`. The former adds timing
fixtures and four moving vehicles to Build 7. Verify the app fingerprints
against [the run record](Results/Build8.json). Keep every raw output name
unique. For each workload, run the two builds in order 7/8, 8/7 and 7/8.
Use a Display window offset of 45, 285 and 525 seconds respectively.

```sh
# Set app, name, offset and workload for each run.
# Workloads are normal-effects and four-tanks.
python3 -B Benchmarks/scripts/run_playable.py "$name" --app "$app" \
  --battle-length strategic --workload "$workload" --span 24 \
  --warmup 30 --duration 600 --resource-probe --display-trace \
  --display-seconds 20 --display-offset "$offset"
```

Use the [control and deployment probes](#control-and-deployment-probes)
with `--resource-probe` on both builds. For the local picker in Build 8,
compare `--field-cache off`, `--field-cache bridge` and `--field-cache routes`.
Only the last keeps the two large static fields between visits. For a
complete match set `--workload normal --battle-length strategic --span 24
--warmup 0 --duration 1860 --complete-round --resource-probe`. The timeout
allows a minute beyond the time limit. A successful run records the winner
and actual duration. Compare native fullscreen using the physical drawable
dimensions and `--fullscreen`, then repeat with `--reduced`.

## Reproducing the build 7 comparison

The local results include the complete first pair and a second build 7
run. The two control sequences for each pair are much shorter and all
three pairs of those completed. The procedure below includes the intended
order and offsets for finishing the full long-match series. Keep a paused
or interrupted match out of the totals.

Use a separate directory inside `DerivedData` for the reference. The
[measurement patch](Results/Build7-reference.patch) adds timing callbacks,
enables scripted input and sets up the map probe on the original build 6
source. Copy the build 7 recorder into that tree and share the installed
[Godot tools](../GodotGame/README.md#runtime-setup). These commands leave
the development checkout on its current revision.

```sh
ref=DerivedData/Build6-measurement
mkdir -p DerivedData
mkdir "$ref" &&
  git archive 8723cf8 | tar -C "$ref" -xf - &&
  patch -d "$ref" -p1 < Benchmarks/Results/Build7-reference.patch &&
  cp GodotGame/playable_benchmark.gd "$ref/GodotGame/" &&
  ln -s "$PWD/Benchmarks/.tools" "$ref/Benchmarks/.tools"
```

Prepare each [local package](../Distribution/README.md#build-and-stage)
from its own directory. Run the build 7 Python harness for both apps.
Set `app` to the selected bundle and give every run a unique `name`.
Use build order 6/7, 7/6, 6/7. Set `offset` to 45, 285 and 525 seconds
respectively, using the same value within each pair.

```sh
python3 -B Benchmarks/scripts/run_playable.py "$name" --app "$app" \
  --battle-length strategic --workload normal-effects --span 24 \
  --warmup 30 --duration 600 --resource-probe --display-trace \
  --display-seconds 20 --display-offset "$offset"
```

### Control and deployment probes

Use a packaged local Release app. The following examples assume the variable `app` points to the app bundle. Every run needs a new output name.

```sh
python3 -B Benchmarks/scripts/run_playable.py b7-controls --app "$app" \
  --battle-length strategic --workload normal-effects --span 24 \
  --control-probe --warmup 8 --duration 60
python3 -B Benchmarks/scripts/run_playable.py b7-switches --app "$app" \
  --battle-length strategic --workload normal-effects --span 24 \
  --map-cycles 20 --warmup 9 --duration 155 --resource-probe
```

The control probe injects short key presses through the normal Godot event path. It varies their spacing deterministically between 319 and 481 ms to sample different phases of the host clock. It reports periodic samples separately from extra tap sends and matches local render feedback to Swift receipts by ID. Turn measurements start when the input state changes and end on the first submitted frame with visible angular movement.

The `injected_key_to_*` metrics include event queuing. They are null unless every injected press can be paired with its own outcome. The `press_to_*` metrics begin at the game input callback. Neither captures a physical switch or display scanout. The network tests separately exercise Swift packet encoding and two drivers on a virtual clock.

The deployment probe alternates Canyon Pass and the small bridge, returning to River Valley each time. The load timer runs until the first draw of the new deployment. Compare footprint samples taken between 0.65 and 3 seconds after each River Valley return. Keep deployment pauses separate from in-match hitches. If the Metal texture counter wraps beyond total reported video memory, the reducer flags that series as unavailable. The per-process physical footprint remains independent.

Energy remains null until an independent instrument supplies it. Use an appropriately authorized energy measurement tool or external meter, document sampling interval, units, system-versus-process scope and baseline or idle subtraction, and retain raw records. Pair results only if config, actual drawable size, camera span, app provenance and instrumentation agree.

## Harness verification (2026-09-08)

Local functional smoke only, M5 Max: `perf1-smoke-final` ran the actual bundled Metal scene with normal workload, 2-second warmup and 4-second sample, reporting 1920 × 1080 drawable pixels, 36-tile camera width, native tick 180 and 240 frame samples. The earlier `perf1-smoke-effects` exercised configurable 1280 × 720 with synthetic effects. The normal screenshot was inspected and shows restricted fog visibility. These short runs overlapped native testing and are **not performance comparisons**. Raw evidence remains in the implementer's ignored `Benchmarks/Results/raw/` directories; final paired data must be retained by the integrating run. Energy and verified presentation were null as intended.
