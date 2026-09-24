# Phase 2 — Prompt and instruction audit

Status: verified against the current project in Phase 4. A1–A5 map to the approval items in REPORT.md. All excerpts below are exact source text; source ranges retain their original line numbers.

## Review coverage

Reviewed all current first-party instruction/README/specification/status/plan and art-prompt files listed in inventory.md, including command examples and operational script entry points. Long plans were reviewed by their proposals, evidence and later outcome records; old code excerpts were not assumed to describe present code. All 19 physical AGENTS.md copies are byte-identical. Archived checkout and packaged documentation copies are historical/generated evidence, not separate active rules. Reviewed the additional local pr-body, armor-generation and long-match report notes. Third-party license notices are retained unchanged, not candidates for editorial simplification. No local CLAUDE/Cursor rules, conversational few-shot corpus or embedded application LLM system prompts were found. This is not a review of every globally installed agent skill.

## P1 / A1 — Route inherited documentation away from current instructions

### Exact evidence

`Docs/README.md:3–7`

````text
**A native macOS tank arena game built with SwiftUI, SpriteKit and GameKit.**

Incursion now opens into River Valley: a 64 × 64 battlefield with new miniature-style artwork, weighted tank movement, slow main-gun reloads, animated treads, destructible cover, concealment, and impassable rock and water. Fog of war hides unexplored ground and preserves dimmed, last-seen terrain. Four tanks compete for ten kills or the highest kill count after twelve minutes; empty slots are filled by bots.

See [Revival build notes](RevivalBuild.md) for the current tuning, controls, validation and online limitations. The older architecture documents describe the pre-revival prototype and are retained as historical references.
````

`Docs/README.md:13–19`

````text
| Platform | macOS 14.0+ |
| Language | Swift 6.0 (strict concurrency) |
| Rendering | SpriteKit |
| Networking | GameKit (Game Center) |
| Build System | XcodeGen (`project.yml`) |
| Bundle ID | `com.welshofer.incursion` |
| Version | 0.1.0 |
````

`Docs/README.md:96–105`

````text
open Incursion.xcodeproj

# Build and run (Debug)
# ⌘R in Xcode, or:
xcodebuild -scheme Incursion -configuration Debug build
```

## Game Controls

| Action | Input |
````

`Docs/ProjectStructure.md:134–142`

````text
```yaml
name: Incursion
settings:
  base:
    SWIFT_VERSION: 6.0
    MACOSX_DEPLOYMENT_TARGET: 14.0
    PRODUCT_BUNDLE_IDENTIFIER: com.welshofer.incursion
    MARKETING_VERSION: 0.1.0
```
````

`Docs/ProjectStructure.md:170`

````text
The project has **zero external dependencies**. All functionality is built using Apple frameworks:
````

`Docs/GameSimulation.md:27–32`

````text
| Simulation tick rate | 60 ticks/second |
| Fixed timestep | ~16.67ms per tick |
| Match time limit | 8 minutes (480 seconds) |
| Kill target | 15 kills |

The simulation uses a fixed timestep model. The renderer calls `advanceTick()` once per frame at 60 FPS. Each tick deterministically advances all game state by one step.
````

`Docs/Networking.md:3`

````text
Incursion uses GameKit (Game Center) for peer-to-peer multiplayer with a host-authoritative simulation model. The network layer handles lobby management, state synchronization, client-side prediction, and rollback.
````

`Docs/Rendering.md:3`

````text
The renderer layer uses SpriteKit to visualize game state. `TankArenaScene` is the primary scene, consuming `TankArenaSnapshot` objects produced by the simulation and rendering all visual elements.
````

`Docs/RevivalBuild.md:68–75`

````text
```sh
xcodegen generate
xcodebuild -project Incursion.xcodeproj -scheme Incursion -configuration Debug \
  -derivedDataPath /tmp/incursion-revival-derived -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO test
