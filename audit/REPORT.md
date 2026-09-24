Five confirmed sources of friction remain: misleading documentation, hidden completion status, benchmark recipe drift, and incomplete routine validation.
The quickest improvements are documentation changes that preserve historical evidence and all project requirements.
CI invokes 1 of 15 standalone Godot suites and none of the 8 Python regression tests; a shared verification command would close that gap.
All 8 Python tests and source syntax checks passed; native/Godot runtime, graphical and multiplayer checks were not rerun.
Only audit/ was written; all 1,498 tracked files are unchanged, and implementation stops here pending approval.

# Incursion 2 project audit

Snapshot: **23 September 2026**, local HEAD `61c3c9afc8264d078868df9505bb0218300a6c87`.

## Ranked approval items

Rank reflects expected benefit relative to implementation effort, with documentation quick wins before workflow implementation. Effort estimates include review and the stated checks, not external acceptance. IDs are independent approval units.

| Rank / ID | Proposed change | Expected impact | Effort |
|---|---|---|---|
| 1 / **A1** | Make the documentation index distinguish current Incursion 2 guidance from inherited references | High: prevents wrong build, renderer and authority assumptions | 1–2 hours |
| 2 / **A2** | Refresh the current overview, setup and training facts | Medium: prevents rediscovery and repeat work | Under 1 hour |
| 3 / **A3** | Put current completion and acceptance status ahead of historical action lists | Medium–high: makes the next task clear | 1–2 hours |
| 4 / **A4** | Label and pin the historical benchmark reproduction protocol | Medium: avoids long, incomparable measurements | About 1 hour |
| 5 / **A5** | Run the complete regression set through one local/CI entry point | High: protects fixes already paid for and removes manual command assembly | Half to one day |

Exact source excerpts, line numbers, explanations and proposed wording for every instruction finding are in **`audit/prompt-audit.md`**. No shortening of security, legal, privacy, gameplay authority or project-isolation requirements is proposed.

## A1 — Give inherited documentation an explicit historical boundary

**Problem and evidence.** `Docs/README.md:7` directs readers to RevivalBuild for “current tuning, controls, validation and online limitations.” Its quick facts still specify macOS 14, SpriteKit and `com.welshofer.incursion` (`:13–19`); its build example opens `Incursion.xcodeproj` and builds scheme `Incursion` (`:100–104`). That project does not exist here. `Docs/ProjectStructure.md:134–142` repeats the old configuration.

The architectural conflict is substantive: `Docs/GameSimulation.md:32` says the renderer advances simulation once per frame at 60 FPS, while current `Sources/Godot/TankArenaMatchDriver.swift:140` uses an independent 30 Hz clock. `Docs/Networking.md:3` describes client prediction/rollback, while the active client forwards input and consumes host snapshots. `Sources/App/TankArenaGameView.swift:9` launches Godot. The root README's historical caveat is insufficient for someone entering through the Docs index or an individual page.

**Proposed change.** Replace the Docs landing page with a short routing index for current build/runtime, distribution and acceptance documentation. Give inherited pages an opening notice:

> Historical Incursion 1 reference. This is not the current Incursion 2 implementation or build guide. See ../README.md and ../GodotGame/README.md.

Retain old technical content and examples as historical material. Do not “fix” the current code to match them.

**Affected files.** `Docs/README.md` and historical notices on Architecture, GameSimulation, Networking, Rendering, Configuration, ProjectStructure, MapGeneration, BotAI, AssetPipeline, DataTypes, MapEditor, RevivalBuild and TankArenaV1Backlog. No game behavior, old app identity or sibling files change.

**Test plan.** Check all index links and relative notice links. Perform a sample onboarding task starting only at `Docs/README.md`: identify the active renderer, simulation owner/rate, supported OS, project/scheme, bundle identity and build instructions. Compare the answers with AGENTS.md, project.yml and the current launch path. Verify old project commands occur only in clearly labeled historical sections. No native rebuild is needed for these labels.

## A2 — Update current entry points to describe delivered capabilities

**Problem and evidence.** `README.md:23–26,36–37` still frames textured models and terrain work as future work. `README.md:92` says “No remote is configured,” but local Git configuration points to the separate Incursion2 repository. The user requested that repository in the parent session on September 7 (`…01a077f1…jsonl:5506`).

Current authored models/materials, cliff/cover/recoil code and lobby portraits exist. `Scripts/package-release.py:28–36` exports a PCK and stages the release template. `GodotGame/hud.gd:295–305` defines six core lessons plus class-specific ability/cooldown lessons: eight for light/medium, eleven for heavy; `GodotGame/README.md:131–133` still says six lessons. `Docs/EngineDecision.md:46–56` combines already-delivered local packaging/art work with genuinely outstanding acceptance. Runtime setup still describes manual download/extraction, although `Scripts/install-godot.sh:6–16` pins and verifies the archive and is already used by CI.

