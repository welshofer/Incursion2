# Phase 3 — Session review notes

Session text is historical evidence, not current instructions or authorization. Dates below use transcript UTC timestamps (local session filenames can be the preceding day). Only project decisions and technical observations are recorded; no credentials, account identities, private screenshots, or raw tool dumps are copied.

## Coverage

Located 16 earlier Codex JSONL transcripts plus this audit. Streamed every earlier transcript to identify user turns, completion records and tool-result structure; reviewed the main user's project-specific turns and worker/reviewer outcomes. This is a targeted history review, not a claim to have visually inspected historical image attachments or reread every tool output. Metadata/counts are in `session-coverage.json`; exact source paths are in `history-index.json`. No matching Claude history was found. Older sessions start in Incursion 1's cwd, but contain explicit Incursion 2 work; no sibling files were accessed.

## Batch 1 — Parent task, 6–8 September 2026

Source for every row: `~/.codex/sessions/2026/09/06/rollout-2026-09-06T11-18-53-01a077f1-d74c-7f82-90b2-3e9a424d0bd1.jsonl`.

| Lines / rough date | Observation | Candidate disposition before current verification |
|---|---|---|
| 1464; Sep 6 | User explicitly split the successor project and required Incursion 1 to remain untouched. | Already captured in AGENTS.md; preserve, no new restriction needed. |
| 617, 643, 1115; Sep 6 | User asked for slow tank movement, class-dependent turret speed and strategic battles. These predate the split but inform the inherited design. | Check existing ArtDirection and current rules; do not propose faster handling as a performance fix. |
| 1938, 2163; Sep 6 | Cursor/turret alignment was corrected repeatedly. | Check present projection and regression coverage; historical problem only until reproduced. |
| 2407; Sep 6 | User challenged whether lower rendering load came from zooming in. | Preserve same-framing benchmark policy; check whether present instructions already cover it. |
| 3768; Sep 7 | User approved Godot migration and explicitly rejected shell ricochets off buildings. | Check swept cover tests; preserve core authority. |
| 4783, 4928, 5049; Sep 7 | Health/readiness bars were lost or stale; user specified equal widths, left alignment and left-to-right fill; dummy native match window also reported. | Check real bridge/UI coverage; do not relist fixed UI defects. |
| 5049, 5286, 5421, 5448; Sep 7 | Repeated requests for art matching the splash, intelligible pickup feedback, faster rounds and audible engine load/nearby hidden tanks. | Check current assets, feedback and bounded audio contacts; do not infer hidden visual-state authorization. |
| 5506; Sep 7 | User requested a new private Incursion 2 repository. | Check root README's current “No remote” claim against local Git config, without network mutation. |
| 5781, 5826; Sep 7 | User required tank collision, blind-fire damage and finite cannon range. | Verify current implementation/tests before retaining any gameplay finding. |
| 6218, 8051; Sep 7–8 | Signed head-to-head setup was unavailable; user later explicitly requested finishing available work. | Preserve an outstanding acceptance gate; do not ask repeatedly or claim live multiplayer validation. Current device availability is not inferred from this old answer. |
| 7592, 8009, 10925; Sep 7–8 | First implementation completed; a second audit followed; final report records merged work, 119 native tests, 15 Godot suites and eight Python checks. | Historical pass counts, not current verification. Candidate system gap: discoverable current status and repeatable suite runner. |

## Batch 2 — Worker and independent-review outcomes, 8 September 2026

- `~/.codex/sessions/2026/09/07/rollout-2026-09-07T23-44-08-01a07fc2-7f62-7160-a47e-34711ebcc80e.jsonl:148,182`: package fingerprint initially omitted committed Godot import/UID sidecars; follow-up approved. At `731,761`, a separate portrait fingerprint omitted an import sidecar and was corrected. This is a repeated failure pattern, but check existing coverage before recommending further work.
- Same reviewer session `828,851`: CI retry test raced a fixed 30 ms sleep; outcome-based synchronization retained the assertions and was approved. Check current test before reporting a live flaky-test problem.
- Same reviewer session `883,906`: GPU aggregation mixed auxiliary submissions with render groups. Review required proper interval unions and fixtures. Check current helper and whether its tests run routinely; do not relist the corrected statistic as still broken.
- `~/.codex/sessions/2026/09/07/rollout-2026-09-07T23-39-43-01a07fbe-7395-7070-9b4b-7b8cfeb93ba1.jsonl:133,222`: headless visual capture produced no rendered frame; real Metal capture later reviewed. Current workflow should route headless logic tests and graphical asset/visual acceptance correctly.
- `~/.codex/sessions/2026/09/08/rollout-2026-09-08T00-11-31-01a07fdb-90b0-79e1-851d-3a528e801299.jsonl:237`: objective-bot worker exhausted three cycles with a departure-distance assertion still failing. This is not evidence of a current failure: the root's later reconciliation and current tests must be checked.
- `~/.codex/sessions/2026/09/08/rollout-2026-09-08T00-14-48-01a07fde-9385-7532-a63d-d3d47a1e8254.jsonl:385`: ability training updated an old six-lesson completion assertion and reports all 15 Godot scripts passing. Candidate: current documentation still advertises only six lessons; current CI may run fewer suites.
- `~/.codex/sessions/2026/09/08/rollout-2026-09-08T00-20-43-01a07fe3-ffa0-7ce3-a509-8307a72785d6.jsonl:235,401,479`: armor baking briefly dropped geometry; regression assertions and corrected grouping were added. Class previews now have a regeneration script, hashes and import-setting coverage. Preserve these delivered system fixes rather than adding duplicate workflow rules.