```

The local app is `/tmp/incursion-revival-derived/Build/Products/Debug/Incursion.app`.
````

`Docs/TankArenaV1Backlog.md:6–13`

````text
## Scope Lock (V1)
- Mode: Free-for-all deathmatch.
- Match end: first to 15 kills or 8:00 match timer.
- Slots: 4 total tanks in match.
- Bot fill: auto-fill open slots with AI.
- Maps: 2 arenas.
- Tank classes: Light, Medium, Heavy.
- Pickups: HP, Shield, Speed, Ammo, Attack Boost, Nuke.
````

**Why it hurts:** The documentation index calls old content current and offers commands for a project/scheme that does not exist here. Other direct-entry documents state the wrong renderer, clock ownership, rollback model, minimum OS and app identity. This conflicts with AGENTS.md:6–13 and project.yml:1–12. The root README historical caveat helps only when read first.

**Proposed rewrite/change:** Turn Docs/README.md into a current Incursion 2 index linking the root build guide, GodotGame/README.md, Distribution/README.md and the current acceptance ledger. Put inherited material under a Historical Incursion 1 heading. Add an opening notice to the inherited Architecture, GameSimulation, Networking, Rendering, Configuration, ProjectStructure, MapGeneration, BotAI, AssetPipeline, DataTypes, MapEditor, RevivalBuild and TankArenaV1Backlog pages: “Historical Incursion 1 reference. This is not the current Incursion 2 implementation or build guide. See ../README.md and ../GodotGame/README.md.” Retain the historical contents and original requirements; do not port their obsolete examples back into code.

**Verification:** Confirmed by current project identity, native Godot launch path, 30 Hz driver and client snapshot handling; see verification.md.

## P2 / A2 — Refresh current overview facts without claiming release acceptance

### Exact evidence

`README.md:23–26`

````text
The 3D models are original procedural prototype assets. Ground textures, splash
art, audio, and interface styling are inherited starting points. This is the first
playable rendering milestone; textured production models, terrain blending,
water animation, richer effects, and broader performance tuning remain ahead.
````

`README.md:36–37`

````text
remain reference implementations. The new playable path reuses prototype assets;
it does not yet match the splash art or replace them with production models.
````

`README.md:91–92`

````text
Historical Incursion 1 documents under `Docs` describe the inherited baseline;
this README describes the current Incursion 2 milestone. No remote is configured.
````

`GodotGame/README.md:9–12`

````text
Use the official Godot **4.7.2** macOS universal build. The existing local runtime
is `Benchmarks/.tools/Godot.app/Contents/MacOS/Godot` (ignored by Git). For a fresh
checkout, download the archive from the [official Godot download service](https://downloads.godotengine.org/?version=4.7.2&flavor=stable&slug=macos.universal.zip&platform=macos.universal),
extract it into `Benchmarks/.tools`, or set `GODOT_EXECUTABLE` to its executable.
````

`GodotGame/README.md:131–134`

````text
Choose River Valley or Canyon Pass in the lobby. Training Range has stationary,
non-firing targets and six lessons; restart it from the in-game menu. Each tank
class retains its own reload/traverse speed. Heavy artillery requires choosing and
confirming a ground point. The range/aim indicator explains why a shot is not ready.
````

`Docs/EngineDecision.md:46–56`

````text
## Remaining acceptance work

- Replace procedural prototype meshes with authored models, blended terrain,
  animated water and richer sound layers that match the splash artwork.
- Package an exported Godot release runtime/PCK and sign/notarize the complete app.
  This local playable build bundles the optimized official editor binary as a game
  runner, the same runtime family used for the engine comparison.
- Test Game Center with two independently signed Incursion 2 installations.
  Preserving protocol/code is not proof of a live multiplayer session.
- Repeat comparable measurements on the final asset set and a mainstream Apple
  Silicon Mac, including displayed-frame pacing and energy/fan behavior.
````

`Docs/ArtDirection.md:18–26`

````text
The next art milestone should replace the prototype surfaces and repeated forms:

1. Blend grass, mud, roads, and shoreline materials with irregular boundaries.
2. Replace rounded foliage and rocks with authored, textured models and varied
   silhouettes, while preserving readable collision and concealment footprints.
3. Add directional shadows, ground contact detail, animated water, tread marks,
   dust, smoke wisps, and muzzle smoke using a consistent lighting direction.
4. Add cliffs and gentle height variation as visual geometry first; any elevation
   that changes travel or line of sight needs explicit simulation rules and tests.
````

**Why it hurts:** The current overview still presents authored models, terrain/effects and packaging as future work; it also says no remote is configured. Training is described as six lessons although completion now includes class abilities. Runtime setup sends a fresh agent through manual downloading even though the repository has a checksum-pinned installer used by CI. Historical art aspirations should remain distinguishable from delivered capabilities and remaining visual work.

**Proposed rewrite/change:** Root overview: “The current battlefield uses authored class models, terrain materials, cliffs, cover, recoil and matching lobby portraits. River Valley and Canyon Pass support short or strategic rounds; training includes six core actions plus class-specific ability practice. Development uses the editor runtime; release packaging exports a release-template/PCK bundle. Signed two-Mac acceptance remains unverified in the repository.” Remove the no-remote statement; Git config is the source for the current origin. Runtime setup: “Run bash Scripts/install-godot.sh to install the pinned, checksum-verified local runtime, or set GODOT_EXECUTABLE to the matching executable.” Keep the official download reference as provenance. Add a dated outcome note to EngineDecision/ArtDirection linking the later acceptance record; preserve original goals and unresolved distribution/performance gates.

**Verification:** Confirmed against assets/models, cliff/cover/recoil implementations, portrait manifest, hud.gd:289–315, package-release.py, installer and local Git configuration. Historical subjective art quality is not regraded.

## P3 / A3 — Make latest outcomes discoverable before old action lists

### Exact evidence

`lift-up-plan-20260907.md:14–16`

````text
**Selected:** 34 items — Performance 5, Functionality 5, Stability 5, Reliability 5, Security 4, Usability 5, Attractiveness / Sexiness 5. Each section is ranked within its lens; ranking across lenses starts with the single First move at the end. Effort: S under a day, M roughly 1–5 days, L more than a week or coordination across machines/people. Impact: S local, M meaningful, L a substantial product or release improvement.

All verification commands below ran from this repository root. Their stdout is preserved verbatim; an empty result is marked explicitly. Evidence sections can be expanded without interrupting the action list. Performance savings are hypotheses unless a cited measurement says otherwise. Visual proposals are design judgments grounded in the current construction and your reference art. **This artifact is a plan; none of its findings were implemented during the audit.**
````

`lift-up-plan-20260907.md:1917–1919`

````text
## First move

**REL-1 — Make a fresh checkout build and test in CI.** Pin the supported Xcode/SDK, fix the recorded isolation failures and install the verified Godot runtime so this exact game builds and tests from a clean checkout. It is the smallest concrete release foundation that unblocks signed friend builds, two-Mac acceptance and reproducible art/performance comparisons. Completion means a green remote build with successful asset import and the existing test suite; authored tank models are the next major visual investment once this gate is dependable.
````

`lift-up-plan-20260907-1.md:12–16`

````text
**27 selected improvements:** Performance 4; Functionality 4; Stability 4; Reliability 5; Security 1; Usability 4; Attractiveness 5. Candidate sets contained 7–8 items per dimension; 24 were dropped and 2 deferred. Items are ranked within each lens; REL-1 is the overall First move.

**Effort:** S = under a day; M = roughly 1–5 engineering days; L = more than a week or external coordination. **Impact:** S = local improvement; M = noticeable product improvement; L = major capability or quality step. These are estimates, not delivery promises.

All verification commands below ran from `/Users/welshofer/Developer/Incursion2`. Outputs are verbatim, including empty matches explicitly marked. Source ranges were re-read and matched immediately before each item was appended to this report. Code findings establish the stated path or behavior; they do not claim a new runtime reproduction unless expressly stated.
````

`lift-up-plan-20260907-1.md:2504–2508`

````text
## First move

**REL-1 — Deliver the final match result reliably on every tick.**

The current driver can stop on an odd winning tick without broadcasting the result, and the usual even-tick path relies on an unreliable update. Fixing terminal delivery and its completion ordering gives both friends a dependable result/rematch transition and makes the signed two-Mac acceptance run meaningful. It is a bounded change with clear parity, loss and duplicate-delivery checks, and it protects the central promise of playing a complete match together.
````

`lift-up-plan-20260907-1.md:2550`

````text
| REL-1 | Deliver the final match result reliably on every tick | shipped; reviewed | 5c789fc; parity, delivery/ACK failure, duplicate and deadline coverage |
````

`implementation-status.md:1–3`

````text
# Lift-up implementation status — 7 September 2026

Working repository: Incursion 2 only. The original audit remains in `lift-up-plan-20260907.md`. Incursion 1 was not changed.
````

`Distribution/README.md:72`

````text
**Not yet certified:** TestFlight upload/processing, notarization, downloaded installation on another Mac, live head-to-head and sleep/two-display lifecycle. See `implementation-status.md` for local evidence.
````

**Why it hurts:** The two plans reuse item IDs for different tasks. The second plan still leads with REL-1 as the first move even though its terminal-delivery fix is marked shipped over 2,500 lines later. The 7 September status page and distribution guide route readers to the previous cycle. The 228,797 bytes of plans are valuable evidence; requiring a reader to reconcile their chronology before choosing work is unnecessary friction.

**Proposed rewrite/change:** Add a short opening notice to each plan: “Historical audit at the stated baseline. Implementation outcomes supersede these proposed actions; see [cycle-specific outcome] and [current status].” Make implementation-status.md a concise index to both dated cycles and the latest 8 September acceptance, retaining its old table in a labeled historical section or linked archive. Show delivered code separately from missing external acceptance; qualify IDs with cycle/filename. Add one AGENTS.md link to this index, without copying all statuses or adding execution rituals.

**Verification:** Confirmed: present driver sends terminal results before finishing on either tick parity; the old REL-1 defect is resolved. The finding is status navigation only.

## P4 / A4 — Qualify the historical benchmark reproduction recipe

### Exact evidence

`Benchmarks/Results/LiftUpComparison.md:24–28`

````text
- Real native 30 Hz simulation and authenticated bridge, real battlefield/HUD, Canyon Pass, four tanks, animated treads, ground marks and four shot/explosion pairs per second.
- Both art passes: **1920 × 1080 physical pixels, 36-tile horizontal camera span**, foreground, identical motion route, full terrain visibility for the benchmark only, full effects and HUD scale 1.0. Normal matches retain fog of war.
- Ten seconds of warmup, fifteen seconds of clean cadence/CPU samples. A separate ten-second Game Performance capture starts after the clean sample window, so Instruments attachment does not contaminate those frame percentiles.
- The baseline copies the same native app and current Godot project, then substitutes only the tank constructor and terrain shader from `4f204b061e7de61da12208e69a78538dc0756412`. Pillboxes, particles, terrain layout, effects rate and camera remain identical.
- The final packaged pass uses the release template and exported PCK. It includes the subsequent particle UV correction found during screenshot review; it is a package/visual smoke test, not another isolated art comparison.
````

`Benchmarks/Results/LiftUpComparison.md:40–47`

````text
```sh
python3 Benchmarks/scripts/run_playable.py baseline --app /absolute/path/Incursion2.app --baseline-art 4f204b061e7de61da12208e69a78538dc0756412 --trace
python3 Benchmarks/scripts/run_playable.py current --app /absolute/path/Incursion2.app --trace
python3 Benchmarks/scripts/summarize_metal.py Benchmarks/Results/raw/baseline
python3 Benchmarks/scripts/summarize_metal.py Benchmarks/Results/raw/current
```

The isolated art baseline needs a development bundle containing `GodotGame`; an exported PCK bundle can run the current/package workload. Each run name must be new. The foreground battlefield closes automatically after 40 seconds.
````

`Benchmarks/scripts/run_playable.py:4–9`

````text
p=argparse.ArgumentParser();p.add_argument('name');p.add_argument('--trace',action='store_true');p.add_argument('--app',type=Path);p.add_argument('--baseline-art');p.add_argument('--width',type=int,default=1920);p.add_argument('--height',type=int,default=1080)
p.add_argument('--fullscreen',action='store_true');p.add_argument('--span',type=float,default=36)
p.add_argument('--warmup',type=float,default=30);p.add_argument('--duration',type=float,default=600)
p.add_argument('--workload',choices=['normal','normal-effects','legacy-stress'],default='normal')
p.add_argument('--battle-length',choices=['short','strategic'],default='short')
p.add_argument('--effects-per-second',type=float,default=4)
````

`Benchmarks/scripts/run_playable.py:47–48`

````text
        if args.trace and child and scene_elapsed is not None and scene_elapsed>=args.warmup and trace is None:
            trace=subprocess.Popen(['xcrun','xctrace','record','--template','Game Performance','--attach',str(child),'--time-limit','10s','--output',str(out/'game.trace'),'--no-prompt'],stdout=(out/'trace.log').open('w'),stderr=subprocess.STDOUT)
````

**Why it hurts:** The historical report promises a 40-second route with ten-second warmup, fifteen clean sampled seconds, full visibility and tracing after sampling. Its unqualified commands now select 30+600 seconds, normal fog/AI and a trace starting at the sample boundary. Running them would not reproduce the published comparison, even if execution succeeds.

**Proposed rewrite/change:** Prepend the reproduction block: “These commands describe the 7 September harness and prepared development bundle; current run_playable.py defaults and tracing policy differ. Use the recorded historical harness/app revision for exact reproduction. For new long-match measurements use ../LongMatchMatrix.md, with explicit workload, warmup, duration, battle length, viewport, camera span and tracing policy. Do not compare the two protocols as equivalent.” Pin the historical harness to `6ee4a17` (verified with git show) and document its associated prepared development app/assets; keep published measurements and original commands as labeled historical evidence. Explicit duration flags alone cannot restore the old trace policy.

**Verification:** Confirmed by AST extraction of current CLI defaults and source inspection of trace launch condition; no application or benchmark was launched.

## P5 / A5 — Turn the full validation sequence into an executable shared entry point

### Exact evidence

`AGENTS.md:12–15`

````text

Generate with `xcodegen generate`. Build and test the `Incursion2` scheme in
`Incursion2.xcodeproj`, using a dedicated DerivedData directory. Minimum macOS is 15.

````

`.github/workflows/ci.yml:30–40`

````text
      - name: Generate Project
        run: xcodegen generate

      - name: Build
        run: xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug -sdk macosx -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build

      - name: Godot runtime regressions
        run: Benchmarks/.tools/Godot.app/Contents/MacOS/Godot --headless --path GodotGame --script tests/runtime_tests.gd

      - name: Test
        run: xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug -sdk macosx -derivedDataPath DerivedData -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO test
````

`GodotGame/README.md:78–91`

````text
## Verification

```sh
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 \
  -configuration Debug -derivedDataPath DerivedData \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

