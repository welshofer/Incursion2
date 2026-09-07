# Playable Godot match verification

The Release Swift application launched a real solo Godot match on the M5 Max.
These are practical spot checks with changing bot positions, visibility and
effects. They are not a repeat of the controlled 32-tank engine benchmark.
The profiled game code was commit `eb091f2`; the follow-up changes only correct
window restoration and mouse-coordinate handling.

| Window state | Physical viewport | Swift CPU | Godot CPU | GPU active ms/traced frame, median |
| --- | --- | ---: | ---: | ---: |
| Foreground | 2560 × 1600 | 3.6% | 21.4% | 3.40 |
| Foreground | 6016 × 3260 | 2.9% | 14.6% | 7.53 |
| Minimized | Previously 6016 × 3260 | 0.7% | 0.0% | No Godot GPU intervals recorded |

CPU is the median `ps` percentage of **one logical core**, not the whole machine.
The camera width remained 36 tiles at both foreground resolutions. No adaptive
resolution, object-count change or camera narrowing was used to lower load.
Visible objects and combat activity naturally differed as the match progressed;
the lower 6K CPU sample does not mean 6K is cheaper to render.

Foreground checks showed 60 rendering updates/s. The 2560 × 1600 presentation
trace had 185 valid callbacks over 3.22 seconds, with a median 16.66 ms interval
and 19.81 ms p95. The 6K trace had mixed presentation statuses and cannot establish
displayed FPS. Its median GPU active time was 7.53 ms and p95 was 11.76 ms.

The minimized capture contained 31,763 GPU intervals from other processes and
**zero attributed to Godot**, with no Godot presentation callbacks. The solo timer
remained paused. This verifies suspension in this session; fan speed and power
consumption were not measured. An online host uses a different clock policy and
still needs a real two-player session.

Sampling was 30 seconds at 2560 × 1600 and 40 seconds at 6K/minimized. The latter
two exclude the first 20 CPU samples, allowing profiling/startup activity to settle.
Instruments recordings lasted 10–15 seconds, including startup overhead. Actual
GPU trace spans and callback qualifications are in `PlayableValidation.json`.
Raw CSVs and Instruments traces remain locally under the ignored `Results/raw/`.
`scripts/sample_playable.py` samples an already-running match without operating
the UI; CUA establishes the foreground/minimized window state.

The live checks exposed two window bugs: cached mouse coordinates after a window
move/resize, and the native Return button failing to restore a minimized child.
Mouse coordinates now preserve the last event's screen position against the new
client origin. Return explicitly asks Godot to restore its previous window mode
and take focus. Existing simulation, collision and fog rules are unchanged.

The Godot runtime is still the official optimized editor binary running a game
project; an exported release template, distribution signing and live multiplayer
validation remain separate release work.

The final live resize check preserved mouse coordinates **1794,755** at 2560 ×
1600, remapped them to **3552,1553** at 6016 × 3260, then returned exactly to
**1794,755** after restoring the window. The barrel and target marker remained
consistent with the last mouse event. Minimize/Return also reopened the game and
resumed rendering. The final Release build and all three bridge integration tests
passed; the prior full suite passed 45 tests.


## 2026-09-07 art, combat feedback and audio pass

The full Debug suite passed 51 tests with zero failures, including actual bundled
Godot playback state, engine pitch rise/fall, listener placement, audio suspension,
reload-bar updates and hidden enemy audio contacts. A first audio test run exited
with code 0 before completion; the isolated rerun and full suite passed.

The final Release build passed, including a subsequent native-window lifetime
guard. Live deployment then kept the native process and battlefield alive while
the lobby was hidden. The single-window scene routes reopening to the match; the
app delegate prevents termination when the native window is hidden/closed.
The final leave/reopen round trip remains to be exercised: UI inspection stopped
when the user was actively interacting with the game.

The live 6016 x 3260 viewport showed 60 render updates/s at the unchanged horizontal
span of 36 tiles. This is an observed update counter, not a GPU/frame-time benchmark.
The new stonework, foliage, textured ground, flowing water, explosions and ready
bar were visible. This is the first material/model pass toward the splash art, not
finished production artwork. No zoom or resolution reduction was used for it.

Engine playback and attenuation are covered structurally; subjective audio mix
quality still needs listening in a live match. Nearby hidden enemies supply only
coarse eight-way sound bearings, intensity and engine load within 12 tiles. Their
models and exact state remain hidden. A live two-player Game Center check is still
pending. All 1,182 files in the preserved original project were compared against
the baseline and remained unchanged.
