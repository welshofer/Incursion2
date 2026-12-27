# Incursion renderer comparison

This is an opt-in rendering benchmark, not a port of combat or multiplayer.
The normal Incursion 2 lobby and matches still use their existing code paths.

For current playable-match measurements, use [LongMatchMatrix.md](LongMatchMatrix.md).
The [7 September artwork comparison](Results/LiftUpComparison.md#historical-reproduction-protocol)
uses a pinned historical short-run protocol and compatible prepared apps; its
commands must not be mixed with the current long-match harness.

The renderer-only workload below has its own [results and validation limits](Results/Comparison.md).

## Shared workload

- The actual 64 × 64 River Valley terrain and procedural tank/prop meshes are
  exported from RealityKit into `Godot/fixture/scene.json` with vertices, normals,
  UVs, indices, materials, hierarchy and local transforms.
- 32 tanks, 52 animated tread links each, independently rotating hulls/turrets,
  and 100 active projectiles follow identical time-based formulas.
- Both cameras use a 48-unit horizontal orthographic span, 35° elevation, 45°
  azimuth, and the same slow camera path. The framing is never narrowed per engine.
- Textures, audio clips and 32 animated fog masks are shared byte for byte.
  Fog textures change at 10 Hz. This measures rendering/upload work; it does not
  benchmark combat AI, pathfinding, line-of-sight calculation or networking.
- Four bursts per second: 256 explosion sparks (1.2 s), 96 smoke particles (3 s)
  and 32 shot particles (0.25 s). Both use their native GPU particle systems.
  Lifetimes, sizes, speeds and emission counts match; stochastic distributions,
  built-in blending and lighting implementations are not pixel-identical.
- Both use one shadowed directional light plus an unshadowed fill; no MSAA, grain,
  motion blur, depth of field, temporal upscale or dynamic resolution. Native
  shadow implementations and lighting/exposure differ between engines.
- Audio is enabled quietly in both: the same cues at the same rate, with distance
  attenuation and spatial placement. Sound quality requires a separate listening
  pass; performance data cannot establish that one engine sounds better.

## Run

Godot 4.7.2 official macOS universal binary is unpacked under
`Benchmarks/.tools/Godot.app`; it is not installed system-wide.

```sh
python3 Benchmarks/scripts/prepare_fixture.py
xcodegen generate
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 \
  -configuration Release -derivedDataPath Benchmarks/.derived \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
python3 Benchmarks/scripts/run_benchmark.py realitykit --mesh budget --trace
python3 Benchmarks/scripts/run_benchmark.py godot-mobile --mesh budget --trace
```

Run RealityKit first after switching mesh mode: it exports that exact geometry
for Godot. `original` uses RealityKit's dense primitive defaults; `budget` uses
44-triangle beveled boxes and 352-triangle spheres. Normal Incursion 2 gameplay
now uses the bounded meshes too; the dense defaults remain available only as a
benchmark reference. Camera framing and the number of scene objects are unchanged.

Outputs under `Results/raw` include frame samples, one-second process/RSS/system
GPU samples, engine metadata, visual validation, and an optional Instruments
capture. Raw traces stay local and are excluded from Git.

## Measurement limits

Frame callback timing is labeled as such. Instruments presented-frame data and
GPU intervals are the independent checks. Godot's Metal backend may report zero
through its GPU-time API; zero is unavailable, never zero rendering cost.
System GPU percentages from IORegistry include all running apps. Process CPU is
reported as percent of one logical core. Thermal state is not a fan-speed or
power measurement. `powermetrics` requires administrator access here, so watts
and energy-per-frame remain unavailable unless measured separately.

Each run uses `caffeinate -di` to prevent idle display sleep while its process runs.
It does not bypass a locked screen. A lack of frame delivery invalidates the run.
The clock starts only after the benchmark is genuinely in the foreground; click
its playing field during startup if macOS does not activate it automatically.
Windows are fixed at the requested physical pixel dimensions on the primary
display. Changes in dimensions, prolonged stalls, or loss of foreground focus
invalidate a comparison. Use a unique `--name` for every attempt.

The first 20 seconds are warmup. A `--seconds 320` run therefore contains five
measured minutes. `--background --seconds 80` measures the foreground for 50
seconds, then hides/minimizes the window for 30 seconds. Process sampling continues
even if rendering callbacks stop. Earlier results without a foreground clock gate
are retained locally for diagnosis and excluded from published aggregates.

## Bot rounds and four active tanks

Run `python3 Benchmarks/scripts/run_bot_rounds.py DerivedData/BotRounds --max-quiet 10 --max-standoff 30`
to build the Swift probe, play 48 short bot rounds and retain per-second paths
and a summary by map and side. Use `--source PATH --check-build7` against a clean
export of 66d30aa to verify the [reference results](Results/Build7Combat.md).
The runner reads bot movement requests once per second. The longest stall
counts consecutive samples requesting movement within half a tile of the
anchor. Slow turns can contribute. Quiet intervals and contact use every tick.
Paths store tenths of a tile, health, visible opponent count and drive intent.
The separate standoff clock counts time with a visible rival, unchanged
health, no shot and no travel beyond one tile. The path check slides a
90-second window over each life without contact. It measures how far the
tank's route spans along its wider axis, including times when the tank
shoots or stops requesting movement.
These diagnostics use a separate process and are excluded from frame timings.

`rounds.csv` keeps exact counts for each match. A winner of zero is a draw.
First sighting uses the 30 Hz clock and −1 means the tank never saw a rival.
The four slots are Vanguard, Juggernaut, Scout and Vanguard. Reproduce
[Build 8](Results/Build8BotRounds.csv) with the original and swapped starts
in both fields. To isolate the armor rule, change only the Swift probe's
source tree in a new directory. Keep this comparison out of release builds.

```sh
comparison=DerivedData/Build8-sectors
mkdir -p DerivedData
mkdir "$comparison" &&
  git archive d67961a | tar -C "$comparison" -xf - &&
  patch -d "$comparison" -p1 < Benchmarks/Results/Build8-sectors.patch &&
  python3 -B Benchmarks/scripts/run_bot_rounds.py DerivedData/Build8-sector-results \
    --source "$comparison"
```

To check how much the original player slots influence the result, pass
`--rotate-classes` to the same commands with fresh output directories.
This assigns the Scout and Juggernaut to all 12 distinct pairs of slots.
The two Vanguards take the remaining slots. Each of the 48 starts runs
12 times, for 576 matches per rule. The final two columns of `rounds.csv`
identify the Scout and Juggernaut. In `summary.json`, `by_class` counts
each tank separately, so Vanguards have twice as many entries. The 48
original rounds are a subset of this experiment.

The playable runner also accepts `--workload four-tanks`. All four vehicles
drive two opposing lanes in Canyon Pass, traverse their guns, fire and use
abilities. This synthetic stress test keeps all four protected and in view.
Use `normal-effects` for actual combat with fog and bot decisions. Use the
same camera width and effects rate for both revisions.