`GodotMatchTests` launches the bundled child with `--headless` and drives a real
match over the bridge: movement, hull turn, rendered turret direction, shots, mines,
fog, coordinate projection and focus pause/resume. It also checks the actual HUD
and floating reload-bar values through firing, partial reload and readiness again,
after Swift JSON serialization and Godot decoding. A separate deterministic clock
test compares 120 Hz and 10 Hz callers and checks pause without a catch-up jump.
````

`lift-up-plan-20260907-1.md:2515–2526`

````text
### Verification commands

Run from each assigned checkout, with its own `DerivedData`:

```sh
xcodegen generate
GODOT_EXECUTABLE=/Users/welshofer/Developer/Incursion2/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug -sdk macosx -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
GODOT_EXECUTABLE=/Users/welshofer/Developer/Incursion2/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug -sdk macosx -derivedDataPath DerivedData -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
/Users/welshofer/Developer/Incursion2/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot --headless --path GodotGame --script tests/runtime_tests.gd
```

Lint: N/A — no linter or lint target is configured in the project or CI. Build/compiler and Godot parse/runtime validation remain required. Additional targeted tests and packaging checks will be recorded with their actual results.
````

**Why it hurts:** Routine instructions and CI do not encode the full suite used at the last integration. CI executes runtime_tests.gd only; it does not invoke the other 14 standalone Godot suites or the eight Python tests. The runtime suite does not dispatch to them. Prior sessions repeatedly assembled extra commands and encountered missing Godot import prerequisites. Some functionality overlaps native tests, so this is an execution gap, not a claim that every affected feature has zero coverage.

