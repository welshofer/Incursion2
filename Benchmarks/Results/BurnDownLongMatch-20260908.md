# Long-match results — 8 September 2026

All four ten-minute samples completed on the M5 Max at their requested resolutions, with an unchanged **36-tile camera width**. Median render intervals ranged from **16.67 to 16.68 ms**; the largest whole-run p99 was **20.13 ms**. These are render-update timings with a 60 Hz cap, not independently verified display presentation. This is one normal/effects pair at each resolution, not a statistical before/after comparison.

| Run | Render interval p50 / p95 / p99, ms | Framework CPU work p50 / p95 / p99, ms | Metal render-group active p50 / p95 / p99, ms | Final native tick |
|---|---|---|---|---:|
| 1080p normal | 16.67 / 18.96 / 20.01 | 0.55 / 0.75 / 0.82 | 2.10 / 2.16 / 2.20 | 18,894 |
| 1080p effects | 16.68 / 19.01 / 20.13 | 0.60 / 0.81 / 0.89 | 2.17 / 2.32 / 2.41 | 18,900 |
| 6K normal | 16.67 / 19.02 / 20.13 | 0.62 / 0.82 / 0.89 | 6.54 / 8.20 / 10.28 | 18,900 |
| 6K effects | 16.67 / 19.02 / 20.06 | 0.63 / 0.81 / 0.89 | 6.61 / 8.02 / 9.04 | 18,894 |

All ten one-minute buckets of every run are retained in the JSON. Their median intervals range from 16.64 to 16.74 ms. The simulation continued through the samples; no early match completion, three-second simulation stall, resolution mismatch or timeout was reported.

| Run | Swift CPU, median | Godot CPU, median | Godot resident memory, first → last minute medians | Render samples |
|---|---:|---:|---:|---:|
| 1080p normal | 5.1% | 24.3% | 324.8 → 350.2 MiB | 36,001 |
| 1080p effects | 5.1% | 25.1% | 327.2 → 351.1 MiB | 36,001 |
| 6K normal | 5.6% | 24.6% | 325.8 → 345.9 MiB | 36,001 |
| 6K effects | 5.3% | 27.5% | 327.1 → 350.0 MiB | 36,002 |

CPU percentages are lifetime-average process estimates from `ps`, measured in percent of one CPU core. Framework CPU work excludes the native Swift simulation. Resident memory includes the harness retaining every per-frame sample until the end, so the increase does not establish a gameplay leak. These measurements are not watts, energy, total-system CPU percentages or fan-noise measurements.

## GPU evidence

Each run includes a ten-second Game Performance trace starting at the sample boundary and **overlapping** the 600-second cadence sample. GPU values describe that narrower trace, not the whole battle. Thermal state was nominal in those traces only; there are no presented-handler rows or verified scanout measurements.

Instruments assigns some auxiliary blit/compute submissions separate numeric IDs. Treating every ID as a rendered frame incorrectly produced a 0.016 ms effects median. The reviewed helper now identifies render-containing groups through Vertex/Fragment channels or Render Command labels, unions all intervals within each group, and excludes its first/last boundary groups. It retains auxiliary-only groups separately and includes every active Godot interval in the all-process temporal union, including unassigned IDs and boundaries. Categories overlap and must not be summed. Three regression fixtures cover grouping, overlap, missing IDs and boundary handling.

| Run | Included render groups | Auxiliary-only groups | All-process active / observed span | Fraction of observed span active |
|---|---:|---:|---:|---:|
| 1080p normal | 599 | 1 | 1259.73 / 9985.68 ms | 12.62% |
| 1080p effects | 598 | 601 | 1311.02 / 9985.85 ms | 13.13% |
| 6K normal | 598 | 603 | 3803.38 / 9984.66 ms | 38.09% |
| 6K effects | 537 | 539 | 3587.94 / 8974.65 ms | 39.98% |

