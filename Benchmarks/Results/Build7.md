# Build 7 playability checks

26 December 2026 UTC · Incursion 2 – The Crossing · macOS 0.1.0 (7)

Build 7 kept delivering 15 fresh game states per second through two ten-minute
battles. In the matched build 6 run the rate fell to 9.2 after the first minute
even as the renderer kept drawing about 60 frames per second. The local turn
preview also reduced the typical delay to see the hull turn from 85 to 16 ms.
The two builds had similar memory footprints. The [per-run data](Build7.json)
includes the package fingerprints, samples by minute and all three control pairs.

The local Release ZIP was extracted and checked with `codesign --verify --deep --strict`.
Its Swift executable, Godot helper, battlefield pack and Crossing pack matched the
source package byte for byte. The bundled content and rules fingerprints matched
the source tree. The package uses local signing with Game Center disabled.
The measured app is arm64. A separate unsigned Release build compiled for
both arm64 and x86_64. Runtime testing used Apple Silicon only.

The repository verification script passed 152 Swift tests, 17 standalone
Godot suites and 19 Python tests. A 40-second virtual-clock regression
checks both solo pause and focus loss. The first shot after returning must
be accepted on the next tick without simulating the paused interval.
An active host freeze has separate tests for discarding delayed commands.

## Bridge playtest

![Two Juggernauts contest the rebuilt battery in River Valley. The countdown pauses at 22.1 seconds.](../../Docs/Playtest/Defense.png)

This is a scripted match using the packaged Godot renderer. A separate local
Swift fixture put a Juggernaut in firing range, waited for each reload, fired
four shots, laid a mine and moved closer. After the rebuild, the fixture
introduced an opposing Juggernaut. The clock held at 237 of 900 ticks.
An uncontested run reached 900 ticks, awarded one defense and left kills
unchanged. The label moves below the gun to leave the barrel visible.

Five fresh launches of the extracted app used separate settings directories.
Synthetic presses began 300 ms after the scene marker. All five initial shots
fired, and all 55 commands received a matching feedback frame and local reply.
During development, a repeated window activation had cleared a pending command.
Tests now distinguish that notification from an actual loss of focus or pause.

## Packet loss and recovery

The [Swift route test](../../Tests/TankArenaActionDeliveryTests.swift) ran two
drivers and the game's packet serializer on a virtual clock. It passed a fire,
mine and ability together through a deterministic delay, loss and reordering
test. Round-trip times of 0, 60 and 120 ms were crossed with 0%, 1% and 5%
scheduled packet loss in both directions. Each case ran twice. The second
pass also discarded the first command packet and first acknowledgment and
delayed a duplicate retry behind a newer packet.

| Simulated RTT | Host decision | First reply | Host decision with forced drops | First reply with forced drops |
| --- | ---: | ---: | ---: | ---: |
| 0 ms | 34 ms | 34 ms | 67 ms | 108 ms |
| 60 ms | 67 ms | 98 ms | 100 ms | 202 ms |
| 120 ms | 67 ms | 128 ms | 134 ms | 232–296 ms |

All 18 cases produced exactly three distinct accepted actions in the same
host tick. A second set of presses during a 3.2-second blackout never fired
on recovery. An old packet deliberately delivered after recovery expired.
These figures describe the scripted cases. GameKit matchmaking, relay
latency and real peer disconnection still require two signed-in Macs.

## Measurement conditions

The reference uses build 6 source at `8723cf8` with the same streaming recorder,
measurement callbacks and scripted route selection as the candidate. The
reference keeps the build 6 clock, controls, simulation and visuals. Both
packages used Godot 4.7.2 Forward+ on Metal, windowed at 1920 × 1080 on an
Apple M5 Max running macOS 27.3.1. The display reported 6016 × 3384 pixels.
The camera used the game's 24-tile default. The September matrix used 36
tiles, so those older results are separate.