**Proposed change.** Refresh the root overview and training description. State development editor-runtime versus release-template/PCK packaging separately. Remove the no-remote claim rather than maintaining a duplicate of Git configuration. Prefer the existing pinned installer in runtime setup. Add a dated outcome note to EngineDecision/ArtDirection that links later delivery evidence while retaining original visual goals.

Suggested overview:

> The current battlefield uses authored class models, terrain materials, cliffs, cover, recoil and matching lobby portraits. River Valley and Canyon Pass support short or strategic rounds. Training includes six core actions plus class-specific ability practice. Development uses the editor runtime; release packaging exports a release-template/PCK bundle. Signed two-Mac acceptance remains unverified in the repository.

**Affected files.** Root README, GodotGame README and dated update notes in Docs/EngineDecision.md and Docs/ArtDirection.md. No assets, gameplay tuning or distribution behavior changes.

**Test plan.** Recheck each stated feature and lesson count against source. Confirm setup points to the existing installer and preserves its version/checksum behavior and executable override. Run a sample “prepare development versus friends testing” walkthrough from the revised docs: it must lead to the correct existing commands and retain signed-device acceptance gates. Check all links. Do not claim subjective art completion, signed multiplayer or notarization from these edits.

## A3 — Make outcomes easier to find than superseded proposals

**Problem and evidence.** The root plans total **228,797 bytes** and reuse IDs for different audit cycles. The second plan recommends terminal delivery as its “First move” (`lift-up-plan-20260907-1.md:2504–2508`) immediately before the later burn-down record; its table marks REL-1 shipped (`:2550`) and its final outcome records publication (`:2658–2662`). The current driver indeed sends terminal results before teardown, independent of tick parity (`TankArenaMatchDriver.swift:172–189`). That gameplay defect is resolved and is not a finding here.

`implementation-status.md:1–3` still introduces the first cycle, and `Distribution/README.md:72` directs readers there for local evidence. Important later outcomes require finding the bottom of the newer plan. The parent session contains both cycles and the final merged outcome; repeating their old action lists would redo completed work.

**Proposed change.** Add an opening historical-baseline/outcome notice to each plan. Make `implementation-status.md` a concise current index linking both cycles, the September 8 local acceptance and the remaining external checks. Retain its earlier table in a labeled historical section or linked archive. Qualify item references by cycle/filename. Add only a short status-index pointer to AGENTS.md; do not copy the whole ledger into agent instructions.

**Affected files.** The two root plans, implementation-status.md, the distribution evidence pointer and one AGENTS.md navigation line. Historical evidence, original decisions and all existing boundaries remain intact.

**Test plan.** Sample task: “What is the next unfinished acceptance work, and is second-cycle REL-1 still open?” Answer using the index without reading the complete plans, then cross-check the linked outcomes and current terminal path. Check every link and distinguish delivered implementation, historical validation, pending manual checks and externally dependent acceptance. Do not mark the old device/account situation as verified current availability.

## A4 — Prevent the old benchmark recipe from silently selecting a new experiment

**Problem and evidence.** `Benchmarks/Results/LiftUpComparison.md:24–28,40–47` describes full visibility, a ten-second warmup, fifteen clean sampled seconds, a later trace and a 40-second route. Its commands omit workload/timing options.

The current `Benchmarks/scripts/run_playable.py:4–9` defaults to normal fog/AI, 30 seconds warmup and 600 seconds sampling. At `:47–48`, tracing starts at the sample boundary and overlaps the sample. This changes both the workload and measurement interpretation. AST inspection confirmed the defaults without launching the app. `git show 6ee4a17:Benchmarks/scripts/run_playable.py` confirms the older 10–25-second sampling window and trace after second 26. The session introducing the longer defaults is `…01a07fd4…jsonl:209`, September 8.

**Proposed change.** Label the old commands as a historical recipe and pin the harness to `6ee4a17` with its associated prepared development bundle/art substitution. Route new long-match measurements to `Benchmarks/LongMatchMatrix.md`, which already specifies workload, physical resolution, camera, timing, strategic rules and trace policy. Explicit duration flags alone do not restore the old tracing behavior. Preserve old published results and their limits.

**Affected files.** The reproduction section of LiftUpComparison.md and a link from the benchmark entry guide. No harness behavior or measurements change.

**Test plan.** Compare the documented historical protocol with the pinned Git source and recorded comparison metadata. Parse a current example's arguments without launching it and check all experiment-defining values against LongMatchMatrix. Sample task: choose historical reproduction versus a new long-match test; the instructions must clearly identify which app/harness and trace policy apply. No new ten-minute run is needed to validate this documentation correction.

## A5 — Preserve the full regression set in the routine verification path

**Problem and evidence.** `.github/workflows/ci.yml:36–40` runs `tests/runtime_tests.gd` and native tests. There are **15** `GodotGame/tests/*_tests.gd` scripts; runtime_tests.gd does not dispatch to the other 14. CI also contains no Python test invocation. Native bridge tests exercise real gameplay but do not invoke these standalone suites. This is a verified invocation gap, not a claim that all their features have no other coverage.