The observed span is first active start to last active end: about 9.99 seconds in the first three captures and 8.97 seconds in the final 6K effects capture. The shorter capture contains fewer GPU groups; time outside that observed span is not treated as measured idle time. The active fraction is a temporal union of this process's recorded GPU work, not a hardware utilization counter. Instruments render groups do not establish displayed frames.

## Workload and provenance

- Apple M5 Max, 18 CPU / 40 GPU cores, 128 GB, macOS 26.6.2. Main Pro Display XDR physical resolution was verified as 6016 × 3384. During the matrix the Mac was on AC power (`pmset` AC `powermode=2`); power settings were not changed. Display refresh/scanout was not independently captured. Godot's screen-awake assertion was active.
- One immutable local Release package, version 0.1.0 (1), Godot 4.7.2 release template with exported PCK, Forward+ over Metal. Package location: `Distribution/builds/burndown-20260908/Incursion2.app`.
- Canyon Pass, 64 × 64, seed 9; native 30 Hz simulation; player 1 medium, bots light/heavy/medium. Normal vulnerability, spawn locations, fog and AI remain active. Strategic rules are 50 kills / 30 minutes.
- The same wall-clock forward/reverse and firing route is used in all runs. Normal AI and input timing can lead to different combat outcomes and visible objects; these are workload comparisons, not an isolated measurement of particle overhead.
- Thirty-second warmup, 600-second sample. Normal-effects adds four synthetic shot/blast pairs per second to the normal simulation. Those added effects are a rendering stress load, not additional damage. Reduced effects are off, HUD scale 1.0, minimap on. Chronological order: 1080 normal, 1080 effects, 6K normal, 6K effects.
- No native/Godot builds or asset renders overlap the samples. A reporting-only three-fixture Python check (0.000 seconds) and existing-XML reprocessing (under 0.2 seconds per trace) ran during the third sample; they did not change the package or workload. Other user applications and OS background activity were not stopped.
- CI reconciliation changed only a test; GPU reconciliation changed reporting tools. Harness commit IDs differ in the JSON, but the runtime package and capture driver are unchanged. Each sample ended with a clean source tree. Both reporting reconciliations received independent review.

Executable SHA256: `4fe63759bfdb847c1f2c865d40978a563bd7ba491afe5bacf255746debe1c095`. Content: `7a64e6b9f68ad8e59ec8755f4572c4357755bc1fd08f898c2a08baa349b055fd`. Rules: `42305621bab64c6102a3334926dcfb7c034be8cabc8980d46b82c697f85b8eb3`.

## Limits and next acceptance

These results establish completion and observed timing for four tanks on this M5 Max. They do not establish many-unit headroom, multiplayer network performance, energy/fan behavior, verified display presentation, performance on mainstream Macs, or an improvement over an earlier engine/art version. Only one sequential pair per resolution was run; the protocol's three alternating repetitions remain a future confidence check.

PERF-1's harness and available-device matrix are delivered, with external measurement incomplete. A mainstream Mac was not accessible; noninteractive power-tool access requires a password, so energy remains null. FUNC-1's signed two-Mac Game Center match remains blocked because the user confirmed the second Mac/account is not ready. The local package intentionally disables Game Center. No TestFlight/App Store upload or notarization was performed.

[Sanitized aggregates](BurnDownLongMatch-20260908.json) include all frame-work percentiles, minute buckets, memory summaries, capture configuration and app fingerprints. Original traces, per-frame samples, screenshots, process logs and the discarded aggregate logs remain locally under ignored `Benchmarks/Results/raw/burndown-*` and `Benchmarks/.verification/`. Traces are not committed because they can contain process/environment data. Actual packaged screenshots from all four runs were inspected.

[Reproduction protocol](../LongMatchMatrix.md) · [Local acceptance](../../Distribution/LocalAcceptance-20260908.md) · [Full plan and burn-down record](../../lift-up-plan-20260907-1.md#burn-down--20260907).