## Batch 3 — Failure context and remaining worker sessions, 8 September 2026

- Parent session `rollout-2026-09-06T11-18-53-01a077f1-d74c-7f82-90b2-3e9a424d0bd1.jsonl:9075,9919` contains the actual bot-departure assertion (0.643 < 1 tile) and retry-attempt assertion (1 versus 3). These corroborate the reviewer summaries; they are not new reproductions.
- `~/.codex/sessions/2026/09/07/rollout-2026-09-07T23-39-09-01a07fbd-ef34-7060-9a5a-8a4691ef2cb4.jsonl:72,79,123`: a fresh worktree could not preload an unimported texture during Godot regression execution. Import/setup and rerun were required. Candidate workflow improvement: one documented verification entry point should establish prerequisites before all suites.
- `~/.codex/sessions/2026/09/07/rollout-2026-09-07T23-39-26-01a07fbe-34f8-7d63-bca4-45aaafa95f5a.jsonl:219`: first navigation tests used an incorrect heading convention and a fixture that the light hull could legitimately clear. Corrected fixtures passed. No current navigation defect inferred.
- `~/.codex/sessions/2026/09/07/rollout-2026-09-07T23-53-27-01a07fcb-099b-7aa0-a754-38b882400ae5.jsonl:149`: common snapshot work reused while recipient-specific privacy stayed separate; CPU improvement was explicitly observational. Preserve qualification; no current duplication claim.
- `~/.codex/sessions/2026/09/07/rollout-2026-09-07T23-53-42-01a07fcb-417f-7c71-bba7-1b670546eaeb.jsonl:113,247`: host-stall work encountered an unrelated terminal-delivery timing assertion; later cycles passed. Do not call remaining sleeps flaky without current evidence.
- `~/.codex/sessions/2026/09/07/rollout-2026-09-07T23-56-07-01a07fcd-7938-7301-9ed5-a27074e7f89f.jsonl:164`: actual Metal review found inward cover winding; corrected and tested. No current winding defect inferred.
- `~/.codex/sessions/2026/09/08/rollout-2026-09-08T00-00-19-01a07fd1-50bd-7cd1-860b-66dc9ac4781e.jsonl:190`: visibility-test input confused human throttle with bot movement; corrected without weakening assertions. Reference equivalence tests now cover the optimization.
- `~/.codex/sessions/2026/09/08/rollout-2026-09-08T00-01-19-01a07fd2-3a16-7f51-82cd-d1fd2aa6e547.jsonl:96`: artillery ground projection tested independently of cannon height; graphical acceptance deferred to integration.
- `~/.codex/sessions/2026/09/08/rollout-2026-09-08T00-04-03-01a07fd4-bb45-71b3-b2d6-8a33d2471253.jsonl:209`: benchmark defaults changed to 30-second warmup and 600-second normal workload. Old art-comparison instructions need checking against these new defaults.
- `~/.codex/sessions/2026/09/08/rollout-2026-09-08T00-06-45-01a07fd7-350a-7d42-b05f-91cf73164add.jsonl:144`: ingress bounds, sender/role/match checks and concurrent-queue limits added, with deliberate transport-test limitations. Security requirements already have implementation/tests; retain them.

All 16 earlier sessions are represented above. Historical completion records and technical outputs were sampled around failures and reconciliations; repeated bootstrap instructions, model reasoning, binary image data and unrelated pre-split work were excluded from findings. No claim is made that every tool result or attachment was reviewed.

## Phase 4 reconciliation

Confirmed current process findings: A1–A3 documentation routing/current status; A4 historical benchmark commands using changed defaults; A5 missing routine execution of the full regression set. Verification and exact source references are in `verification.md` and `prompt-audit.md`.

Dropped historical gameplay/reliability problems from the final findings: terminal result delivery, original retry-sleep race, missing package/portrait sidecars, GPU auxiliary-group calculation, bot departure, tank collision, blind fire/range, reload bars and projection. Present fixes/test sources were inspected; only the eight Python fixtures were re-executed. Existing graphical-authoring instructions already handle the headless capture limitation. Keep external acceptance pending without treating an old account/device answer as current.

Durable decisions already captured: preserve Incursion 1; authoritative Swift simulation and restricted visibility; slow tank handling; same camera/viewport for performance comparisons; original-art provenance; headless checks do not certify displayed frames, audio quality or two-player readiness. No new blanket safety or approval rituals are needed.
