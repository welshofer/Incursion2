# Incursion project review — September 6, 2026

Incursion is worth reviving. It already has a working local match loop and enough combat mechanics to support a small multiplayer game. The agreed scope includes entirely new graphics. The strongest next step is a focused playable arena with a coherent new art set, corrected sprite rendering, comfortable controls, satisfying combat feedback, and a dependable way to play another round with friends.

This review covers the current `feat/water-mines-destruction-vfx` checkout at `aadfa0c`. It adds review materials only; application code is unchanged. The pre-existing untracked `.github/` directory was left untouched.

**What I verified**

- Built and tested the macOS app with Xcode 26.6 on macOS 26.6.2. All six existing XCTest cases passed. Two compiler warnings flag unused bot reaction-delay/easy-difficulty variables.
- Launched the unsigned Debug build, inspected the title screen and a solo match at the initial and expanded window sizes, and returned to the menu. This was a brief interaction check, not an extended human playtest or FPS measurement.
- Reviewed the active SwiftUI, SpriteKit, simulation, asset, and GameKit paths. The older RTS/editor implementation received only a structural inspection.
- Ran three complete eight-minute simulations with all four tanks controlled by the existing bots. Details and the standalone probe are included below.
- Game Center showed “Auth failed” in the unsigned local build. This does not establish whether a correctly signed distribution build can authenticate. No real two-Mac online match was tested. Audio routing was inspected in code; sound quality was not evaluated by listening.

Build command:

