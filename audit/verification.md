# Phase 4 — Current-project verification

Snapshot: 23 September 2026, HEAD `61c3c9afc8264d078868df9505bb0218300a6c87`. No fetching, generating, building, staging, committing, launching, publishing or sibling-repository access was performed. Checks below use the current files, not a prior session's claimed result.

## Checks executed

| Check | Result | Evidence |
|---|---|---|
| Distribution/content/version Python unit tests | 5 passed | `checks/python-distribution.log` |
| GPU aggregation Python unit tests | 3 passed | `checks/python-benchmarks.log` |
| Python AST syntax validation | 20 source/test scripts parse | `checks/static-verification.json` |
| Shell syntax | All 5 Scripts/*.sh pass `bash -n` | `checks/static-verification.json` |
| Whitespace errors | `git diff --check` exit 0 | `checks/static-verification.json` |
| Godot suite discovery and invocation inspection | 15 standalone suites exist; CI invokes 1; that suite invokes none of the other suites | `checks/static-verification.json`; `.github/workflows/ci.yml:36–40`; `GodotGame/tests/runtime_tests.gd:1–71` |
| CI Python invocation inspection | Neither Python discovery command is present | `.github/workflows/ci.yml:1–40` |
| Benchmark defaults parsed without executing runner | warmup 30 s, duration 600 s, normal workload, short battle, 1920×1080, span 36 | `checks/static-verification.json` |
| Historical/current benchmark source comparison | `6ee4a17` samples seconds 10–25, starts tracing after second 26; present script starts trace at warmup boundary and samples configured duration | `git show 6ee4a17:Benchmarks/scripts/run_playable.py`; current lines 4–9,47–55 |
| Agent-file duplication | All 19 physical AGENTS.md files are byte-identical | `checks/static-verification.json` |
| Wrong historical project example | `Incursion.xcodeproj` does not exist in this repository | `checks/static-verification.json` |
| Remote claim | Local origin is the separate Incursion2 repository | `git config --get remote.origin.url` (read-only; no network request) |

Python tests ran with `PYTHONDONTWRITEBYTECODE=1`, `python3 -B`, and `TMPDIR=$PWD/audit/checks/tmp`; their temporary fixture writes stayed under audit/. No linter is configured. Native tests and Godot scripts were not rerun: `xcodegen generate` can rewrite the project/plist, `Scripts/bundle-godot.sh:12` imports into `GodotGame/.godot`, and some Godot tests write OS cache/settings (`settings_save_tests.gd:9–31`, `control_preferences_tests.gd:7–30`). A dedicated DerivedData path alone does not satisfy this audit's write boundary. Running them safely would require a fully isolated copy and redirected application/cache writes; that was unnecessary to establish these documentation and workflow findings. No current native build, Godot runtime, graphical or signed multiplayer pass is claimed.

## Candidate dispositions

| Candidate | Current evidence | Disposition |
|---|---|---|
| P1: inherited guidance looks current | `project.yml:1–12` uses Incursion2/macOS 15/distinct identity; `TankArenaGameView.swift:9` launches Godot; `TankArenaMatchDriver.swift:140` sets 30 Hz and `:162–167,236–254` forwards client input/consumes snapshots without a predicted client simulation | Confirmed A1; preserve inherited pages as history |
| P2: stale overview/art/training/setup/remote claims | Authored model resources and armor/terrain assets exist; `GodotGame/README.md:140–169` already documents their pipeline; `hud.gd:295–305` has six core actions plus ability/cooldown (8 lessons for light/medium; 11 for heavy); `Scripts/package-release.py:28–36` creates a release-template/PCK package; installer pins/checks SHA-256; separate origin configured | Confirmed A2; no claim that subjective art or signed acceptance is complete |
| P3: plans obscure latest outcome | Second plan's first move conflicts with its shipped table/final outcome; `TankArenaMatchDriver.swift:172–189` has cadence-independent terminal delivery before teardown; existing terminal tests cover parity/ACK/deadline | Confirmed A3 as documentation navigation only; drop old terminal-delivery defect |
| P4: reproduction protocol drift | Current parser defaults/trace launch differ from published old recipe, and historical Git source confirms the old protocol | Confirmed A4; old published results are not invalidated |
| P5: full checks assembled manually | CI, runtime test and native integration entry points inspected; no dispatch to other Godot/Python suites. Existing eight Python fixtures pass | Confirmed A5; feature coverage can overlap, but the missing standalone executions are real |

## Historical issues dropped or already handled

| Historical issue | Present verification | Outcome |
|---|---|---|
| Incursion 1 protection repeatedly needed | `AGENTS.md:3–5,17`, distinct project identity and local origin | Already durable; keep requirement |
| Handling/camera/fog/frame-rate confusion | `Docs/ArtDirection.md:11–16,28–31`, `GodotGame/README.md:28–40`, `Benchmarks/LongMatchMatrix.md:5,24–30` | Already documented; no new behavioral rule |
| Mouse/artillery projection errors | Explicit plane handling in battlefield source; `GodotGame/tests/artillery_projection_tests.gd`; current authenticated bridge tests | Fix/tests present; no newly reproduced defect |
| Equal-width readiness bars and stale update | `GodotGame/README.md:61–67,86–91`; actual bridge integration checks in `Tests/GodotMatchTests.swift` and renderer validation | Fix/tests present; don't relist as broken |
| Shell ricochets, tank overlap, blind-fire/range | `TankArenaShellCoverTests.swift:19,41,84`, `TankArenaVehicleCollisionTests.swift:31–74`, `TankArenaBlindFireTests.swift:24–112`; current combat paths | Existing fixes/regressions; no runtime rerun or new failure |
| Missing import/UID fingerprint inputs | `Scripts/content_manifest.py:28–35` includes sidecars; content fixture passes | Resolved; drop defect |
| Missing portrait import fingerprint | `author_tank_previews.gd:29–31`; `TankArenaClassPortraitTests.swift:18–19`; current preview manifest includes input | Resolved; drop defect |
| Retry test's fixed 30 ms wait | `TankArenaMapAndDeliveryTests.swift:73–88` now waits for exhaustion expectation | Resolved specific historical race; no claim all timing-sensitive tests are proven robust |
| GPU auxiliary frames skewing median | Current summarizer distinguishes groups/unions; three focused tests pass | Resolved; suite execution gap remains A5 |
| Bot capture-hold departure failure | Current objective code has patrol-departure reconciliation; `TankArenaBotObjectiveTests.swift:20–36` preserves >1-tile assertion; latest integrated outcome records pass | Historical failure dropped; not re-executed here |
| Headless screenshots fail; previews stale after art work | Authoring script separates headless geometry and graphical Metal preview; exporter rejects headless; model/portrait hash tests exist | Existing workflow handles it; don't duplicate rules |
| Another engine migration or zoom as performance remedy | Engine decision and measurement protocol already prohibit unsupported performance conclusions | No current evidence warrants engine change |

## Outstanding acceptance, not newly diagnosed bugs

The latest committed acceptance record (`Distribution/LocalAcceptance-20260908.md:8,13`) still has no signed two-Mac match/rematch/disconnect or TestFlight acceptance, and leaves manual ability/Escape, subjective audio, mainstream hardware, energy and verified scanout incomplete. Earlier distribution instructions also retain sleep/second-display lifecycle checks. These are retained as pending evidence requirements, not converted to code defects. The user's September 8 device/account availability is historical; today's availability was not checked. A green local or CI run cannot certify these external gates.
