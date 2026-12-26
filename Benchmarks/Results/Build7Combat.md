# Build 7 combat and bot baseline

26 December 2026 UTC · Incursion 2 – The Crossing · 0.1.0 (7) · merge `66d30aa`

These measurements used the unmodified Swift simulation in an isolated local
test harness. They describe game rules and bot behavior. For actual rendering
and input measurements, see [Build 7 playability checks](Build7.md). For the
proposed changes, see [Builds 8–11](../../Docs/Builds-8-11.md).

## Direct hits

**The side of the tank facing the shooter already matters.** A close Vanguard
shot removed 24 HP through the front and 40 through the rear. Turning the
victim's turret 90° did not change the outcome.

| Firing class | 3 tiles | 8 tiles | 18 tiles |
|---|---:|---:|---:|
| Scout | 17 / 22 / 28 | 15 / 20 / 25 | 11 / 15 / 19 |
| Vanguard | 24 / 32 / 40 | 22 / 29 / 36 | 17 / 22 / 28 |
| Juggernaut | 41 / 55 / 69 | 38 / 50 / 63 | 29 / 38 / 48 |

Each entry gives HP lost through **front / side / rear**. Distances are
center to center. Both sides matched. These are individual hits without
power-ups or spawn protection.

The probe fired one real input per fresh simulation on a flat 64 × 64 field
using River Valley short rules. The shooter started at (32.5, 32.5), aimed
along each cardinal direction and fired at a stationary target. The target
faced the shooter, presented either side, or faced away. Three firing classes
× three target classes × three distances × four directions × four target
orientations × two target turret positions gave **864 shots**. All 864
produced the matching health loss and hit zone. A second run matched. At
18 tiles the participants could not see one another. On the hit tick the
victim received the damage event and the shooter received no damage event.

### How much is a flank worth?

In a separate test, a Vanguard held fire on a stationary 120 HP Vanguard
three tiles away. Hits were 225 ticks apart, which is the normal 7.5 s
reload. Each orientation started at full health. Both sides matched.

| Target presents | HP per hit | Hits to destroy | First hit to last |
|---|---:|---:|---:|
| Front | 24 | 5 | 30 s |
| Either side | 32 | 4 | 22.5 s |
| Rear | 40 | 3 | 15 s |

The rear approach saves two full reloads in this setup. Travel to the
flank, missed shots, cover and pickup bonuses will change real match times.

### What happens when the impact point moves?

Three extra close Vanguard shots traveled east into a north-facing Vanguard.
The shooter shifted along the target's length, keeping the horizontal
separation at three tiles and the barrel facing east.

| Strike along the hull | Offset from center | HP lost | Reported zone |
|---|---:|---:|---|
| Near the nose | +0.60 tile | 32 | Side |
| Center | 0 | 32 | Side |
| Near the rear | −0.60 tile | 32 | Side |

[Shell collision](../../Sources/Game/TankArenaSimulation.swift#L1196) finds
the first point on a tank's circular hit volume. The [armor calculation](../../Sources/Game/TankArenaCombat.swift#L22)
currently uses the incoming bearing against the hull at impact. Angles under
45° from the nose get 0.75×, angles above 135° get 1.25× and the rest get
1.00×. The [configured values](../../Sources/Game/TankArenaConfig.swift#L203)
apply after range falloff. The actual point along the hull is available for
the proposed Build 8 comparison. Mines, artillery and blast pickups follow
separate damage rules. Their legacy side label is unsuitable for an armor cue.

## Bot rounds

The [round data](Build7BotRounds.csv) cover River Valley and Canyon Pass, seeds
1–12, original and swapped approaches, and four turret settings. Each row
below represents 48 short rounds with a 10-kill or 12-minute limit. Slot 1
used the existing conversion to bot control. The four slots were Vanguard,
Juggernaut, Scout and Vanguard. No human players participated.

| Turret targeting | Time limits | Draws | Scoreless | Median top score | Neutral gun deaths / deaths | Captures | Defenses |
|---|---:|---:|---:|---:|---:|---:|---:|
| Build 7 · 10 tiles | 47 | 21 | 8 | 2 | 434 / 651 | 144 | 15 |
| 8 tiles | 48 | 14 | 9 | 2 | 424 / 632 | 127 | 13 |
| 6 tiles | 48 | 15 | 5 | 2 | 183 / 338 | 115 | 1 |
| No guns | 48 | 22 | 11 | 1 | 0 / 136 | 0 | 0 |

The alternate settings changed only the targeting range or omitted turret
spawns in the harness. Removing turrets also removes kills credited to their
owners. Shortening the range alone did not raise the median top score.
Across the baseline, only three matches recorded a contested defense. Bots
collected 542 supplies, placed zero mines and activated zero abilities.

### Quiet time

Start a candidate interval when a bot is alive, sees no rival tank, has no
health change, fires no shot and is neither holding nor contesting its own
defense timer. Break the interval when any condition changes or the tank
leaves a one-tile radius around its initial position. Count the entire
interval if it lasts at least 1,800 consecutive ticks, including a final
interval at match end. Divide summed qualifying ticks by four times elapsed
match ticks, including respawns.

- **2,274,910 / 4,121,836 bot ticks, or 55.2%**, qualified. There were
  227 intervals across 162 of 192 bot runs. Intentional waiting can qualify.
- At one sample per second during those intervals, 55,739 of 75,889 samples
  showed retreat. Only eight samples had a stored route. A missing route
  alone cannot establish a navigation failure.
- The clearest reproduction is River Valley, swapped approaches, seed 1,
  slot 3. At 15 HP the Scout reached the east edge. Its quiet interval ran
  from tick 792 through 21,600 while it continued requesting movement.
- Two repeat runs of each baseline matchup reproduced the scores, sampled
  paths and recorded events. One repeat collected the bot decisions.
  Repeats are excluded from the 192 comparison rows.

The CSV uses 30 ticks per second. `winner_slot` 0 means a draw. A defense
contest is counted per gun per tick. Quiet-time fields are blank where the
alternate setting was not instrumented. These runs exclude route skirmishes,
training and Free Drive. They do not predict how often people will rematch.
