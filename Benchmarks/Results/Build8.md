# Build 8 · Opponents and armor

Incursion 2 – The Crossing · 0.1.0 (8) · 27 December 2026 UTC

**All 192 tanks saw a rival.** The first sighting came at a median of
19 seconds. No match ended scoreless. Scout, Vanguard and Juggernaut
reloads still take 5, 7.5 and 10 seconds. The new armor rule rewards an
aimed shot at the rear of the same flank.

[Per-round results](Build8BotRounds.csv) · [Timing and simulation data](Build8.json) ·
[Reproduction](../README.md#bot-rounds-and-four-active-tanks) ·
[Signed playtest checklist](../../Distribution/README.md#build-8-playtest)

## Finding the fight

![The same Scout retreated into the east edge on Build 7. In Build 8 it crossed Old Crossing and found a rival on the west bank.](Build8.svg)

The two traces show one Scout in the same matchup at one-second intervals.
The background shows selected roads, water and cover. In the old run,
the tank kept trying to drive through the east edge at 15 HP. That particular
failure also has a [regression test](../../Tests/TankArenaBotRecoveryTests.swift)
that starts wounded, with no available repairs, for each hull size.

We replayed the [Build 7 fixtures](Build7Combat.md#bot-rounds) on both maps.
Seeds 1–12 ran on original and swapped starts, 12 minutes or 10 kills per
match. Slots 1–4 were Vanguard, Juggernaut, Scout and Vanguard. All four
used the production Swift bot and simulation code. Build 7 reproduced the
original counts. Repeating Build 8 from its packaged source tree reproduced
the entire 48-row CSV byte for byte.

| Measure | Build 7 | Build 8 |
|---|---:|---:|
| Quiet time across all bot ticks | 55.19% | 0.00% |
| Live time with a visible rival | 9.46% | 28.94% |
| Longest movement request with little progress | 693 s | 17 s |
| Longest standoff with a visible rival | 37.7 s | 9.4 s |
| Tanks without contact at 60 s | 94 | 43 |
| Tanks that never saw a rival | 29 | 0 |
| First sighting, median among tanks with contact | 25.8 s | 19.0 s |
| Deaths to neutral turrets / all deaths | 434 / 651 | 350 / 1,420 |
| Turret captures / completed defenses | 144 / 15 | 61 / 43 |
| Rounds with a contested turret | 3 | 15 |
| Time limits / draws / scoreless games | 47 / 21 / 8 | 24 / 7 / 0 |
| Median highest kill count | 2 | 9.5 |

A quiet spell still requires a living tank to stay within one tile for at
least 60 seconds with no visible opponent, fired shot, HP change or active
defense. Zero quiet time leaves plenty of travel, reloads and short stops.
The movement check samples a half-tile radius once per second. Turns count.

Two extra checks catch behavior that can look busy in the totals.

- A standoff counts ticks with a visible opponent, no shot, unchanged HP
  and movement within one tile. During development, two tanks watched
  each other around a corner for nearly seven minutes. Their shots clipped
  the building and both preferred destinations were inside cover. Either
  tank can now step aside for a firing angle. Tests cover both directions
  and all three hulls.
- The path check looks for small loops, including when a tank shoots.
  Among 3,435 overlapping 90-second windows alive without an opponent in
  sight, the smallest span along the wider axis was 6.4 tiles. Build 7 had
  58,758 windows under three tiles. This check cannot certify every route.

| Build 8 starts | First sight | Live contact | Neutral deaths / all | Captures | Defenses | Contested rounds | Draws |
|---|---:|---:|---:|---:|---:|---:|---:|
| River Valley, original | 25.2 s | 28.9% | 88 / 373 | 21 | 12 | 5 | 3 |
| River Valley, swapped | 20.9 s | 27.9% | 119 / 379 | 16 | 11 | 6 | 0 |
| Canyon Pass, original | 25.4 s | 31.0% | 81 / 345 | 15 | 14 | 1 | 2 |
| Canyon Pass, swapped | 15.7 s | 28.0% | 62 / 323 | 9 | 6 | 3 | 2 |

Bots fired 8,711 shells, laid 294 mines, made 1,404 smoke screens, sent
1,501 radar pings and called 220 artillery strikes. They used 1,022 repairs,
438 shields, 725 speed boosts, 119 ammo cases, 182 attack boosts and
42 blasts. [Controlled encounters](../../Tests/TankArenaBotTacticsTests.swift)
also check when a bot should withhold a charge or pass a supply.
The JSON breaks these counts down by map and starting side.

## Making a flank count

![A scripted Vanguard shot hits the rear of the yellow tank on the Training Ground. The shooter sees REAR ARMOR.](../../Docs/Playtest/Armor.png)

The image uses the packaged Godot scenes with a scripted Swift training
host. The label stays beside the shooter. A blind hit reveals no target.
The incoming arc belongs to the victim and follows the struck side of the hull.

The [armor tests](../../Tests/TankArenaArmorTests.swift) cover 864 centered
shots across all class pairs, distances of 3, 8 and 18 tiles, four hull
headings, two turret headings and four approach directions. Centered shots
retained the [previous damage table](Build7Combat.md#direct-hits). A close
Vanguard still needs **five frontal, four side or three rear hits** to
destroy a 120 HP Vanguard. The first shot is ready at the start, so the rear
approach saves 15 seconds of reloading.

| Close Vanguard broadside | Near the nose | Middle | Near the engine |
|---|---:|---:|---:|
| Forward projection of the first contact | +0.60 tile | 0 | −0.60 tile |
| Build 7 | 32 HP | 32 HP | 32 HP |
| Build 8 | 25 HP | 32 HP | 39 HP |

The contact is measured on the existing circular hit volume. The hull
heading at impact controls armor. The turret can swivel or the tank can
reverse. Swift applies one multiplier after the existing boost and distance
calculation. Mines, artillery, blast cases and structures retain their rules.

### Balance needs human play

In another 48 rounds we kept the new bots and restored only the
[old directional rule](Build8-sectors.patch) for the comparison. The
Juggernaut won 27 rounds with sectors and 22 with continuous contact.
The Scout won three and two respectively. The two Vanguards combined won
11 and 17. Seven games ended in draws under each rule. Continuous contact
gives the intended damage gradient, but the heavy tank remains strong.
Swapping starts does not remove every slot effect. Human players still
need to judge whether glancing hits and corner contacts match what they see.

### Does the starting slot explain the Juggernaut's lead?

The original roster gave the heavy its lowest win count of any assignment.
To separate the effect of a tank's slot, we put the Scout and Juggernaut
in every distinct pair of slots, with two Vanguards in the others. All 12
rosters played both maps, both sets of starts and the same 12 seeds.
Those [576 matchups](Build8ClassMatchups.csv) include the original 48.
The old and new armor runs reproduced their original 48 results, including
the recorded paths.

| Winner | Old sectors | Hull contact | Hull contact on River Valley | Hull contact on Canyon Pass |
|---|---:|---:|---:|---:|
| Scout | 21 | 27 | 16 | 11 |
| Both Vanguards combined | 62 | 73 | 47 | 26 |
| Juggernaut | 467 | 439 | 206 | 233 |
| Draw | 26 | 37 | 19 | 18 |

The Juggernaut won 76.2% of these bot matches and led from every slot.
Across its 576 starts it earned 5,146 kills and died 1,980 times. The
Scout earned 2,183 kills and died 5,149 times. Human players may use
cover, smoke, mines and the ten-second opening after a heavy fires
differently. The next balance check should pair a new player and an
experienced player, trade tanks and sides, then compare their rematch
choices. All 2,304 bot entries made contact under the new rule. The
longest standoff with sight of a rival was 10.7 seconds.

We tried three alternative tactics in isolated simulation copies on
seeds 2 and 9, using both fields, both sides and all 12 rosters. In 96
games, leading moving targets with the Vanguard raised the Vanguards'
combined wins from nine to 17. Keeping lighter tanks farther from a
heavy's nose during reload raised draws from seven to 13. Also prioritizing
a visible heavy pointing its barrel at the bot produced 12 draws. Across
those alternatives, Scout wins stayed at three or four, time in contact
fell from 26.9% to 25.3–26.0% and the longest movement stall grew from
17 to 23–24 seconds. We left those tactics out of the release.

## Packet loss and steering

The [driver test](../../Tests/TankArenaActionDeliveryTests.swift) exercises
the serializer and host and client drivers with 0, 60 and 120 ms round trips
and 0%, 1% and 5% scheduled loss. Each combination repeats with the first
action and reply dropped, delayed duplicates and reordering. The simulation
resolves fire, ability and mine presses on both sides. A 3.2-second blackout
tests expiry and recovery. Each role received 54 distinct decisions. No stale
press triggered after recovery.

| Virtual clock | Reply p50 / p95 | Snapshot age p50 / p95 | Largest backward correction |
|---|---:|---:|---:|
| Host | 17 / 31 ms | 0.3 / 0.7 ms | 0.02° |
| Guest | 108 / 232 ms | 31.7 / 66.3 ms | 0.34° |

The correction test replays the delivered angles through Godot's 60 Hz
steering interpolation. Snapshot age is measured at delivery. These timings
exclude the physical keyboard, Game Center relay, GPU and display. The
[privacy tests](../../Tests/TankArenaCombatCueTests.swift) cover occlusion,
delayed terrain updates, peer-specific IDs, packet timing and multiple hits.

## Release measurements

The reference Mac has an 18-core M5 Max running macOS 27.3.1 on AC
power. Both apps were local arm64 Release packages with Godot 4.7.2
and the 24-tile camera. The [measurement procedure](../LongMatchMatrix.md#reproducing-the-build-8-comparison)
identifies the source revisions. The [run record](Build8.json) includes
executable hashes and both content fingerprints. These samples exercise
the packaged game locally. Signed Game Center play requires a separate check.

### Taps and steering

Each build ran three 60-second sequences after eight seconds of warmup.
Each sequence pressed and released a key within the same render update
148 times. A rejection during reload counts as a decision. Build 8 accepted
24 shots, six mines and 12 abilities. The remaining 402 presses returned
243 reloads, 84 blocked placements or actions and 75 cooldowns.

| 1080p, three sequences combined | Build 7 | Build 8 |
|---|---:|---:|
| Presses with both feedback and a reply | 439 / 444 | 444 / 444 |
| Extra replies / missed turns | 0 / 1 | 0 / 0 |
| Hull motion, median / p95 | 16.0 / 19.7 ms | 16.1 / 18.4 ms |
| Turret motion, median / p95 | 16.3 / 18.0 ms | 16.2 / 17.6 ms |
| Press to submitted feedback, median / p95 | 16.5 / 19.2 ms | 16.5 / 19.7 ms |
| Press to host reply, median / p95 | 33.5 / 50.9 ms | 33.3 / 50.9 ms |

These intervals begin when Godot handles the press or changes the turn
action. Including the synthetic keyboard queue, Build 8's three median
times to a submitted frame ranged from 32.9 to 33.0 ms. Submitting a frame
precedes presentation on the display.

The Mac was busy during all six samples. Median system-wide CPU use
ranged from 89% to 100% in one-second samples. Build 7 missed five replies
in its second run, which also had two 367 ms frame intervals. All Build 8
presses got a reply, but one ability key waited 259 ms for its cooldown
decision. Of that frame, 258 ms elapsed between game update and post-draw.
Four states then arrived together. Swift send intervals were 32–67 ms,
and the pipeline counters held steady. That narrows the delay to rendering
or scheduling. The data cannot establish a single cause or attribute a
reliability improvement to the new gameplay.

### Battles on Canyon Pass

Three pairs used the normal match with one scripted player, three bots
and an extra four sets of shot and explosion effects per second. Each
ran for 30 seconds of warmup and 600 seconds of sampling. The order was
7/8, 8/7, 7/8. Godot recorded every submitted frame. Instruments sampled
compositor delivery in a separate 20-second window per run.

| Run | Ticks | Local states | Submitted frame p99 | Longest frame | Frames over 100 ms | Median Godot footprint |
|---|---:|---:|---:|---:|---:|---:|
| 7, pair 1 | 17,998 | 8,998 | 17.4 ms | 161.3 ms | 4 | 1,183 MiB |
| 8, pair 1 | 18,000 | 9,000 | 22.1 ms | 115.5 ms | 2 | 1,097 MiB |
| 8, pair 2 | 18,000 | 9,000 | 19.9 ms | 68.7 ms | 0 | 1,098 MiB |
| 7, pair 2 | 18,000 | 9,000 | 23.3 ms | 82.7 ms | 0 | 1,175 MiB |
| 7, pair 3 | 18,000 | 9,000 | 23.6 ms | 99.7 ms | 0 | 1,163 MiB |
| 8, pair 3 | 18,000 | 9,000 | 19.1 ms | 42.0 ms | 0 | 1,059 MiB |

Build 8 maintained 30 simulation ticks and 15 fresh states per second
in each run. A Swift step cost 0.25–0.27 ms at p95, up from 0.18–0.20 ms.
The largest gap between decoded states fell from 217 to 153 ms. The more
active opponents changed what happened during each run. System-wide CPU
load also varied. The matched input script cannot isolate the cost of
individual features.

The earlier [176 ms pause](Build7.md) did not recur in minute ten.
Build 8's longest intervals in that minute were 75.9, 32.9 and 37.1 ms.
The first run had two earlier pauses of 104.7 and 115.5 ms, at scene
times 305.9 and 556.2 seconds. Between the previous draw and the start of
Godot's next update, 102.0 and 112.1 ms elapsed. Nearby Swift sends
were at most 67.6 ms apart. Decode took at most 0.15 ms and there were
no new pipelines. Neither pause fell inside the Display trace. Their
cause is unresolved. The 100 ms goal remains open.

The median of the three median Godot physical footprints fell from
1,175 to 1,097 MiB. For Build 8, first-minute medians were 1,066–1,089
MiB and last-minute medians were 1,094–1,100 MiB. Texture memory stayed
near 121 MiB, buffers peaked below 44 MiB and node counts ranged from
553 to 591. The Swift median was about 23 MiB on both builds. Using
resident memory instead gives 522 and 526 MiB for Godot and about 61 MiB
for Swift. The two accounting methods should be compared separately.

### What appeared on the display

| Capture start after warmup | Displayed frames/s, 7 / 8 | Display interval p99, 7 / 8 |
|---|---:|---:|
| 45 s | 59.1 / 59.8 | 16.7 / 16.7 ms |
| 285 s | 25.3 / 51.4 | 150.0 / 33.3 ms |
| 525 s | 37.9 / 47.9 | 66.7 / 100.0 ms |

These rates count distinct Godot frames attributed to the primary display
between the first and last observed swaps. On Build 7, pair 2, the
attributed span was only 15.8 seconds. The remaining windows covered
about 20 seconds apiece. The middle window on Build 8 had 1,196 submitted
frames and only 1,029 attributed frames. The trace's CPU-to-display latency
for observed surfaces had medians of 45.5–48.4 ms across runs. It uses a
different starting point from keyboard timing.

We added a foreground check after seeing the sparse attribution.
In the last Build 8 run the game remained visible to macOS but **inactive**
for all 600 one-second samples. For the first five runs the foreground
state is unknown. Occlusion, scheduling or composition may affect the
results. We cannot claim sustained 60 Hz display delivery from these
captures. Repeat with a confirmed foreground window and matched load.

### Changing fields

The local picker prepares bridge resources on opening and retains at most
two large static fields. A terrain key decides whether a saved field can be
reused. Ordinary scored matches skip the picker cache. The 40 deployments
comprised 10 trips to Canyon Pass and 10 to the small bridge, each followed
by a return to River Valley.

| 40 deployments | Build 7 | Build 8 |
|---|---:|---:|
| Request to first submitted draw, median / p95 | 56.8 / 118.6 ms | 33.5 / 34.1 ms |
| Longest request to draw | 123.2 ms | 51.1 ms |
| Render intervals over 50 ms, entire trial | 20 | 0 |
| Median Godot / Swift physical footprint | 1,393 / 24 MiB | 1,514 / 23 MiB |
| Godot median on first / last five river returns | 1,394 / 1,387 MiB | 1,522 / 1,514 MiB |
| Godot peak nodes | 884 | 1,178 |

The tradeoff was 121 MiB more median physical memory during switches
(8.7%). The first setup took 347 ms, including 78 ms loading the bridge
and 175 ms building geometry. Subsequent small-bridge visits spent a
median 0.29 ms instantiating the scene, 0.19 ms assigning materials and
10.66 ms from setup to draw. Nine of ten Canyon visits and all 20 returns
reused geometry. After 120 seconds the footprint dropped near 1,420 MiB.
Median resident memory was 529 MiB in both builds. The Godot texture
counter exceeded total video memory in three samples on both builds.
We excluded that counter from the switch comparison.

An earlier cache experiment held the executable fixed between two
40-switch runs. Retaining just the bridge used 1,416 MiB at a p95 of
99 ms. Reusing the two large fields as well used 1,512 MiB at 59 ms.
This informed the decision to limit reuse to the local picker. Another
development test found a new pipeline when an artillery countdown
first appeared. Moving its text from the 3D scene to the existing
sight HUD reduced the worst interval in scene second 53 from 654.1 to
17.8 ms. These development measurements use earlier packages.

The first Build 8 switch attempt lost one Swift timing sample during
a 184 ms frame between switches. Its diagnostics are in the excluded
trials. Only the complete repetition appears in the comparison.

### Acceptance still needed

The [formation regression](../../Tests/TankArenaBenchmarkWorkloadTests.swift)
confirmed that each of four protected tanks fired and traveled more than
two tiles in **every** measured minute. The [strategic match](../../Tests/TankArenaBattleLengthTests.swift)
ended at 54,000 ticks with kills of 4, 32, 19 and 18. The Scout in slot 2
won. The driver published one result and stayed finished on the next tick.
Both checks use a virtual clock.

Four attempts at the separate rendered formation workload changed
drawable size during the test and were rejected. The three rendered
formation pairs, foreground presentation, normal and reduced fullscreen,
a rendered strategic round, energy and another Mac still need measurement.
The [signed multiplayer checklist](../../Distribution/README.md#two-mac-acceptance-record)
and human playtest remain separate.