The normal-effects route uses Canyon Pass, one Vanguard, three bots, fog,
the strategic round rules and four added shot/blast pairs per second. The
control and deployment probes replace the drive pattern. All measurements
come from the playable app. The separate bridge fixture supplies the screenshot.
See the [measurement procedure](../LongMatchMatrix.md) for recorder details.

## Ten minutes in battle

![Build 6 fell below 10 updates per second for most of the match. Build 7 kept delivering 15 per second. Both memory curves flattened near 1,200 MiB.](Build7.svg)

The chart compares the first pair. Each point covers 60 seconds after a
30-second warmup. The table adds a second build 7 run. Two subsequent
build 6 attempts reached the pause menu and the recorder rejected both
incomplete samples. We stopped the windowed runs at that point. The evidence
is one matched pair and a repeat on a single Mac. The planned three-pair
long-match comparison remains incomplete.

| Host and renderer | Build 6 | Build 7 | Build 7 repeat |
| --- | ---: | ---: | ---: |
| Swift ticks recorded during the 600 s sample | 17,978 | 18,000 | 18,000 |
| Game states decoded by Godot | 5,669 | 9,000 | 9,000 |
| Updates/s after the first minute of scene time | 9.16 | 15.00 | 15.00 |
| Gap between updates after minute one, p95 | 216.1 ms | 67.4 ms | 83.2 ms |
| Gaps over 150 ms, entire sample | 1,488 | 1 | 0 |
| Longest gap between decoded states | 383.6 ms | 203.8 ms | 100.9 ms |
| Longest gap between Swift sends | 389.4 ms | 68.9 ms | 71.0 ms |
| Swift simulation step, p95 | 0.30 ms | 0.18 ms | 0.19 ms |
| Swift JSON encode, p95 | 0.40 ms | 0.23 ms | 0.22 ms |
| Godot JSON decode, p95 | 0.16 ms | 0.17 ms | 0.17 ms |
| Godot render CPU work, p95 | 0.38 ms | 0.39 ms | 0.40 ms |
| Time between submitted frames, p99 | 18.5 ms | 17.5 ms | 21.8 ms |
| Render intervals over 50 ms | 0 | 1 | 0 |
| Longest render interval | 32.9 ms | 176.2 ms | 34.9 ms |

Build 6 sent close to 15 updates per second in the measured part of the
first minute, then frequently delivered several ticks together. The Swift
clock now requests timely wakeups for the active match and sleeps to the
next simulation boundary. The change lets Godot receive each update on time
even while the native lobby is hidden.

In the first build 7 run, one 176 ms render pause at 598.9 seconds of scene
time coincided with the 204 ms gap. Swift sent the three affected snapshots
at intervals of 67.6, 65.7 and 66.6 ms. Godot processed them within 2 ms of
each other on recovery. The cause of that single render pause is unknown.

### Presentation and memory

Instruments Display recorded 20 seconds per run, about 3.3% of each
measurement. Both paired windows began 45 seconds after warmup. The
repeat used a 285-second offset. Counting only distinct frames displayed
for the game process yielded 1,196, 1,198 and 1,200 frames respectively.
The p99 interval between compositor swaps was 16.67 ms in all three
windows. The largest intervals were 50.0001, 33.33 and 33.33 ms.
These windows exclude the late render pause. They cannot establish
presentation across an entire match or physical input-to-screen latency.

| Memory in MiB | Build 6 | Build 7 | Build 7 repeat |
| --- | ---: | ---: | ---: |
| Godot physical footprint, first minute median | 1,051.6 | 1,050.9 | 1,080.2 |
| Godot physical footprint, last minute median | 1,197.1 | 1,195.3 | 1,176.2 |
| Godot physical footprint, sampled peak | 1,197.5 | 1,201.5 | 1,181.7 |
| Swift physical footprint, last minute median | 22.6 | 22.5 | 22.4 |
| Godot resident memory, median | 529.0 | 525.4 | 526.3 |
| Swift resident memory, median | 61.2 | 61.5 | 61.3 |