```sh
xcodebuild -project Incursion.xcodeproj -scheme Incursion \
  -configuration Debug -derivedDataPath /tmp/incursion-review-derived \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

**What is already useful**

SwiftUI handles the menus and HUD; SpriteKit renders the actual game. The simulation is separate from rendering, making automated combat and map tests practical. Existing systems include three tank classes, independent hull/turret controls, ricochets, directional armor, destructible walls, water and bridges, mines, class abilities, capturable pillboxes, pickups, fog, bots, and host-authoritative networking with prediction/interpolation code. The existing art is placeholder material for the replacement; the asset-loading and animation systems provide useful infrastructure.

These are reasons to improve the current implementation. An engine migration would add work without addressing the observed problems.

**Findings in `Sources/Renderer/TankArenaScene.swift`**

1. **P1 — The first full network snapshot can crash the joining player.** At lines 790–801, the callback sets `clientPredictedInputTick = snapshot.tick` and calls `applySnapshot`. At lines 955–976, missing prediction history triggers replay over `(snapshot.tick + 1) ... currentPredictedTick`. The bounds are reversed when both ticks are equal, so constructing the closed range traps. This is a source-confirmed execution path, not a reproduced two-Mac crash. Guard replay with `currentPredictedTick > snapshot.tick`; still restore state and prune buffers when there is nothing to replay. Cover the initial snapshot, equal ticks, a newer full snapshot, and ordinary replay.

2. **P1 — Turrets are stretched and positioned using the wrong image geometry.** Lines 2458–2462 create a square turret sprite, and lines 2548–2553 apply a tightly cropped texture without changing its size or pivot. The medium tank uses `Weapon_Color_A/Gun_05.png`, which the manifest records as 76×194 pixels. Rendering that as 256×256 makes it about 2.55 times too wide relative to its height. A comparison with the pack's padded image confirmed the mismatch. Define a consistent canvas, aspect-ratio policy, turret mount, and muzzle coordinates for the entirely new tank assets, and adapt the renderer to that contract. Verify all classes/colors at several hull and turret angles. The new artwork needs this renderer correction to display properly.

3. **P2 — Local motion is presented only when the simulation advances.** `updateSolo` and `updateHost` at lines 373–433 apply tank/camera positions on 30 Hz ticks, and line 1771 assigns tank positions directly. A higher SpriteKit frame rate does not interpolate those positions. Render between the previous/current simulation states each display frame, and use elapsed time for camera damping and visual effects. Measure performance on representative Macs before claiming a frame-rate target has been met.

4. **P2 — The advertised mouse controls are absent.** The active scene only processes WASD, arrow keys, Space, E, M, and backtick at lines 292–334. Input construction at lines 557–572 and 896–918 always sends `aim: .zero`. Mouse aiming/click-to-fire and Tab minimap toggling in `Docs/README.md` are not implemented in this scene. Choose a supported default and make code, help, and documentation agree. My provisional recommendation is WASD plus mouse aim/fire, retaining the current tank steering as an optional classic layout. The simulation's human-steering branch also needs to accept absolute aim; changing the view alone is insufficient.

5. **P2 — Audio lacks useful distance and directional information.** At lines 2788–2791, volume falloff and panning are calculated and discarded. Both branches play the same unpositioned action. Firing is inferred from reload increases and plays without a position at line 1799; firing/impact audio can also play for visually hidden combat. Introduce a small audio service with actual gain/pan, voice limits, separate effects/music levels, and event deduplication. Audit the firing samples: the current fire pool is named `bullet_impact_`. Existing explosions and hit effects can be retained after listening and mix review.

6. **P2 — Pickups communicate their type only through color.** Lines 2170–2191 render the six pickup types as small colored circles even though item art is bundled. Use distinct silhouettes/icons and short labels in the tutorial/HUD, with color as a supporting cue. This improves both recognition and accessibility.

**Findings in `Sources/Game/TankArenaSimulation.swift`**

**P1 — Network checksums cannot reliably match across Macs.** Lines 1807–1838 use Swift's `Hasher`, whose seed changes between executions. Two separate launches of the unchanged simulation probe produced initial checksums `3212957765479727461` and `5550884934464899265` for seed `0xC0FFEE`. The renderer compares this value against the host at line 961, so it can interpret matching states as mismatches. Apple explicitly documents that these hashes must not be reused across executions: [Hasher](https://developer.apple.com/documentation/swift/hasher).

Use a stable checksum over explicitly ordered and encoded state, and test it across separate processes. Also review what is being reconciled: `updateClient` replaces the local tank with its prediction before passing the assembled snapshot into reconciliation, and `restoreState` at lines 1841–1864 does not restore pillboxes, entity ID counters, wall-health state, or bot memories. A player-visible snapshot also filters mines. These observations mean the current snapshot is not a complete rollback checkpoint. Prefer prediction limited to local tank movement, or define a complete authoritative checkpoint and reconcile it before interpolation/visual overrides.

**Findings in `Sources/App/GameCenterManager.swift` and `TankArenaLobbyState.swift`**

**P1 — Authentication requests requiring UI are discarded.** `GameCenterManager.swift:64–67` returns when GameKit supplies a view controller, relying on a comment that macOS presents it automatically. Apple's contract says the game presents that controller: [authenticateHandler](https://developer.apple.com/documentation/gamekit/gklocalplayer/authenticatehandler). Present the supplied macOS controller through the active window, expose retry/recovery, and verify both signed-in and signed-out launches in a properly signed build. This code finding is separate from the unsigned build's observed authentication failure.

**P2 — The friend-group workflow is incomplete.** `TankArenaLobbyState.swift:119–149` starts automatic matchmaking; there is no invitation UI/listener in the active implementation. `returnToLobby` at lines 231–238 disconnects everyone and clears the lobby. Add an explicit invite-friends flow and a rematch action that keeps the group connected. Define host departure behavior clearly; other-player replacement with a bot already exists. These features serve the stated goal more directly than progression or additional weapon systems.

**Findings in `Sources/App/TankArenaGameView.swift` and `TankArenaLobbyView.swift`**

- **P2 — Standings disagree with the win rule.** The in-game sort at `TankArenaGameView.swift:197–200` and final sort at `TankArenaLobbyView.swift:385–388` rank by `kills * 3 - deaths`. The simulation wins on kill count. A player with 15 kills and 10 deaths can win while appearing below someone with 14 kills and zero deaths. Use one documented ranking rule for both tables and a stable player-index tie break. The live table visibly changed the ordering of players tied at 0/0 during inspection.
- **P2 — Overlays crowd the initial window.** The always-visible 320-point scoreboard, long help/tuning strip, large minimap, and roughly 540-point bottom HUD occupy much of the 900×450 captured window. Establish a comfortable initial/minimum window size and a compact HUD arrangement. Show the full scoreboard on demand; move tuning to developer settings. Add an ability name/key, mine count, and respawn countdown. The current “ABILITY READY” does not explain what E does.
- **P2 — Every snapshot updates broad SwiftUI state.** `TankArenaGameView.swift:113–117` assigns the complete snapshot and rebuilds the stats dictionary even when scores have not changed. Split the HUD and scoreboard into dedicated views with small state models; update scores only when their values change. This follows the SwiftUI review skill's guidance to isolate view work and avoid repeated transforms in frequently evaluated bodies. It is an optimization opportunity identified in code, not a measured bottleneck.

For example, the ranking fix can be a small, independently reviewable change:

```swift
// Before: the leaderboard uses a different score from the win condition.
if $0.scoreValue != $1.scoreValue { return $0.scoreValue > $1.scoreValue }
if $0.kills != $1.kills { return $0.kills > $1.kills }
return $0.deaths < $1.deaths