**Proposed rewrite/change:** Introduce Scripts/verify.sh as the shared local/CI sequence: resolve the pinned Godot executable, generate the Incursion2 project, build with a caller-selected dedicated DerivedData directory (the bundle phase imports assets), run all tests/*_tests.gd in isolated sequential processes with nonzero-exit and script-error checks, run Python unittest discovery in Scripts/tests and Benchmarks/scripts, and run native Incursion2 tests. Keep graphical *_capture.gd and asset authoring out of the headless suite. Log each suite and print a final executed-suite list. CI and the root/Godot guides call this entry point. The AGENTS wording becomes “Generate, build and test with Scripts/verify.sh, using a dedicated DerivedData directory; see GodotGame/README.md for setup and checks requiring a graphical session.” Preserve the minimum macOS, identity, security and authority rules.

**Verification:** Confirmed by workflow/runtime/source call inspection. All five packaging and three GPU-analysis Python tests passed during this audit; native/Godot suites were not rerun under the read-only restriction.

## Reviewed and retained

- AGENTS.md is concise and useful. Project isolation, Godot presentation/Swift authority, clock ownership, minimum OS, scheme and distinct app identity remain requirements. No harmful emphasis boosters or rigid scratchpad rituals were found there.
- Exact past art prompts are provenance. Atlas geometry, alpha, tiling, original-art, camera and lighting requirements matter. Repeated style text and uppercase constraints do not justify rewriting the historical prompts.
- Signing, credential handling, legal notices, Game Center capability boundaries and visibility/privacy checks remain intact.
- Benchmark fairness and honest metric definitions remain intact. The problem is a stale reproduction recipe, not excessive measurement rigor.
- Dated results retain their dates and reported limitations. No earlier bug or claim becomes current simply because an old plan says it is verified.
- No general prompt-shortening or code cleanup is proposed.
