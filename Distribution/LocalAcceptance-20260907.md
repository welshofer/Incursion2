# Local packaged-app acceptance — 7 September 2026

Build: `49f93a4` implementation, `Distribution/builds/local-003/Incursion2.app`, ad-hoc internal package. Apple M5 Max, macOS 26.6.2. This is not a TestFlight or distribution-signed acceptance record.

## Observed in the real packaged app

- Native lobby → Training Range opens the release-template battlefield. The native lobby has no visible window while the battlefield is active.
- Firing visibly drains the lower bar; it refills left to right and returns to Ready. Health and reload bars share width and left edge, both over the tank and in the HUD.
- Dropping a mine decreases inventory from three to two and shows the placed mine.
- Turret aiming, completed reload, mine placement, pillbox capture and blind fire all register as completed training lessons: **5/6** in the guide. The hidden target remains hidden when hit. Continuous driving was not completed through the UI tool's brief key taps; simulation driving remains covered by the native bridge tests.
- Shooting the practice pillbox changes it from Neutral to Your Pillbox/Rebuilding, then rebuilt ownership.
- Rebinding mine placement M → N updates the equipment hint and makes N spend a mine. Reset Controls restores M. Original HUD scale and controls were restored after testing.
- Inspection mode is visibly identified; fire and mine keys leave reload and inventory unchanged. Returning to the tank works. Sustained keyboard camera panning remains a human acceptance check.
- HUD scale 1.5 enlarges text and bars without changing battlefield framing. The settings card scrolls; the two status bars retain matching lengths and left edges. Scale was restored to 1.0.
- Full-screen entry and exit via the Window menu preserve battlefield and HUD layout; this is a layout check, not a 6K frame-time benchmark.
- Restart Training exits the old helper, starts exactly one replacement, restores three mines and the neutral practice pillbox.
- Closing the battlefield restores one native lobby and leaves no helper process running for this package.
- The ad-hoc lobby displays its Game Center connection failure and Retry Sign In action. Successful authenticated matching requires the signed test setup.

## Automated and performance evidence

- [Clean-checkout CI](https://github.com/welshofer/Incursion2/actions/runs/34164920499): native build, **73 Swift tests**, Godot runtime regressions all passed on `49f93a4`.
- Release build and nested strict signature verification passed.
- Final packaged 40-second playable route passed using the native simulation, authenticated bridge, exported PCK and release runtime. No script/runtime error was logged. Reviewed its screenshot after correcting the particle atlas UV issue.
- [Controlled artwork comparison](../Benchmarks/Results/LiftUpComparison.md) includes unchanged camera/viewport, clean render cadence and separately traced GPU work.

## Still to verify

Two signed Macs/accounts and full match/rematch/disconnect behavior; successful TestFlight processing and installation; sustained manual driving/inspection and audio listening; minimized/Dock recovery, sleep/wake and a second display; verified display presentation, energy consumption and a mainstream Mac. The distribution checklist in [README.md](README.md) is the acceptance guide for those checks.
