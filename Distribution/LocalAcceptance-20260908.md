# Incursion 2 local acceptance — 2026-09-08

Release candidate: `burndown-20260908/Incursion2.app`, version 0.1.0 (1), local solo channel, Godot 4.7.2 release template. [Full burn-down record](../lift-up-plan-20260907-1.md#burn-down--20260907).

- Native combined tests: 119 passed. Godot: 15 suites passed. Distribution fixtures: five passed. Release build, content/version freshness and deep/strict signature verification passed.
- Actual native lobby: cached artwork remains correctly cropped after resizing and state changes; actual 3D class previews fit their cards. Local-build label and unavailable friends control are visible.
- Actual Metal training scene: visible gold firing lane follows projected east, compass matches the angled view, equal-width health/readiness bars draw, and artillery ground preview is centered at the pointer. Entering training hides the native window; closing the battlefield returns one lobby window.
- Ability lessons: automated real simulation tests cover owned smoke/radar/artillery effects, cooldown recovery, preview/cancel/confirmation, invalid actions and normal-match isolation. CUA keyboard injection was not reliable enough to certify a full manual lesson sequence; manual Escape and subjective audio acceptance remain unverified.
- Performance: all four ten-minute normal/effects samples passed at 1920 × 1080 and full-screen 6016 × 3384 with an unchanged 36-tile camera width. Median render intervals were 16.67–16.68 ms; whole-run p99 values were at most 20.13 ms. [Results and limits](../Benchmarks/Results/BurnDownLongMatch-20260908.md) distinguish render cadence, GPU work, sample coverage and unmeasured energy/presentation.

Content: `7a64e6b9f68ad8e59ec8755f4572c4357755bc1fd08f898c2a08baa349b055fd`. Rules: `42305621bab64c6102a3334926dcfb7c034be8cabc8980d46b82c697f85b8eb3`.

Pending external acceptance: the user confirmed that a second Mac/account is not ready. Signed Game Center match/rematch/disconnect and TestFlight processing/installation remain unverified. The local package disables Game Center. Mainstream-Mac, verified presentation/scanout and energy remain unmeasured; noninteractive power-tool access requires a password. No App Store upload, notarization or external deployment was performed.