Each renderer's physical footprint rose early and leveled off by the
seventh measured minute. All 595 resource samples per run showed a constant
resource count within the run, 377 in build 6 and 378 in build 7. Godot
reported 121.1 MiB of textures in every sample. The source of the earlier
growth in process footprint is unresolved. These data support neither a
memory savings claim nor a leak diagnosis. The route without extra effects,
energy use, fullscreen performance and a mainstream Mac remain separate
checks.

## Steering, aiming and firing

Each build ran three 60-second control sequences after eight seconds of warmup.
We alternated the build order 6/7, 7/6 and 6/7. Each sequence changed the
hull or turret input 47 times and injected 148 short key presses. The gaps
between taps varied from 319 to 481 ms. Both builds responded to all 141
turns. Each table entry below is the median of the three run statistics.

| From input state change to the first submitted frame with motion | Build 6 | Build 7 |
| --- | ---: | ---: |
| Hull, median | 84.8 ms | 16.2 ms |
| Hull, 95th percentile | 116.1 ms | 17.5 ms |
| Turret, median | 99.1 ms | 16.4 ms |
| Turret, 95th percentile | 132.4 ms | 18.2 ms |
| Periodic steering samples per second | 22.0 | 30.0 |

The build 6 sampler delivered 30.0, 22.0 and 20.0 updates per second.
Build 7 preserved fractional time and stayed at 30.0 across all three runs.
The first visible movement includes the local one-tick turn preview. Swift
still decides where each projectile goes, when it can fire and what it hits.

Build 7 paired all 444 tap IDs with a HUD frame and a reply from Swift.
Swift accepted 24 shots, six mines and 12 abilities. It rejected 243
presses during reload, 75 during cooldown and 84 as blocked. None expired.
Build 6 lacks the individual tap and reply IDs needed for this measurement.

| Build 7 local tap timings, 95th percentile | First feedback frame | Reply received |
| --- | ---: | ---: |
| From synthetic key injection, including Godot queuing | 35.2 ms | 50.9 ms |
| From the game input callback | 20.0 ms | 34.5 ms |

A feedback frame can show a pending command. The reply reports the actual
decision. These timings exclude physical keyboard latency and screen scanout.
They describe solo play. The simulated multiplayer cases above measure a
different path.

## Switching fields

One run per build made 20 trips away from River Valley and back. Alternate
trips went to Canyon Pass and the small bridge. Timing starts with the
deployment request and ends at the first submitted frame of the new field.
It includes the Swift response as well as loading and rendering.

| 40 deployments per build | Build 6 | Build 7 |
| --- | ---: | ---: |
| Median request to draw | 68.7 ms | 59.4 ms |
| 95th percentile | 266.1 ms | 72.5 ms |
| Longest request to draw | 2,933.1 ms | 122.3 ms |
| Render intervals over 50 ms | 24 | 11 |
| Godot footprint on the first five returns, median | 1,406.5 MiB | 1,409.1 MiB |
| Godot footprint on the last five returns, median | 1,401.0 MiB | 1,402.0 MiB |
| Swift footprint on the last five returns, median | 22.8 MiB | 22.4 MiB |

The longest build 6 switch occurred during a gap in host updates. A separate
pilot of threaded asset loading reached 450 ms at the 95th percentile. Build
7 instead prepares the packed scene before Swift sends the new state and
instantiates it when the state arrives. All 11 remaining long frames
occurred entering the small bridge. One switch can span multiple frames.

Repeated returns showed no sustained footprint increase in either build.
Godot's texture counter exceeded its own reported total video memory in
three samples on each build. That counter is excluded. The footprint figures
use the independent macOS process counters, sampled 0.65–3 seconds after each
return. These results cover one machine and one sequence per build.