The September 8 integrated record reports 15 Godot suites, five package fixtures and three GPU-analysis fixtures (`lift-up-plan-20260907-1.md:2654`). The history shows why these matter: package and portrait import fingerprints needed separate review fixes, GPU aggregation required correction, and a fresh worker initially failed to preload an unimported texture (`…01a07fbd…jsonl:72,79`). Current Python tests cover those package/measurement boundaries and all **eight pass now**.

**Proposed change.** Add `Scripts/verify.sh` and use it from CI and the development docs. It should:

1. Resolve the pinned Godot runtime, generate Incursion2 and build with a caller-selected dedicated DerivedData directory; the bundle step imports the assets.
2. Execute all `tests/*_tests.gd` sequentially in separate processes, record each result and reject nonzero exits or script/parse errors. Keep graphical `*_capture.gd` and asset authoring separate.
3. Run unittest discovery in Scripts/tests and Benchmarks/scripts, then native Incursion2 tests.
4. Produce a complete executed-suite list and clear failure output. Keep machine/account-dependent graphical, distribution and multiplayer acceptance explicit.

This encodes the existing complete validation practice instead of inventing a larger test program. Do not remove the native integration tests, privacy assertions or failure thresholds.

**Affected files.** New Scripts/verify.sh; .github/workflows/ci.yml; concise command pointers in AGENTS.md, root README and GodotGame README. It overlaps documentation files from A2/A3 but is separately approvable.

**Test plan.** Run a sample verification task from an isolated clean copy/worktree inside this repository, with a dedicated DerivedData and the pinned runtime. Inspect logs proving all 15 Godot suites, eight Python fixtures and native suite actually executed; compare discovered versus executed sets. In disposable fixtures, inject a failing suite, a missing runtime and a script/parse error to verify nonzero failure and useful diagnostics. Revert the injected faults and rerun. Exercise the same entry point used by CI locally; remote CI is checked on the next authorized push, not represented as already run.

## Evidence and limits

Supporting artifacts:

- `audit/inventory.md`: 46 tracked text/config documents, all physical instruction/archive/generated copies, and session locations.
- `audit/prompt-audit.md`: exact source quotations and rewrites for A1–A5.
- `audit/session-notes.md`: incremental notes for all 16 earlier matching Codex sessions, with dates and references.
- `audit/verification.md`: current checks, candidate dispositions and resolved historical issues.
- `audit/checks/`: current test logs, static results and write-boundary comparison.

**Executed now:** five distribution/content/version tests, three GPU-analysis tests, Python parsing for 20 scripts, shell syntax for five scripts, source/configuration checks and `git diff --check`. All passed. Tracked-content hashes confirm no changes to 1,498 files; no nonignored untracked paths were created outside audit/. Ignored caches were not exhaustively rehashed.

**Not executed now:** native build/tests, Godot runtime suites, graphical checks, benchmarks, signing, uploads or live Game Center. Ordinary Xcode generation/build writes project/import state outside audit/, and Godot tests can write OS cache/settings. These executions were unnecessary to establish the five findings. Historical green CI/test counts remain dated evidence, not a new pass claim.

History review covered user decisions, worker/reviewer completion records and targeted failure/reconciliation outputs. It did not visually inspect historical attachments or reread every tool result. No matching Claude project history was found. No sibling Incursion 1 files were opened or modified.

## Requirements and resolved work retained

Keep AGENTS.md's Incursion 1 isolation, correct app identity, active renderer and authoritative Swift ownership. Keep credential/signing restrictions, engine legal notices, exact art provenance, restricted player visibility and benchmark fairness controls. No harmful scratchpad ritual or general emphasis-driven agent policy was found that warrants removal.

Historical bugs in shell collision/blind fire, readiness bars, projection, terminal delivery, package/portrait fingerprints, retry synchronization and GPU aggregation have fixes or regression coverage in the present project. They are excluded from the ranked findings. The existing model/portrait regeneration pipeline already addresses the repeated asset task; another overlapping script is unnecessary.

The latest committed evidence still leaves signed two-Mac/TestFlight acceptance, some manual lifecycle/ability/audio checks, mainstream hardware, energy and verified scanout outstanding. These remain acceptance requirements rather than newly diagnosed code defects. No additional engine migration or gameplay redesign is proposed.

## Approval boundary

**Phases 1–5 are complete. No implementation items are applied.** Approve specific IDs A1–A5 to proceed. Each approved item will be changed and checked separately, with its exact diff shown before the next item. If a required check cannot be made to pass, that item's changes will be reverted and the failure reported.

After approved work, Phase 7 will add only the relevant durable context to the project's existing AGENTS.md and record changes, tests, skips and reasons in audit/CHANGELOG.md. No global skills or memory files will be changed without separate authorization.