// After: kills first, with stable ordering for otherwise equal entries.
if $0.kills != $1.kills { return $0.kills > $1.kills }
if $0.deaths != $1.deaths { return $0.deaths < $1.deaths }
return $0.playerIndex < $1.playerIndex
```

The equal-kill timeout result is currently a draw regardless of deaths; keep that distinction explicit if deaths are used only to order tied rows.

**Playability evidence**

The live scene creates a 100×100 arena for four tanks (`TankArenaScene.swift:844–851`). To explore encounter pacing, the standalone probe initialized the default simulation, converted player 1 to a bot, and ran until the match ended. All other rules stayed at their defaults.

| Map seed | First projectile | First kill | Total kills after 8 minutes |
|---|---:|---:|---:|
| `0xC0FFEE` | 29.8 seconds | None | 0 |
| `0xA11CE` | 74.8 seconds | 100.9 seconds | 1 |
| `0xBEEF` | 29.5 seconds | 43.2 seconds | 13 |

This is a diagnostic sample of bot behavior, not a human-play balance study, a guarantee of deterministic repeats, or a representative map benchmark. It establishes that some default arenas can produce very little combat. Smaller authored layouts, clearer routes, bot navigation recovery, and reasons to converge deserve testing. The configured bot reaction delay is also calculated but unused at `TankArenaBotAI.swift:42`; changing that setting currently cannot soften reaction time.

Reproduction source: [Probe.swift](ReviewAssets/2026-09-06/Probe.swift). Captured output: [bot-pacing.txt](ReviewAssets/2026-09-06/bot-pacing.txt). Compile the probe with the simulation, types, config, map generator, bot AI, combat, pathfinding, archetypes, and asset manifest Swift files; do not include the app entry point. The probe is outside the application's source target.

**All-new graphics scope and proposed direction**

The user explicitly confirmed that all graphics need replacement. Plan a cohesive original art set across the whole game, including the menus. The first generated concept is an exploratory visual target, not implemented gameplay or an approved final style.

![First concept for entirely new Incursion graphics](ReviewAssets/2026-09-06/new-art-concept.png)

This concept explores substantial tank silhouettes, cohesive natural/industrial terrain, readable player markings, and a compact HUD. It was created with the built-in image generation tool; the [exact prompt](ReviewAssets/2026-09-06/art-concept-prompt.txt) is saved alongside it. Its illustrative perspective and small visual details still need normalization when producing actual overhead sprites and tile transitions. No generated artwork has been integrated into the running app.

| Art family | Initial production set |
|---|---|
| Tanks | Three original class silhouettes; separate hulls, turrets, animated treads, consistent pivots and muzzle positions; four readable player identities. |
| Terrain | One complete environment with coherent ground, roads, mud, water, bridge, wall edges/corners, damage states, and destroyed cover. |
| Objects | Props, pillboxes with ownership states, six distinct pickup icons/sprites, mines and their arming states. |
| Effects | Cannon flashes, projectiles/trails, armor/terrain impacts, explosions, smoke, wrecks, track marks, and ability effects. |
| Interface | Original title/key art, tank selection portraits, HUD icons, minimap symbols, score/victory presentation, and app icon. Native SwiftUI can still render the text, controls, and responsive layout. |

Produce one tank, a small terrain patch, a shot/impact sequence, and representative HUD icons first to prove scale, lighting, readability, and integration. Then expand that validated art system to the full inventory. Every production sprite needs deliberate alpha bounds, consistent lighting, and animation alignment; a concept image is not a ready-to-use sprite sheet.

Aim for a readable miniature battlefield with an arcade rhythm: substantial tank silhouettes, restrained terrain detail, clear shadows, warm muzzle flashes, bright readable shells, short smoke trails, and an unmistakable destruction effect. Use the strongest contrast for tanks, shots, and hazards. Give walls, passable ground, water, and bridges distinct shapes and values. Replace the current random tile patchwork with coherent surfaces and deliberate transitions. A subdued industrial palette with distinct player accents could preserve the retro character while making combat easier to read.

The title screen should show the tanks and explain the three classes. The battlefield should explain health, reload, ability, and mines at a glance. A small engine/tread layer, distinct cannon reports, armor impacts, reload-ready cue, pickup cue, and round-end sting would make actions easier to understand. Add optional music only after the effects mix works. Offer reduced camera shake and adjustable sound levels.

Captured references:

![Initial title screen](ReviewAssets/2026-09-06/title.png)

![Match at the default window size](ReviewAssets/2026-09-06/match-default-window.png)

![Expanded battlefield](ReviewAssets/2026-09-06/match-expanded.png)

**Suggested delivery sequence**

| Stage | Scope | Evidence needed to call it done |
|---|---|---|
| 1. Restore reliability | Fix snapshot crash, checksum/reconciliation design, authentication presentation, standings; add targeted regressions. | Two signed Macs can join, finish a match, and recover from a player leaving. |
| 2. Make one arena enjoyable | One compact authored arena with entirely new graphics, consistent input/help, correct sprite geometry, readable HUD/pickups, smoother presentation, improved combat audio, bot navigation/difficulty tuning. | New players can drive, aim, fire, use an ability, and recognize their tank without coaching; actual playtests confirm frequent encounters. |
| 3. Make game night easy | Friend invitations, persistent lobby/rematch, clear host controls, recovery UI, usable distribution build. | The group can install, join, play several rounds, and rematch without restarting matchmaking each time. |
| 4. Add replay value | Second tested arena, controller support/remapping, selectable match presets, optional 2v2 mode. | Additions work with the established input, HUD, networking, and match flow. |

For the first enjoyable build, trial three-to-five-minute rounds and encounter routes that can bring players together in roughly ten seconds. Treat those as tuning hypotheses, then measure them with people. Keep the existing three classes but defer further combat systems until the base movement, aiming, and encounter cadence are enjoyable.

Before sharing broadly, perform repeated multi-Mac matches, a 20–30 minute soak, latency/loss checks, host/client departure checks, and a launch test of the actual signed distribution artifact on a friend's Mac. The current six tests cover fog transitions and 900-tick simulation invariants; they do not cover those release conditions.

My first implementation recommendation is a small playable scene using the new art direction: one original tank, a compact arena, clear firing/impact effects, and a simpler HUD. Correct sprite geometry as part of that integration, and treat the network crash/checksum fixes as prerequisites for the first online test. This gives visible progress and addresses the reasons a match might fail to be enjoyable.
