# Audit implementation changelog

Completed 23 September 2026 after the user approved all suggestions in `audit/REPORT.md`.
Baseline: `61c3c9afc8264d078868df9505bb0218300a6c87`. Implementation was completed and verified before publication.
The user subsequently requested staging, committing and pushing these changes to the existing project branch. No deployment was requested.
The report and Phase 1–5 evidence remain historical snapshots; this changelog records their implementation.

## Approved changes

| Item | Applied change | Validation | Exact change |
|---|---|---|---|
| A1 | Replaced the Docs landing page with current routing; added historical notices to 13 inherited pages without altering their bodies | Onboarding answers checked against current source/configuration; links and preserved historical bodies verified | [A1 patch](changes/A1.patch), [checks](checks/implementation/A1.md) |
| A2 | Refreshed delivered features, training counts, development/release distinction and pinned installer guidance; added dated engine/art outcomes | Feature/source and 8/8/11 lesson-count checks; setup/distribution walkthrough; links; original installer unchanged | [A2 patch](changes/A2.patch), [checks](checks/implementation/A2.md) |
| A3 | Added current outcome/acceptance index and plan-baseline notices; linked distribution evidence and AGENTS navigation | Sample next-task/REL-1 lookup, current terminal path, links/anchors and historical-record preservation | [A3 patch](changes/A3.patch), [checks](checks/implementation/A3.md) |
| A4 | Labeled historical benchmark commands, pinned the compatible protocol snapshot and routed new measurements to the long-match matrix | Historical source/metadata, four current parser-only command examples and links verified | [A4 patch](changes/A4.patch), [checks](checks/implementation/A4.md) |
| A5 | Added shared verification runner; routed CI and development/agent instructions through it; retained CI failure logs as artifacts | Fresh-copy native build, all 15 Godot suites, all 8 Python tests and 119 native tests passed; 7 disposable runner checks passed | [A5 patch](changes/A5.patch), [checks](checks/implementation/A5.md) |

Each item was completed, checked and its exact patch shown before proceeding to the next.
No approved item was skipped or reverted. Minor validation-script mistakes (newline comparison,
historical source-expression matching and Markdown line-reference parsing) were corrected in the
checks; they were not product failures. All final checks passed.

## Durable context and reusable workflow

`AGENTS.md` now points to `implementation-status.md` for current outcomes and remaining acceptance,
and to `Scripts/verify.sh` for routine validation. It keeps Incursion 1 isolation, unique app identity,
Godot presentation, authoritative Swift collision/visibility/Game Center ownership and the 30 Hz clock.
The full task/status ledger remains in the status index rather than being copied into agent guidance.

The shared script replaces recurring manual assembly of generate/build/import, all standalone Godot
suites, both Python collections and native tests. It discovers `*_tests.gd`, excludes capture tools,
uses separate processes, rejects Godot script/parse errors even with exit status zero, and retains
per-stage logs plus discovered/executed suite lists. CI keeps the existing setup/toolchain pin and
calls that same entry point. No separate global skill or memory was needed or changed.

The status index links this fresh automated pass while preserving the date and limits of earlier
product acceptance evidence. [Phase 7 status-link diff](changes/phase7.patch).

## Actual verification and scope

- Full sample task ran in `Benchmarks/.verification/audit-a5/source`, copied from 1,498 tracked files
  plus the new runner, without existing imported assets or build products. DerivedData is dedicated
  to `Benchmarks/.verification/audit-a5/derived`; the existing pinned Godot executable was reused.
- Local tools: Xcode 27.1 (27A9269), XcodeGen 2.46.0, Godot 4.7.2.stable.official.ed1daf0bf.
- [Executed-stage table](checks/implementation/A5-full/run.F8lAtD/results.tsv): all 20 stages passed.
  Discovered and executed Godot lists match exactly (15 suites). Python discovery ran five packaging
  and three GPU-analysis tests. Native testing ran 119 tests with zero failures, including the real
  authenticated native-to-Godot bridge test.
- [Runner failure fixtures](checks/implementation/A5-fixtures.log) verify missing/wrong runtime,
  nonzero Godot exit, zero-exit parse error, Python/native failures, and successful discovery/order
  and caller-relative paths containing spaces. All injected faults were confined to disposable
  fixtures and removed before the full run.
- Documentation links, historical preservation checks, shell syntax and whitespace checks passed.
  Hash comparison confirmed the isolated build did not modify the original checkout.
- Unsigned native tests emitted existing GameKit/system-service diagnostics but passed assertions;
  those logs are not evidence of signed or live Game Center acceptance.

## Not performed and why

Remote CI was not run during implementation; the subsequent authorized push will trigger it. Its existing Xcode 26.3 pin remains;
local Xcode 27.1 success is not presented as a remote run. Graphical capture/listening, manual
lifecycle/ability checks, signed two-Mac/TestFlight acceptance, notarization, new performance samples,
mainstream hardware, energy and verified scanout remain the separate acceptance gates already
recorded in the project. These approved changes affect documentation and verification workflow,
so there was no changed website/product UI behavior requiring a browser inspection.

The original artwork results record a dirty working tree. `6ee4a17` preserves the old measurement
protocol, not provably the exact measured build. Documentation now retains that limitation.
Historical benchmark results, art provenance, privacy assertions, test thresholds and all real
security/legal/business requirements were preserved. No game source, asset, package behavior,
Incursion 1 file, signing credential, global skill or memory file was changed.
