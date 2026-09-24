# Lift-Up Plan: Incursion 2

> Historical audit at baseline `6ee4a17`. Later implementation outcomes
> supersede these proposed actions. See the [published second-cycle outcome](#published-outcome--2026-09-08)
> and [current implementation and acceptance status](implementation-status.md).
> Item IDs refer to this file only; the other audit cycle reuses them.

> Platform: macOS — native SwiftUI/AppKit lobby and Swift simulation, with the active Godot battlefield renderer.
> Surveyed: 2026-09-07
> Baseline: codex/incursion-2@6ee4a17 — clean tree at preflight; git fetch origin succeeded; up to date with origin/codex/incursion-2 (resolved origin/HEAD), 0 ahead / 0 behind. Final HEAD drift check: unchanged at 6ee4a17782c5fae99164232f04d309ad8e291d26; tree still clean before this report.
> Scope: Full Incursion 2 repository at /Users/welshofer/Developer/Incursion2. Incursion 1 is excluded.
> Coverage: Partial — surveyed the active native app, gameplay and networking, Godot bridge/rendering/HUD/effects, packaging, key tests and committed acceptance/benchmark evidence. Dormant RealityKit/SpriteKit renderers and the legacy editor were not deeply audited. No new live match, benchmark, accessibility session or external vulnerability scan was run.
> Attractiveness anchor: The user's cinematic tank splash artwork and supplied angled RTS screenshots — coherent cliffs, substantial vehicles, readable fortifications and convincing materials.

The current implementation has substantially more capability than the original audit: class models, normal/roughness terrain maps, treads, effects, engine audio, training, input remapping and release packaging are present. This plan targets the remaining gaps. Its recommendations come from current source inspection and explicitly cited committed acceptance records; those earlier runtime observations were not re-executed during this audit.

**27 selected improvements:** Performance 4; Functionality 4; Stability 4; Reliability 5; Security 1; Usability 4; Attractiveness 5. Candidate sets contained 7–8 items per dimension; 24 were dropped and 2 deferred. Items are ranked within each lens; REL-1 is the overall First move.

**Effort:** S = under a day; M = roughly 1–5 engineering days; L = more than a week or external coordination. **Impact:** S = local improvement; M = noticeable product improvement; L = major capability or quality step. These are estimates, not delivery promises.

All verification commands below ran from `/Users/welshofer/Developer/Incursion2`. Outputs are verbatim, including empty matches explicitly marked. Source ranges were re-read and matched immediately before each item was appended to this report. Code findings establish the stated path or behavior; they do not claim a new runtime reproduction unless expressly stated.

## Performance

Four selected. Minimap caching, shoe-reference reuse and bounded effects pools already exist; scratch-array reuse is deferred pending profiling.

### PERF-1. Measure a normal long match at real display sizes

**Location:** [GodotGame/playable_benchmark.gd:13](/Users/welshofer/Developer/Incursion2/GodotGame/playable_benchmark.gd:13)

**Finding:** The repeatable benchmark forces a 1920 × 1080 window and a 36-tile span. The committed comparison explicitly leaves 6K presentation, energy and other Macs unverified.

**Proof:**

```gdscript
	game=owner;output=path
	game.get_window().mode=Window.MODE_WINDOWED
	game.get_window().size=Vector2i(1920,1080)
	game.get_window().grab_focus()
	game.span=36.0
```

**Do:** Extend `GodotGame/playable_benchmark.gd` with configurable viewport and normal-match workload modes (new), keeping camera span identical between each paired comparison. Add a repeatable long-match measurement matrix (new) covering normal fog/AI, sustained effects, the user's full-screen display and a mainstream Apple Silicon Mac; record CPU/GPU frame work, verified presentation where available, and energy without treating submission cadence as scanout.

**Why:** This determines the real headroom for richer terrain and effects. The existing 1080p results are useful evidence, but do not answer the user's full-display or long-battle concern.

**Effort:** M · **Impact:** L

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n '1920|1080|span=|full.screen|presentation|Watts|mainstream|Only one' GodotGame/playable_benchmark.gd Benchmarks/Results/LiftUpComparison.md
```

```text
GodotGame/playable_benchmark.gd:3:# intervals are submission cadence; only a Metal trace can prove presentation.
GodotGame/playable_benchmark.gd:15:	game.get_window().size=Vector2i(1920,1080)
GodotGame/playable_benchmark.gd:17:	game.span=36.0
GodotGame/playable_benchmark.gd:29:	game.focused=true;game.paused=false;game.span=36.0
GodotGame/playable_benchmark.gd:60:	var result={"scenario":"playable-v1","map":game.map_name,"viewport_px":[game.get_viewport().size.x,game.get_viewport().size.y],"camera_width_tiles":game.span,"warmup_seconds":10,"sample_seconds":15,"native_simulation_tanks":4,"effects_per_second":4,"headless":DisplayServer.get_name()=="headless","render_interval_ms":percentiles("render_interval_ms"),"gpu_ms":percentiles("gpu_ms"),"render_cpu_ms":percentiles("render_cpu_ms"),"draw_calls":percentiles("draw_calls"),"samples":samples,"presentation_measurement":"Requires Metal/Game Performance trace; render intervals are not display presentation timestamps."}
Benchmarks/Results/LiftUpComparison.md:3:The updated tank and terrain artwork kept approximately 60 render updates per second on the M5 Max at an unchanged camera span and viewport. Its median GPU active time increased by 0.24 ms. This short run does not establish performance on other Macs or at full-screen 6K resolution.
Benchmarks/Results/LiftUpComparison.md:25:- Both art passes: **1920 × 1080 physical pixels, 36-tile horizontal camera span**, foreground, identical motion route, full terrain visibility for the benchmark only, full effects and HUD scale 1.0. Normal matches retain fog of war.
Benchmarks/Results/LiftUpComparison.md:34:The Godot Metal GPU timer returned unsupported zero values, so it is explicitly marked unavailable; the GPU numbers above come from Instruments instead. `frame_post_draw` measures rendering cadence, not display scanout. The traces contain presented-handler events, but their timestamps were not promoted to a verified display-presentation metric. Watts/energy and a mainstream Apple Silicon Mac still need measurement. Nominal thermal state alone does not prove low power consumption.
Benchmarks/Results/LiftUpComparison.md:36:Only one paired pass was taken; small differences can reflect normal system variation. Earlier exploratory runs with window occlusion or tracing inside the sample window are excluded. Current and packaged screenshots were reviewed; the particle texture-sheet grid was corrected and verified absent in the packaged screenshot.
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/playable_benchmark.gd'
```

```text
GodotGame/playable_benchmark.gd
```

</details>

### PERF-2. Reuse common snapshot work across recipients

**Location:** [Sources/Game/TankArenaSimulation.swift:174](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaSimulation.swift:174)

**Finding:** Each snapshot computes the authoritative checksum, while player views later discard it; broadcasts construct a separate view per recipient.

**Proof:**

```swift
    func snapshot(forPlayerIndex playerIndex: Int = 1) -> TankArenaSnapshot {
        let checksum = computeStateChecksum()
        let ghosts = buildGhostPositions(forPlayerIndex: playerIndex)
        var reloadProgress: [Int: Double] = [:]
        for (playerIndex, tank) in tanksByPlayerIndex {
```

**Do:** Refactor `Sources/Game/TankArenaSimulation.swift` to reuse an immutable per-tick common snapshot (new) and skip authoritative diagnostic hashing on render-only paths. Keep visibility, mine ownership, private cooldowns and audible-engine filtering per recipient, and validate multi-recipient equivalence plus measured allocation/CPU changes before claiming a speedup.

**Why:** Repeated sorting and hashing become more expensive as projectiles, effects and players increase. Sharing common work must preserve the existing fog-of-war privacy boundary.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'func snapshot|computeStateChecksum\(|var view = snapshot|let view = playerSnapshot|stateChecksum = 0|snapshotCache|cachedSnapshot|commonSnapshot' Sources/Game/TankArenaSimulation.swift
```

```text
174:    func snapshot(forPlayerIndex playerIndex: Int = 1) -> TankArenaSnapshot {
175:        let checksum = computeStateChecksum()
219:        var view = snapshot(forPlayerIndex: playerIndex)
248:        view.stateChecksum = 0
253:        let view = playerSnapshot(forPlayerIndex: playerIndex)
1791:    func computeStateChecksum() -> Int {
```

Command (exit 0):

```sh
rg -n 'sendFullSnapshot\(simulation|sendDynamicSnapshot\(simulation' Sources/Godot/TankArenaMatchDriver.swift
```

```text
134:            if full { network.sendFullSnapshot(simulation.playerSnapshot(forPlayerIndex: index), to: player) }
135:            else { network.sendDynamicSnapshot(simulation.dynamicSnapshot(forPlayerIndex: index), to: player) }
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaSimulation.swift'
```

```text
Sources/Game/TankArenaSimulation.swift
```

</details>

### PERF-3. Reuse visibility across unchanged simulation ticks

**Location:** [Sources/Game/TankArenaSimulation.swift:391](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaSimulation.swift:391)

**Finding:** The visibility cache is unconditionally rebuilt at the end of every simulation tick, even when the visibility inputs are unchanged.

**Proof:**

```swift
    private func refreshVisibleTileCache() {
        visibleTileIndicesByPlayerCache = visibleTileIndicesByPlayer()
    }
```

**Do:** Add visibility-input revision tracking (new) to `Sources/Game/TankArenaSimulation.swift` so stationary players can reuse their previous visibility results. Invalidate for actual position changes, terrain destruction, smoke and radar changes, deaths and spawns; compare outputs to full recomputation in regression cases before measuring the saved work.

**Why:** This specifically improves slow, stationary tank play. Existing per-tick caching already prevents some duplicate work, so the improvement is reuse between unchanged ticks.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'refreshVisibleTileCache|visibleTileIndicesByPlayerCache|visibilityRevision|visibilityDirty|func visibleTileIndicesByPlayer' Sources/Game/TankArenaSimulation.swift
```

```text
101:    private var visibleTileIndicesByPlayerCache: [Int: [Int]] = [:]
149:        refreshVisibleTileCache()
381:        refreshVisibleTileCache()
385:        if visibleTileIndicesByPlayerCache.isEmpty {
386:            visibleTileIndicesByPlayerCache = visibleTileIndicesByPlayer()
388:        return visibleTileIndicesByPlayerCache
391:    private func refreshVisibleTileCache() {
392:        visibleTileIndicesByPlayerCache = visibleTileIndicesByPlayer()
1464:    private func visibleTileIndicesByPlayer() -> [Int: [Int]] {
1849:        refreshVisibleTileCache()
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaSimulation.swift'
```

```text
Sources/Game/TankArenaSimulation.swift
```

</details>

### PERF-4. Keep lobby key art out of repeated image construction

**Location:** [Sources/App/TankArenaLobbyView.swift:10](/Users/welshofer/Developer/Incursion2/Sources/App/TankArenaLobbyView.swift:10)

**Finding:** The lobby constructs an NSImage from the key-art file within the view builder; its existing portrait cache is a separate path.

**Proof:**

```swift
                if let url = Bundle.main.url(forResource: "keyart", withExtension: "png", subdirectory: "TankArena/Revival"),
                   let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                }
```

**Do:** Move key-art image construction in `Sources/App/TankArenaLobbyView.swift` into a reusable cached resource (new). Check repeated lobby readiness/authentication updates and resizing for stable image reuse while preserving the existing crop.

**Why:** This is a small, low-risk reduction in main-thread resource work on the screen players repeatedly return to.

**Effort:** S · **Impact:** S

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'keyart|NSImage\(contentsOf|cache|static.*image' Sources/App/TankArenaLobbyView.swift Sources/Renderer/TankArenaArt.swift
```

```text
Sources/App/TankArenaLobbyView.swift:10:                if let url = Bundle.main.url(forResource: "keyart", withExtension: "png", subdirectory: "TankArena/Revival"),
Sources/App/TankArenaLobbyView.swift:11:                   let image = NSImage(contentsOf: url) {
Sources/Renderer/TankArenaArt.swift:8:    private static var images: [String: NSImage] = [:]
Sources/Renderer/TankArenaArt.swift:12:        if let cached = textures[key] { return cached }
Sources/Renderer/TankArenaArt.swift:14:        if let cached = textures[name] {
Sources/Renderer/TankArenaArt.swift:15:            sheet = cached
Sources/Renderer/TankArenaArt.swift:17:                  let image = NSImage(contentsOf: url) {
```

Command (exit 0):

```sh
rg --files -- 'Sources/App/TankArenaLobbyView.swift'
```

```text
Sources/App/TankArenaLobbyView.swift
```

</details>

## Functionality

Four selected. Mines, blind-fire damage and a rematch action already exist; an integrated editor is deferred.

### FUNC-1. Complete the first signed two-Mac friends match

**Location:** [Distribution/LocalAcceptance-20260907.md:29](/Users/welshofer/Developer/Incursion2/Distribution/LocalAcceptance-20260907.md:29)

**Finding:** The existing acceptance record explicitly lists successful signed matching and TestFlight installation as unverified.

**Proof:**

```text
Two signed Macs/accounts and full match/rematch/disconnect behavior; successful TestFlight processing and installation; sustained manual driving/inspection and audio listening; minimized/Dock recovery, sleep/wake and a second display; verified display presentation, energy consumption and a mainstream Mac. The distribution checklist in [README.md](README.md) is the acceptance guide for those checks.
```

**Do:** Execute the existing `Distribution/README.md` acceptance flow with two properly signed installs and two Game Center accounts, and append an evidence-backed acceptance record (new) to `Distribution/LocalAcceptance-20260907.md`. Cover invite/accept, readiness, full match completion, rematch, host/guest disconnect and relaunch; record dependencies on the second account/device honestly rather than treating local packaging as completion.

**Why:** This is the end-to-end proof that the game is ready for friends. It depends on the available Apple account/device setup and should follow the result-delivery fix.

**Effort:** L · **Impact:** L

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'Two signed|two.account|two.*Mac|TestFlight|Still to verify|rematch' Distribution/LocalAcceptance-20260907.md Distribution/README.md
```

```text
Distribution/LocalAcceptance-20260907.md:3:Build: `49f93a4` implementation, `Distribution/builds/local-003/Incursion2.app`, ad-hoc internal package. Apple M5 Max, macOS 26.6.2. This is not a TestFlight or distribution-signed acceptance record.
Distribution/LocalAcceptance-20260907.md:27:## Still to verify
Distribution/LocalAcceptance-20260907.md:29:Two signed Macs/accounts and full match/rematch/disconnect behavior; successful TestFlight processing and installation; sustained manual driving/inspection and audio listening; minimized/Dock recovery, sleep/wake and a second display; verified display presentation, energy consumption and a mainstream Mac. The distribution checklist in [README.md](README.md) is the acceptance guide for those checks.
Distribution/README.md:7:**TestFlight is the friends multiplayer path.** Apple's [macOS capabilities matrix](https://developer.apple.com/help/account/reference/supported-capabilities-macos/) lists Game Center for the Apple Developer Program/App Store channel, with no Developer ID support. The [Game Center setup guide](https://developer.apple.com/documentation/gamekit/initializing-and-configuring-game-center) requires incoming and outgoing network connections for sandboxed Mac targets.
Distribution/README.md:24:## Sign for TestFlight
Distribution/README.md:34:The profile must authorize this App ID and Game Center, without a development device list or debugging entitlement. The helper inherits the parent's sandbox; the parent carries Game Center and incoming/outgoing network entitlements. Upload the resulting `Incursion2.pkg` using Transporter or Xcode, then invite testers in App Store Connect. Increment `CURRENT_PROJECT_VERSION` before another upload. App Store/TestFlight processing and live two-account matching remain acceptance gates; packaging alone is not proof they work.
Distribution/README.md:51:- Install the same TestFlight build on both Macs; sign in with distinct Game Center accounts.
Distribution/README.md:54:- Play one complete match on River Valley and Canyon Pass. Each side should see matching kills, damage, captures and results; start a rematch without reconnecting.
Distribution/README.md:72:**Not yet certified:** TestFlight upload/processing, notarization, downloaded installation on another Mac, live head-to-head and sleep/two-display lifecycle. See `implementation-status.md` for local evidence.
```

Command (exit 0):

```sh
rg --files -- 'Distribution/LocalAcceptance-20260907.md'
```

```text
Distribution/LocalAcceptance-20260907.md
```

Command (exit 0):

```sh
rg --files -- 'Distribution/README.md'
```

```text
Distribution/README.md
```

</details>

### FUNC-2. Let the host choose longer battle rules

**Location:** [Sources/App/TankArenaLobbyView.swift:63](/Users/welshofer/Developer/Incursion2/Sources/App/TankArenaLobbyView.swift:63)

**Finding:** The active lobby advertises a fixed ten-kill, twelve-minute format; configuration types exist, but the lobby/start exchange does not expose selectable match rules.

**Proof:**

```swift
            HStack(spacing: 20) {
                Label("64 × 64 BATTLEFIELDS", systemImage: "map")
                Text("10 KILLS TO WIN")
                Text("12 MIN ROUNDS")
            }.font(ArenaStyle.label(10)).tracking(1).padding(.vertical, 8)
```

**Do:** Add host-selectable battle-length presets (new) to `Sources/App/TankArenaLobbyView.swift`, including the existing short format and a longer strategic option. Carry the chosen rules through `Sources/Game/TankArenaNetworkMessages.swift` and `Sources/Game/TankArenaMapSelection.swift`, reset readiness when they change, and derive the battlefield HUD's target and timer from those agreed rules.

**Why:** This supports the user's slower strategic battles without changing tank handling or forcing every session to last longer.

**Effort:** M · **Impact:** L

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'killTarget|timeLimitSeconds|12 MIN|10 KILLS|matchRules|battleLength|roundLength' Sources/App/TankArenaLobbyView.swift Sources/App/TankArenaLobbyState.swift Sources/Game/TankArenaNetworkMessages.swift Sources/Game/TankArenaMapSelection.swift GodotGame/hud.gd
```

```text
Sources/Game/TankArenaMapSelection.swift:29:            value.rules.killTarget = 100_000; value.rules.timeLimitSeconds = 86_400
Sources/App/TankArenaLobbyView.swift:65:                Text("10 KILLS TO WIN")
Sources/App/TankArenaLobbyView.swift:66:                Text("12 MIN ROUNDS")
```

Command (exit 0):

```sh
rg --files -- 'Sources/App/TankArenaLobbyView.swift'
```

```text
Sources/App/TankArenaLobbyView.swift
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaNetworkMessages.swift'
```

```text
Sources/Game/TankArenaNetworkMessages.swift
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaMapSelection.swift'
```

```text
Sources/Game/TankArenaMapSelection.swift
```

</details>

### FUNC-3. Teach bots to contest pillboxes and hold ground

**Location:** [Sources/Game/TankArenaBotAI.swift:5](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaBotAI.swift:5)

**Finding:** The bot state machine pursues tanks, pickups and patrol routes. It has no objective state for capturing or defending a pillbox.

**Proof:**

```swift
    case engage
    case retreat
    case pursue
    case collectPickup
}
```

**Do:** Extend `Sources/Game/TankArenaBotAI.swift` with capture/defend objective decisions (new), using only objectives the bot can legitimately see or remember. Supply the filtered objective information from `Sources/Game/TankArenaSimulation.swift` and verify that bots can select an approach, capture a neutral position and leave when the tactical cost becomes too high.

**Why:** Contested ground makes the detailed maps matter and gives solo practice a closer relationship to a match against friends.

**Effort:** L · **Impact:** L

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'case |pillbox|capture|defend|objective' Sources/Game/TankArenaBotAI.swift
```

```text
4:    case patrol
5:    case engage
6:    case retreat
7:    case pursue
8:    case collectPickup
73:        case .patrol:
80:        case .engage:
93:        case .retreat:
101:        case .pursue:
108:        case .collectPickup:
130:        case .patrol:
143:        case .engage:
156:        case .retreat:
167:        case .pursue:
176:        case .collectPickup:
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaBotAI.swift'
```

```text
Sources/Game/TankArenaBotAI.swift
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaSimulation.swift'
```

```text
Sources/Game/TankArenaSimulation.swift
```

Command (exit 0):

```sh
rg -n 'BotAI|capture|pillbox' Tests/TankArenaMapAndDeliveryTests.swift
```

```text
36:                XCTAssertFalse(map.pillboxSpawnPoints.contains { ($0 - point).lengthSquared < 16 })
```

</details>

### FUNC-4. Add class-ability practice to training

**Location:** [Sources/Game/TankArenaTrainingProgress.swift:21](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaTrainingProgress.swift:21)

**Finding:** Training completion currently records six core actions; the class abilities are not part of its completion set.

**Proof:**

```swift
        for event in snapshot.damageEvents where event.sourcePlayerIndex == player && event.targetPlayerIndex != player {
            let index = Int(event.targetPosition.y) * 64 + Int(event.targetPosition.x)
            if !visible.contains(index) { completed.insert("blind") }
        }
    }
```

**Do:** Extend `Sources/Game/TankArenaTrainingProgress.swift` and `GodotGame/hud.gd` with class-specific ability lessons and completion flags (new) for smoke, radar and artillery. Give each selected class a safe scenario that demonstrates its effect and cooldown, including an artillery preview/confirm/cancel exercise.

**Why:** Players should understand why to choose Scout, Vanguard or Juggernaut before a live match. This builds on the already functioning training range.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'completed.insert|ability|smoke|radar|artillery' Sources/Game/TankArenaTrainingProgress.swift
```

```text
14:        if let origin, (tank.position - origin).lengthSquared > 2.25 { completed.insert("drive") }
15:        if let initialTurret, abs(atan2(sin(tank.turretAngle - initialTurret), cos(tank.turretAngle - initialTurret))) > .pi / 6 { completed.insert("aim") }
17:        if fired && tank.reloadTicksRemaining == 0 { completed.insert("reload") }
18:        if snapshot.mines.contains(where: { $0.ownerPlayerIndex == player }) { completed.insert("mine") }
19:        if snapshot.pillboxes.contains(where: { $0.ownerPlayerIndex == player }) { completed.insert("capture") }
23:            if !visible.contains(index) { completed.insert("blind") }
```

Command (exit 0):

```sh
rg -n 'var lessons| / 6 completed|training.*ability' GodotGame/hud.gd
```

```text
262:	var lessons={"drive":"Drive away from the start using your drive keys.","aim":"Move the mouse to turn the turret.","reload":"Fire once and watch the lower bar refill.","mine":"Drop a mine with "+bindings.title("mine")+".","capture":"Destroy the nearby pillbox to capture it.","blind":"Fire east along the road into fog: a target waits 18 tiles from the start."}
267:	lines.append("%d / 6 completed · Targets never fire back."%done.size())
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaTrainingProgress.swift'
```

```text
Sources/Game/TankArenaTrainingProgress.swift
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/hud.gd'
```

```text
GodotGame/hud.gd
```

Command (exit 0):

```sh
rg -n 'TrainingProgress|completed|Training' Tests/GodotMatchTests.swift Tests/TankArenaMapAndDeliveryTests.swift
```

```text
Tests/TankArenaMapAndDeliveryTests.swift:59:    func testTrainingTargetsStayStillAndNeverFire() throws {
```

</details>

## Stability

Four selected. The earlier shell-cover, vehicle-overlap and reload-display issues already have implementation and regression evidence.

### STAB-1. Project artillery onto the ground under the cursor

**Location:** [GodotGame/battlefield.gd:333](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:333)

**Finding:** Artillery reuses a ray intersection at gun height, then sets its Y coordinate to zero without recomputing the intersection. That shifts the selected ground position under an angled camera.

**Proof:**

```gdscript
	var aim=aim_point(pointer);var ground=Vector3(aim.x,0,aim.z)
	for state in frame.tanks:
		if int(state.playerIndex)==player and point(state.position).distance_to(ground)<=artillery_range and aim.x>=0 and aim.x<64 and aim.z<=0 and aim.z> -64:
			requested_target={"x":aim.x,"y":-aim.z};ability_pressed=true;artillery_aim=false;suppress_fire=true;fire_pressed=false

```

**Do:** In `GodotGame/battlefield.gd`, add an explicit projection-plane parameter (new) and use ground-plane intersection consistently for artillery preview, range checking and confirmation. Preserve the gun-height plane for cannon aiming, and verify cursor alignment across zoom levels, window sizes and inspection-camera positions.

**Why:** This addresses a concrete remaining aiming-offset path while preserving the corrected cannon targeting.

**Effort:** S · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'func aim_point|0\.72-origin|func confirm_artillery|var aim=aim_point|artillery_preview.position|plane_height|ground_aim' GodotGame/battlefield.gd
```

```text
234:	var aim=aim_point(pointer)
260:func aim_point(screen: Vector2) -> Vector3:
262:	return origin+direction*((0.72-origin.y)/direction.y)
331:func confirm_artillery():
333:	var aim=aim_point(pointer);var ground=Vector3(aim.x,0,aim.z)
518:		artillery_preview.position=Vector3(aim.x,0.04,aim.z);artillery_preview.scale=Vector3.ONE*artillery_radius/3.0
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/battlefield.gd'
```

```text
GodotGame/battlefield.gd
```

Command (exit 0):

```sh
rg -n 'Artillery|artillery|aim_point|project_ray|projection' Tests/TankArenaBoundaryTests.swift GodotGame/tests/*.gd
```

```text
Tests/TankArenaBoundaryTests.swift:85:    func testGroundTargetedArtilleryUsesRequestedPointAndRejectsOutOfRange() throws {
Tests/TankArenaBoundaryTests.swift:92:                XCTAssertEqual(simulation.snapshot().artilleryStrikes.first?.targetPosition, target)
Tests/TankArenaBoundaryTests.swift:95:                XCTAssertTrue(simulation.snapshot().artilleryStrikes.isEmpty)
```

</details>

### STAB-2. Make release version numbers follow build settings

**Location:** [Sources/App/Info.plist:19](/Users/welshofer/Developer/Incursion2/Sources/App/Info.plist:19)

**Finding:** The source plist hardcodes both release and build versions, while the project and distribution checklist expect build settings to control them.

**Proof:**

```xml
	<key>CFBundleShortVersionString</key>
	<string>1.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
```

**Do:** Change `Sources/App/Info.plist` to substitute the version values supplied by `project.yml`. Add packaged-version validation (new) to `Scripts/package-release.py` so the final app's versions match the selected build settings and a build-number increment reaches the output bundle.

**Why:** This prevents the next upload from silently carrying the old build number and makes release identification consistent.

**Effort:** S · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'CFBundleShortVersionString|CFBundleVersion|CURRENT_PROJECT_VERSION|MARKETING_VERSION' Sources/App/Info.plist project.yml Distribution/README.md
```

```text
project.yml:12:    CURRENT_PROJECT_VERSION: 1
project.yml:13:    MARKETING_VERSION: 0.1.0
Distribution/README.md:34:The profile must authorize this App ID and Game Center, without a development device list or debugging entitlement. The helper inherits the parent's sandbox; the parent carries Game Center and incoming/outgoing network entitlements. Upload the resulting `Incursion2.pkg` using Transporter or Xcode, then invite testers in App Store Connect. Increment `CURRENT_PROJECT_VERSION` before another upload. App Store/TestFlight processing and live two-account matching remain acceptance gates; packaging alone is not proof they work.
Sources/App/Info.plist:19:	<key>CFBundleShortVersionString</key>
Sources/App/Info.plist:21:	<key>CFBundleVersion</key>
```

Command (exit 1):

```sh
rg -n 'CFBundleVersion|CFBundleShortVersionString|version' Scripts/package-release.py
```

```text
# (no matches)
```

Command (exit 0):

```sh
rg --files -- 'Sources/App/Info.plist'
```

```text
Sources/App/Info.plist
```

Command (exit 0):

```sh
rg --files -- 'project.yml'
```

```text
project.yml
```

Command (exit 0):

```sh
rg --files -- 'Scripts/package-release.py'
```

```text
Scripts/package-release.py
```

Command (exit 1):

```sh
rg -n 'CFBundleVersion|CFBundleShortVersionString|package.release|content.manifest' Tests/TankArenaMapAndDeliveryTests.swift
```

```text
# (no matches)
```

Command (exit 0):

```sh
plutil -extract CFBundleShortVersionString raw Distribution/builds/local-003/Incursion2.app/Contents/Info.plist
```

```text
1.0
```

Command (exit 0):

```sh
plutil -extract CFBundleVersion raw Distribution/builds/local-003/Incursion2.app/Contents/Info.plist
```

```text
1
```

</details>

### STAB-3. Classify visible armor impacts without private damage events

**Location:** [GodotGame/battlefield.gd:440](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:440)

**Finding:** The renderer identifies an armor impact by searching damage events, but the player snapshot sends only damage events targeting the local player. An outgoing visible enemy hit therefore normally takes the stone-impact path.

**Proof:**

```gdscript
		if focused and not paused and not first and not impacts.has(id):
			var armor_hit=false
			for event in frame.damageEvents:
				if point(event.targetPosition).distance_to(point(impact.position))<0.8:armor_hit=true;break
			fx.blast(point(impact.position,0.4),impact.type in ["explosion","artillery","mineDetonation","nuke"],armor_hit)
```

**Do:** Replace damage-event inference in `GodotGame/battlefield.gd` with an explicit public impact-material tag (new) emitted by `Sources/Game/TankArenaSimulation.swift`. Send the tag only on impacts already visible to that player, and verify distinct audible/visual feedback for visible armor and masonry hits without revealing hidden target health or hits.

**Why:** Correct feedback helps players understand whether a shot connected with armor or struck cover.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'armor_hit|damageEvents|impactMaterial|hitMaterial' GodotGame/battlefield.gd
```

```text
441:			var armor_hit=false
442:			for event in frame.damageEvents:
443:				if point(event.targetPosition).distance_to(point(impact.position))<0.8:armor_hit=true;break
444:			fx.blast(point(impact.position,0.4),impact.type in ["explosion","artillery","mineDetonation","nuke"],armor_hit)
```

Command (exit 0):

```sh
rg -n 'view.damageEvents|targetPlayerIndex == playerIndex|view.impacts' Sources/Game/TankArenaSimulation.swift
```

```text
229:        view.impacts = view.impacts.filter { sees($0.position) }
239:        view.damageEvents = view.damageEvents.filter { $0.targetPlayerIndex == playerIndex }.map {
257:            tanks: view.tanks, projectiles: view.projectiles, impacts: view.impacts,
259:            lastKnownEnemyPositions: view.lastKnownEnemyPositions, damageEvents: view.damageEvents,
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/battlefield.gd'
```

```text
GodotGame/battlefield.gd
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaSimulation.swift'
```

```text
Sources/Game/TankArenaSimulation.swift
```

</details>

### STAB-4. Make bot paths respect the tank's hull clearance

**Location:** [Sources/Game/TankArenaPathfinding.swift:214](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaPathfinding.swift:214)

**Finding:** Path smoothing checks passable grid cells along a line, while movement collision uses a finite, class-dependent hull. A line that clears cell centers is not sufficient to prove a hull clears a corner.

**Proof:**

```swift
            guard x >= 0, x < width, y >= 0, y < height else { return false }
            let idx = y * width + x
            if !terrain[idx].isPassable, !(x == from.col && y == from.row) {
                return false
            }
```

**Do:** Add hull-clearance-aware path checks (new) to `Sources/Game/TankArenaPathfinding.swift` and include the relevant hull size and terrain revision in the path cache in `Sources/Game/TankArenaSimulation.swift`. Apply the same clearance rule to direct paths and smoothing, then drive each tank class along tight bends to verify progress rather than merely accepting a list of waypoints.

**Why:** This targets a plausible source of corner snagging in bot navigation. Existing map tests check heavy-hull connectivity, but do not exercise the runtime path smoother; the audit establishes an algorithm mismatch, not a newly reproduced gameplay hang.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'radius|clearance|footprint|hasGridLineOfSight|isPassable' Sources/Game/TankArenaPathfinding.swift
```

```text
50:        if terrain.indices.contains(endIdx), !terrain[endIdx].isPassable {
67:        let hasDirectPath = hasGridLineOfSight(
123:                guard tile.isPassable else { continue }
128:                    if !adj1.isPassable || !adj2.isPassable {
183:                if hasGridLineOfSight(
200:    private static func hasGridLineOfSight(
216:            if !terrain[idx].isPassable, !(x == from.col && y == from.row) {
```

Command (exit 0):

```sh
rg -n 'private func cachedFindPath|pathCache\[|hullRadius' Sources/Game/TankArenaSimulation.swift
```

```text
673:    private func cachedFindPath(from: TankArenaVector2, to: TankArenaVector2) -> TankArenaPath? {
681:        if let cached = pathCache[startIdx]?[endIdx], (tickValue - cached.computedAtTick) < 30 {
690:            var startMap = pathCache[startIdx] ?? [:]
692:            pathCache[startIdx] = startMap
1419:        let radius = TankArenaCollision.hullRadius(for: tank.tankClass)
1548:            .map { .init(position: $0.position, radius: TankArenaCollision.hullRadius(for: $0.tankClass)) }
1554:                                   bodyRadius: TankArenaCollision.hullRadius(for: tank.tankClass),
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaPathfinding.swift'
```

```text
Sources/Game/TankArenaPathfinding.swift
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaSimulation.swift'
```

```text
Sources/Game/TankArenaSimulation.swift
```

Command (exit 0):

```sh
rg -n 'Pathfinder|clearance|smoothPath|hullRadius' Tests/*.swift
```

```text
Tests/TankArenaVehicleCollisionTests.swift:14:        TankArenaCollision.hullRadius(for: tanks[0].tankClass) + TankArenaCollision.hullRadius(for: tanks[1].tankClass)
Tests/TankArenaMapAndDeliveryTests.swift:12:            // Check traversable routes with the heaviest hull's clearance, not just single-cell connectivity.
Tests/TankArenaMapAndDeliveryTests.swift:13:            let radius = TankArenaCollision.hullRadius(for: .heavy)
```

</details>

## Reliability

Five selected. Existing lobby retries, local-helper heartbeat and solo pause handling were excluded.

### REL-1. Deliver the final match result reliably on every tick

**Location:** [Sources/Godot/TankArenaMatchDriver.swift:103](/Users/welshofer/Developer/Incursion2/Sources/Godot/TankArenaMatchDriver.swift:103)

**Finding:** Receiving the winning snapshot marks the driver finished before broadcast selection. An odd winning tick with no terrain change is not broadcast; an even tick usually sends the result only in an unreliable dynamic snapshot.

**Proof:**

```swift
                receive(benchmarking ? benchmarkSnapshot(simulation.snapshot()) : simulation.playerSnapshot(forPlayerIndex: localPlayerIndex))
                if simulation.hasTerrainChangesThisTick || simulation.currentTick.isMultiple(of: 2) {
                    broadcast(full: simulation.hasTerrainChangesThisTick || simulation.currentTick.isMultiple(of: 30))
                }
```

**Do:** In `Sources/Godot/TankArenaMatchDriver.swift`, deliver a terminal full snapshot reliably before completing the host's result transition, regardless of tick parity. Add a dedicated terminal-result control path with idempotent acknowledgment handling (new) in `Sources/Game/TankArenaNetworkSession.swift`, reusing `Sources/Game/TankArenaControlDelivery.swift` for bounded send-error retries while keeping ordinary live snapshots out of that queue. Verify odd/even winning ticks, initial send failure, duplicate final delivery and a peer that never acknowledges.

**Why:** All players must finish the same match and reach rematch together. This is a concrete code-path risk to the core friends-play goal; it has not been reproduced in a live two-Mac session.

**Effort:** M · **Impact:** L

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'finished|winnerPlayerIndex|broadcast\(|sendFullSnapshot|terminal|acknowledg|onMatchEnded' Sources/Godot/TankArenaMatchDriver.swift
```

```text
12:    var onMatchEnded: ((TankArenaSnapshot) -> Void)?
23:    private var finished = false
92:        guard ready, !finished, !(isSolo && (!focused || paused)) else { accumulator = 0; return }
105:                    broadcast(full: simulation.hasTerrainChangesThisTick || simulation.currentTick.isMultiple(of: 30))
111:            if finished { break }
122:        guard snapshot.tick >= (latest?.tick ?? -1), !finished else { return }
124:        if snapshot.winnerPlayerIndex != nil {
125:            finished = true; onMatchEnded?(snapshot)
129:    private func broadcast(full: Bool) {
134:            if full { network.sendFullSnapshot(simulation.playerSnapshot(forPlayerIndex: index), to: player) }
161:                base.winnerPlayerIndex = d.winnerPlayerIndex; base.damageEvents = d.damageEvents
```

Command (exit 0):

```sh
rg -n 'func sendFullSnapshot|sendControl|reliable|retry' Sources/Game/TankArenaNetworkSession.swift
```

```text
16:    private var retryingControlKeys: Set<String> = []
91:                if attempt > 1 { retryingControlKeys.insert(key) } else { retryingControlKeys.remove(key) }
92:            case .failed: failedControlKeys.insert(key); retryingControlKeys.remove(key)
93:            case .delivered: failedControlKeys.remove(key); retryingControlKeys.remove(key)
96:            transportNotice = controlSendFailed ? "A lobby message could not be sent. Check your connection and retry." :
97:                (retryingControlKeys.isEmpty ? nil : "Retrying connection…")
152:        sendToHost(data, mode: .unreliable)
159:        send(data, to: [player], mode: .unreliable)
162:    func sendFullSnapshot(_ snapshot: TankArenaSnapshot, to player: GKPlayer) {
166:        send(data, to: [player], mode: .reliable)
169:    func sendFullSnapshotToAll(_ snapshot: TankArenaSnapshot) {
173:        sendToAll(data, mode: .reliable)
193:            try match.sendData(toAllPlayers: data, with: .reliable)
203:            try match.sendData(toAllPlayers: data, with: .reliable)
213:            try match.send(data, to: [host], dataMode: .reliable)
221:        sendToAll(data, mode: .reliable)
```

Command (exit 0):

```sh
rg --files -- 'Sources/Godot/TankArenaMatchDriver.swift'
```

```text
Sources/Godot/TankArenaMatchDriver.swift
```

Command (exit 0):

```sh
rg --files -- Sources/Game/TankArenaNetworkSession.swift
```

```text
Sources/Game/TankArenaNetworkSession.swift
```

Command (exit 0):

```sh
rg --files -- Sources/Game/TankArenaControlDelivery.swift
```

```text
Sources/Game/TankArenaControlDelivery.swift
```

Command (exit 0):

```sh
rg -n 'func submit|func retryFailed|func cancel|private func attempt|Live|live snapshots' Sources/Game/TankArenaControlDelivery.swift
```

```text
4:/// Unreliable inputs and live snapshots must never enter this queue.
21:    func submit(key: String, send: @escaping () throws -> Void, delivered: @escaping () -> Void = {}) {
27:    func retryFailed() {
33:    func cancel() { for task in tasks.values { task.cancel() }; tasks.removeAll(); pending.removeAll() }
35:    private func attempt(_ key: String) {
```

Command (exit 0):

```sh
rg -n 'TankArenaMatchDriver|winnerPlayerIndex|MatchEnded|Final|Terminal' Tests/GodotMatchTests.swift
```

```text
16:            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
44:            onMatchEnded: { _ in })
```

</details>

### REL-2. Detect a stalled remote host independently of the renderer

**Location:** [Sources/Godot/TankArenaMatchDriver.swift:168](/Users/welshofer/Developer/Incursion2/Sources/Godot/TankArenaMatchDriver.swift:168)

**Finding:** Clients consume incoming snapshots without tracking how long the authoritative state has stopped advancing. The Godot connection indicator measures the healthy local bridge heartbeat, so it can remain clear during a remote-host stall.

**Proof:**

```swift
                clientBase = base; receive(base)
            }
            if let snapshot = network.latestReceivedFullSnapshot { clientBase = snapshot; latest = snapshot }
        }
    }
```

**Do:** Add authoritative-snapshot age tracking and a bounded stall/recovery state (new) to `Sources/Godot/TankArenaMatchDriver.swift`. Expose that state through `Sources/Godot/GodotMatchBridge.swift` to the match HUD, idle stale input, and offer a clear recovery/leave path; test dropped traffic while the local bridge continues to answer heartbeats.

**Why:** An unresponsive match should become a clear recoverable state. Existing explicit disconnect handling does not cover silent traffic loss before a disconnect callback.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'deadline|timeout|snapshotAge|lastSnapshot|lastReceived|heartbeat|stale' Sources/Godot/TankArenaMatchDriver.swift Sources/Godot/GodotMatchBridge.swift
```

```text
Sources/Godot/GodotMatchBridge.swift:57:        var deadline: Task<Void, Never>?
Sources/Godot/GodotMatchBridge.swift:60:    private var heartbeat: Task<Void, Never>?
Sources/Godot/GodotMatchBridge.swift:62:    private var heartbeatSent = 0.0
Sources/Godot/GodotMatchBridge.swift:124:        heartbeat = Task { [weak self] in
Sources/Godot/GodotMatchBridge.swift:177:        candidates[id]?.deadline = Task { [weak self] in
Sources/Godot/GodotMatchBridge.swift:188:        candidate.deadline?.cancel(); candidate.connection.cancel()
Sources/Godot/GodotMatchBridge.swift:202:                    candidates.removeValue(forKey: id)?.deadline?.cancel()
Sources/Godot/GodotMatchBridge.swift:228:        if now - heartbeatSent > 5 { lastHeartbeat = now }
Sources/Godot/GodotMatchBridge.swift:232:        heartbeatSent = now
Sources/Godot/GodotMatchBridge.swift:259:            lastHeartbeat = CACurrentMediaTime(); heartbeatSent = lastHeartbeat
Sources/Godot/GodotMatchBridge.swift:320:        heartbeat?.cancel(); heartbeat = nil
```

Command (exit 0):

```sh
rg -n 'heartbeat_at|connection_stale' GodotGame/battlefield.gd
```

```text
14:var heartbeat_at=0.0
16:var connection_stale=false
139:	if time-last_poll_at>5:heartbeat_at=time
159:			heartbeat_at=time;send({"type":"pong"});heartbeat_pongs+=1
161:	connection_stale=hello_sent and time-heartbeat_at>4
162:	if connection_stale:
166:	if hello_sent and time-heartbeat_at>12:leave()
291:	if paused or connection_stale or inspecting:throttle=0;turn=0;turret=0;firing=false;direction=Vector2.ZERO
```

Command (exit 0):

```sh
rg --files -- 'Sources/Godot/TankArenaMatchDriver.swift'
```

```text
Sources/Godot/TankArenaMatchDriver.swift
```

Command (exit 0):

```sh
rg --files -- 'Sources/Godot/GodotMatchBridge.swift'
```

```text
Sources/Godot/GodotMatchBridge.swift
```

</details>

### REL-3. Reject stale matchmaking results after cancel and retry

**Location:** [Sources/App/TankArenaMatchmaker.swift:54](/Users/welshofer/Developer/Incursion2/Sources/App/TankArenaMatchmaker.swift:54)

**Finding:** The invite-controller delegate connects its result unconditionally. The separate automatic matching path checks only the phase, which cannot distinguish an old request from a new request in the same phase.

**Proof:**

```swift
        Task { @MainActor [weak self] in
            self?.dismiss()
            self?.lobby?.connect(transfer.value)
        }
    }
```

**Do:** Add a matchmaking attempt identity (new) across `Sources/App/TankArenaMatchmaker.swift` and `Sources/App/TankArenaLobbyState.swift`, invalidate it on cancel and replacement, and disconnect late results from an obsolete attempt. Verify cancel-then-retry and a late invite-controller success so an old result cannot replace the current lobby or clear a newer error state.

**Why:** This prevents asynchronous Game Center completion from undoing the player's latest action.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'generation|attempt|requestID|phase == .matchmaking|connect\(transfer|connect\(match\)|func cancelMatchmaking' Sources/App/TankArenaMatchmaker.swift Sources/App/TankArenaLobbyState.swift
```

```text
Sources/App/TankArenaLobbyState.swift:214:            guard phase == .matchmaking else { match.disconnect(); return }
Sources/App/TankArenaLobbyState.swift:215:            connect(match)
Sources/App/TankArenaLobbyState.swift:222:    func cancelMatchmaking() {
Sources/App/TankArenaMatchmaker.swift:56:            self?.lobby?.connect(transfer.value)
```

Command (exit 0):

```sh
rg --files -- 'Sources/App/TankArenaMatchmaker.swift'
```

```text
Sources/App/TankArenaMatchmaker.swift
```

Command (exit 0):

```sh
rg --files -- 'Sources/App/TankArenaLobbyState.swift'
```

```text
Sources/App/TankArenaLobbyState.swift
```

</details>

### REL-4. Include all active native code in release freshness checks

**Location:** [Scripts/build-content-manifest.py:10](/Users/welshofer/Developer/Incursion2/Scripts/build-content-manifest.py:10)

**Finding:** The manifest includes Game, Godot and one renderer Swift file, but excludes active App code and the active fog-model source. The packager uses this manifest to reject stale native builds.

**Proof:**

```python
rules=list((root/'Sources/Game').glob('*.swift')) + [root/'Sources/Renderer/Battlefield3DCamera.swift']
content=rules+list((root/'Sources/Godot').glob('*.swift'))
content += [root/'GodotGame/project.godot', root/'GodotGame/export_presets.cfg']
content += [p for p in (root/'GodotGame').rglob('*') if p.is_file() and '.godot' not in p.parts and 'tests' not in p.parts and p.suffix in {'.gd','.gdshader','.tscn','.scn','.tres','.png','.wav','.json'} and p.name!='validation.json']
Path(sys.argv[1]).write_text(json.dumps({'contentHash':digest(content),'rulesHash':digest(rules)},sort_keys=True)+'\n')
```

**Do:** Expand the native build-input fingerprint in `Scripts/build-content-manifest.py` to include the active app and renderer dependencies and relevant build metadata, keeping rules compatibility separately defined. Validate `Scripts/package-release.py` with fixture changes (new) showing that editing active native UI or fog code rejects an old app, while non-runtime documentation does not require a rebuild.

**Why:** A package must not combine updated battlefield resources with a stale native executable that the freshness check incorrectly accepts.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'Sources/|content|rules' Scripts/build-content-manifest.py
```

```text
1:"""Hash deployable game content independently of checkout path, date and import caches."""
10:rules=list((root/'Sources/Game').glob('*.swift')) + [root/'Sources/Renderer/Battlefield3DCamera.swift']
11:content=rules+list((root/'Sources/Godot').glob('*.swift'))
12:content += [root/'GodotGame/project.godot', root/'GodotGame/export_presets.cfg']
13:content += [p for p in (root/'GodotGame').rglob('*') if p.is_file() and '.godot' not in p.parts and 'tests' not in p.parts and p.suffix in {'.gd','.gdshader','.tscn','.scn','.tres','.png','.wav','.json'} and p.name!='validation.json']
14:Path(sys.argv[1]).write_text(json.dumps({'contentHash':digest(content),'rulesHash':digest(rules)},sort_keys=True)+'\n')
```

Command (exit 0):

```sh
rg -n 'manifest|stale' Scripts/package-release.py
```

```text
20:with tempfile.TemporaryDirectory(prefix='incursion-manifest-') as td:
21:    current=Path(td)/'manifest.json';run('python3',root/'Scripts/build-content-manifest.py',current)
22:    if json.loads(current.read_text())!=json.loads((source/'Contents/Resources/content-manifest.json').read_text()):
23:        raise SystemExit('Release build content is stale. Rebuild before packaging.')
66:(out/'receipt.json').write_text(json.dumps({'channel':a.channel,'identity':identity,'godot':'4.7.2 release template','notarized':a.channel=='direct','game_center':a.channel=='testflight','content_manifest':json.loads((resources/'content-manifest.json').read_text())},indent=2)+'\n')
```

Command (exit 0):

```sh
rg --files -- 'Scripts/build-content-manifest.py'
```

```text
Scripts/build-content-manifest.py
```

Command (exit 0):

```sh
rg --files -- 'Scripts/package-release.py'
```

```text
Scripts/package-release.py
```

Command (exit 0):

```sh
rg -n 'TankArenaFogOfWarModel' Sources/Godot/GodotMatchBridge.swift Sources/Renderer/TankArenaFogModel.swift
```

```text
Sources/Renderer/TankArenaFogModel.swift:9:struct TankArenaFogOfWarModel: Equatable, Sendable {
Sources/Godot/GodotMatchBridge.swift:72:    private var fog = TankArenaFogOfWarModel()
```

</details>

### REL-5. Keep failed settings saves visible until resolved

**Location:** [GodotGame/hud.gd:137](/Users/welshofer/Developer/Incursion2/GodotGame/hud.gd:137)

**Finding:** A settings-save failure writes its error into the connection-status label, which the healthy network poll clears on the next frame.

**Proof:**

```gdscript
func save_settings():
	var settings=ConfigFile.new();settings.set_value("game","mouse",mouse_aim);settings.set_value("game","map",show_map)
	settings.set_value("game","reduced",reduced);settings.set_value("game","volume",volume)
	settings.set_value("game","engine_volume",engine_volume);settings.set_value("game","hud_scale",ui_scale);bindings.save(settings)
	if settings.save("user://settings.cfg")!=OK:connection_status.text="Settings could not be saved. Check available disk space."
```

**Do:** In `GodotGame/hud.gd`, add a persistent settings-save error state and retry affordance (new) independent of the connection indicator. Adjust `GodotGame/battlefield.gd` so normal heartbeat updates cannot erase that failure, and verify an unwritable settings destination followed by a successful retry.

**Why:** Players should not believe their remapped controls or sound settings were saved when persistence failed.

**Effort:** S · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'Settings could not|settings.save|save_error|save_status|connection_status.text' GodotGame/hud.gd GodotGame/battlefield.gd
```

```text
GodotGame/battlefield.gd:164:		hud.connection_status.text="Waiting for match connection…"
GodotGame/battlefield.gd:165:	else:hud.connection_status.text=""
GodotGame/hud.gd:141:	if settings.save("user://settings.cfg")!=OK:connection_status.text="Settings could not be saved. Check available disk space."
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/hud.gd'
```

```text
GodotGame/hud.gd
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/battlefield.gd'
```

```text
GodotGame/battlefield.gd
```

</details>

## Security

One selected. Six other candidates were already implemented. This source audit does not invent additional security findings to reach five and is not a CVE scan or penetration test.

### SEC-1. Bound peer traffic before decompression and actor queuing

**Location:** [Sources/Game/TankArenaNetworkSession.swift:264](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaNetworkSession.swift:264)

**Finding:** Every received packet first queues a MainActor task, and accepted-peer packets are decompressed before the existing per-message rate limits run. A connected peer can therefore impose decoding/queue work even when its messages are later rejected.

**Proof:**

```swift
        let gamePlayerID = player.gamePlayerID
        Task { @MainActor in
            self.handleReceived(data: data, fromGamePlayerID: gamePlayerID)
        }
    }
```

**Do:** Add a bounded per-peer ingress byte/packet budget (new) in `Sources/Game/TankArenaNetworkSession.swift` before unbounded actor-task creation, and perform cheap header/role/match checks before payload decompression. Refactor `Sources/Game/TankArenaNetworkMessages.swift` only as needed to separate bounded envelope inspection from decoding, and test bursts of invalid, stale-match and oversized inputs while legitimate control messages remain serviceable.

**Why:** This narrows denial-of-service exposure from a connected participant. Current size, decompression, sender and post-decode rate limits remain useful and should be retained.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'Task \{ @MainActor|handleReceived|Serializer.decode\(|shouldAcceptMessage|isConnectedPlayer|ingress|byteBudget|packetBudget' Sources/Game/TankArenaNetworkSession.swift
```

```text
253:            handleReceived(data: data, fromGamePlayerID: localGamePlayerID)
265:        Task { @MainActor in
266:            self.handleReceived(data: data, fromGamePlayerID: gamePlayerID)
272:        Task { @MainActor in
307:    private func handleReceived(data: Data, fromGamePlayerID gamePlayerID: String) {
308:        guard isConnectedPlayer(gamePlayerID) else { return }
309:        guard let decoded = TankArenaMessageSerializer.decode(data: data) else { return }
313:        guard isConnectedPlayer(gamePlayerID) else { return }
323:            guard shouldAcceptMessage(
349:            guard shouldAcceptMessage(
376:            guard shouldAcceptMessage(
398:            guard shouldAcceptMessage(
415:            guard shouldAcceptMessage(
430:            guard shouldAcceptMessage(
450:            guard shouldAcceptMessage(
478:    private func isConnectedPlayer(_ gamePlayerID: String) -> Bool {
1047:    private func shouldAcceptMessage(
```

Command (exit 0):

```sh
rg -n 'static func decode\(|maxSerialized|maxCompressed|maxDecoded|OutputFilter' Sources/Game/TankArenaNetworkMessages.swift
```

```text
74:    private static let maxSerializedMessageBytes = 300_000
75:    private static let maxCompressedPayloadBytes = 280_000
76:    private static let maxDecodedPayloadBytes = 1_200_000
82:        guard binaryData.count <= maxDecodedPayloadBytes else { return nil }
85:        guard compressed.count <= maxCompressedPayloadBytes else { return nil }
96:    static func decode(data: Data) -> (type: TankArenaMessageType, matchID: UInt64, payload: Data)? {
97:        guard data.count <= maxSerializedMessageBytes else { return nil }
107:        guard compressedPayload.count <= maxCompressedPayloadBytes else { return nil }
112:            let filter = try OutputFilter(.decompress, using: .lz4, bufferCapacity: 32_768) { chunk in
114:                guard chunk.count <= maxDecodedPayloadBytes - finalData.count else {
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaNetworkSession.swift'
```

```text
Sources/Game/TankArenaNetworkSession.swift
```

Command (exit 0):

```sh
rg --files -- 'Sources/Game/TankArenaNetworkMessages.swift'
```

```text
Sources/Game/TankArenaNetworkMessages.swift
```

Command (exit 0):

```sh
rg -n 'Serializer|rate|Rate|flood|Flood|decode|Packet|packet' Tests/TankArenaBoundaryTests.swift
```

```text
6:        let seed = try XCTUnwrap(TankArenaMessageSerializer.encode([1, 2], type: .input))
10:        XCTAssertNil(TankArenaMessageSerializer.decode(data: bomb))
12:        XCTAssertNil(TankArenaMessageSerializer.decode(data: corrupt))
13:        XCTAssertNotNil(TankArenaMessageSerializer.decode(data: seed))
29:            let packet = try XCTUnwrap(TankArenaMessageSerializer.encode(host, type: .fullSnapshot))
30:            let decoded = try XCTUnwrap(TankArenaMessageSerializer.decode(data: packet))
31:            var client = try XCTUnwrap(TankArenaMessageSerializer.decodePayload(TankArenaSnapshot.self, from: decoded.payload))
102:        let map = TankArenaMapGenerator.GeneratedMap(terrain: Array(repeating: .groundA, count: 4096), width: 64, height: 64,
```

</details>

## Usability

Four selected. Remapping, artillery preview/cancel and HUD scaling are already available.

### USE-1. Show the player's remapped controls in the lobby

**Location:** [Sources/App/TankArenaLobbyView.swift:27](/Users/welshofer/Developer/Incursion2/Sources/App/TankArenaLobbyView.swift:27)

**Finding:** The lobby footer always advertises the original keys, while the battlefield already saves and displays remapped controls.

**Proof:**

```swift
                    HStack {
                        Text("W S  DRIVE    A D  TURN    MOUSE  AIM + FIRE    E  ABILITY    M  MINE")
                        Spacer()
                        Text("NATIVE MAC ARCADE")
                    }.font(ArenaStyle.label(10)).tracking(0.8).foregroundStyle(.white.opacity(0.65))
```

**Do:** Replace literal control hints in `Sources/App/TankArenaLobbyView.swift` with a shared control-preference presentation (new) that reads the same effective bindings as `GodotGame/input_bindings.gd`. Update both the footer and class-ability key badge after a settings change or reset, and verify the displayed key performs the promised action in the next match.

**Why:** This prevents the native lobby from contradicting the controls the player just configured.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'W S  DRIVE|Text\("E"\)|bindings|UserDefaults|AppStorage' Sources/App/TankArenaLobbyView.swift
```

```text
28:                        Text("W S  DRIVE    A D  TURN    MOUSE  AIM + FIRE    E  ABILITY    M  MINE")
117:                    Text("E").padding(.horizontal, 4).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 2))
```

Command (exit 0):

```sh
rg -n 'load_settings|save\(|rebind|func title' GodotGame/input_bindings.gd
```

```text
7:func load_settings(settings: ConfigFile):
23:func rebind(action: String, key: int) -> String:
31:func save(settings: ConfigFile):
33:func title(action: String) -> String:
```

Command (exit 0):

```sh
rg --files -- 'Sources/App/TankArenaLobbyView.swift'
```

```text
Sources/App/TankArenaLobbyView.swift
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/input_bindings.gd'
```

```text
GodotGame/input_bindings.gd
```

</details>

### USE-2. Show weapons as unavailable while the tank is destroyed

**Location:** [GodotGame/hud.gd:152](/Users/welshofer/Developer/Incursion2/GodotGame/hud.gd:152)

**Finding:** The HUD changes the tank label to a respawn countdown but still derives CANNON READY purely from reload ticks; the targeting status also derives Ready without checking life state.

**Proof:**

```gdscript
		if tank.respawnTicksRemaining>0:tank_status.text="BACK IN %ds"%int(ceil(tank.respawnTicksRemaining/30.0))
		health.max_value=tank.maxHealth;health.value=tank.health
		gun_status.text="● CANNON READY" if tank.reloadTicksRemaining<=0 else "RELOADING    %.1fs"%(tank.reloadTicksRemaining/30.0)
		ready_bar.max_value=1;ready_bar.value=snapshot.reloadProgressByPlayerIndex.get(str(player),1)
```

**Do:** Make `GodotGame/hud.gd` and `GodotGame/battlefield.gd` prioritize a destroyed/respawning presentation (new) over reload, targeting and ability-ready messages. Restore the normal bars and reticle from the first live snapshot after respawn, and inspect a death that occurs with a loaded cannon.

**Why:** The status display should describe actions the player can actually perform.

**Effort:** S · **Impact:** S

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'respawn|isAlive|CANNON READY|var text="READY"|gun_status|targeting_status' GodotGame/hud.gd GodotGame/battlefield.gd
```

```text
GodotGame/battlefield.gd:200:			engine_active=not paused and model.state.health>0 and model.state.respawnTicksRemaining==0
GodotGame/battlefield.gd:373:		model.node.visible=state.health>0 and state.respawnTicksRemaining<=0
GodotGame/battlefield.gd:516:		var text="READY";var color=Color(0.32,0.9,0.65)
GodotGame/battlefield.gd:526:		hud.targeting_status.text=text;hud.targeting_status.modulate=color;reticle_material.albedo_color=color
GodotGame/hud.gd:11:var gun_status: Label
GodotGame/hud.gd:29:var targeting_status: Label
GodotGame/hud.gd:83:	gun_status=label("CANNON READY",13);gun_status.modulate=Color(0.95,0.74,0.34);v.add_child(gun_status)
GodotGame/hud.gd:85:	targeting_status=label("",11);v.add_child(targeting_status)
GodotGame/hud.gd:152:		if tank.respawnTicksRemaining>0:tank_status.text="BACK IN %ds"%int(ceil(tank.respawnTicksRemaining/30.0))
GodotGame/hud.gd:154:		gun_status.text="● CANNON READY" if tank.reloadTicksRemaining<=0 else "RELOADING    %.1fs"%(tank.reloadTicksRemaining/30.0)
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/hud.gd'
```

```text
GodotGame/hud.gd
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/battlefield.gd'
```

```text
GodotGame/battlefield.gd
```

</details>

### USE-3. Give training directions a visible compass reference

**Location:** [GodotGame/hud.gd:261](/Users/welshofer/Developer/Incursion2/GodotGame/hud.gd:261)

**Finding:** The blind-fire lesson says to fire east, but the angled battlefield has no compass or dedicated training direction marker.

**Proof:**

```gdscript
	var done=progress.get("completed",[])
	var lessons={"drive":"Drive away from the start using your drive keys.","aim":"Move the mouse to turn the turret.","reload":"Fire once and watch the lower bar refill.","mine":"Drop a mine with "+bindings.title("mine")+".","capture":"Destroy the nearby pillbox to capture it.","blind":"Fire east along the road into fog: a target waits 18 tiles from the start."}
	var lines=PackedStringArray()
	for key in lessons:
		if not key in done:lines.append(lessons[key]);break
```

**Do:** Add a north/east reference and a training-only direction cue (new) to `GodotGame/hud.gd`, aligned to the actual world orientation. Mark the instructed firing lane and general direction without drawing the hidden enemy or its health, and verify a new player can complete the blind-fire lesson without interpreting world coordinates.

**Why:** This makes the training instruction actionable on the sloped camera view.

**Effort:** S · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'east|compass|NORTH|bearing|waypoint|training.*marker' GodotGame/hud.gd GodotGame/battlefield.gd
```

```text
GodotGame/hud.gd:262:	var lessons={"drive":"Drive away from the start using your drive keys.","aim":"Move the mouse to turn the turret.","reload":"Fire once and watch the lower bar refill.","mine":"Drop a mine with "+bindings.title("mine")+".","capture":"Destroy the nearby pillbox to capture it.","blind":"Fire east along the road into fog: a target waits 18 tiles from the start."}
GodotGame/battlefield.gd:498:	fx.update_distant_engines([{"bearing":0,"intensity":0.25,"load":0.5}],audio_listener.global_position,1.0,true)
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/hud.gd'
```

```text
GodotGame/hud.gd
```

</details>

### USE-4. Distinguish local test builds from Game Center friends builds

**Location:** [Sources/App/GameCenterManager.swift:31](/Users/welshofer/Developer/Incursion2/Sources/App/GameCenterManager.swift:31)

**Finding:** Multiplayer capability is currently inferred only by excluding the direct channel. The local package lacks Game Center entitlements but still enters the sign-in/retry flow, as the acceptance record confirms.

**Proof:**

```swift
    private(set) var authState: AuthState = .unknown

    var supportsMultiplayer: Bool { Bundle.main.object(forInfoDictionaryKey: "IncursionDistributionChannel") as? String != "direct" }
```

**Do:** Replace the channel-only capability decision in `Sources/App/GameCenterManager.swift` with an explicit package capability signal (new) supplied by `Scripts/package-release.py`, while preserving supported signed development builds. Show local-test, direct-solo and signed-friends states accurately in the lobby so an unsupported package does not encourage repeated sign-in attempts.

**Why:** This removes a misleading failure loop while keeping a clear route to the signed friends build.

**Effort:** S · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'supportsMultiplayer|IncursionDistributionChannel' Sources/App/GameCenterManager.swift
```

```text
33:    var supportsMultiplayer: Bool { Bundle.main.object(forInfoDictionaryKey: "IncursionDistributionChannel") as? String != "direct" }
47:        guard supportsMultiplayer else { authState = .unavailable; return }
```

Command (exit 0):

```sh
rg -n 'game_center|IncursionDistributionChannel|parent_entitlements' Scripts/package-release.py
```

```text
34:info_path=app/'Contents/Info.plist';info=plistlib.loads(info_path.read_bytes());info['IncursionDistributionChannel']=a.channel;info_path.write_bytes(plistlib.dumps(info))
38:parent_entitlements=root/'Distribution/GameCenter.entitlements' if a.channel=='testflight' else root/'Distribution/Runtime.entitlements'
49:        requested=plistlib.loads(parent_entitlements.read_bytes())
52:        parent_entitlements=out/'signed-entitlements.plist';parent_entitlements.write_bytes(plistlib.dumps(requested))
55:run('codesign',*options,'--entitlements',parent_entitlements,app)
66:(out/'receipt.json').write_text(json.dumps({'channel':a.channel,'identity':identity,'godot':'4.7.2 release template','notarized':a.channel=='direct','game_center':a.channel=='testflight','content_manifest':json.loads((resources/'content-manifest.json').read_text())},indent=2)+'\n')
```

Command (exit 0):

```sh
rg -n 'ad-hoc lobby|Game Center' Distribution/LocalAcceptance-20260907.md
```

```text
18:- The ad-hoc lobby displays its Game Center connection failure and Retry Sign In action. Successful authenticated matching requires the signed test setup.
```

Command (exit 0):

```sh
rg --files -- 'Sources/App/GameCenterManager.swift'
```

```text
Sources/App/GameCenterManager.swift
```

Command (exit 0):

```sh
rg --files -- 'Scripts/package-release.py'
```

```text
Scripts/package-release.py
```

</details>

## Attractiveness / Sexiness

Five selected. Moving treads, explosion flipbooks and engine audio are already implemented.

### ATTR-1. Build coherent cliff faces from contiguous rock terrain

**Location:** [GodotGame/battlefield_models.gd:126](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield_models.gd:126)

**Finding:** Rock terrain is rendered as repeated groups of three low boulders, including the ridge on Canyon Pass.

**Proof:**

```gdscript
	for i in 3:
		var node=part(armor(Vector3(0.80,0.65,0.73),0.20,(seed+i)%4),STONE,2)
		node.position=Vector3(sin(seed+i*3.1)*0.22,0.25-i*0.04,cos(seed+i*2.7)*0.22)
		node.rotation.y=seed+i*2.4;node.scale=Vector3.ONE*(1.0-i*0.19);root.add_child(node)
	return root
```

**Do:** Add chunked cliff meshes and top/side material treatment (new) in `GodotGame/grid_world.gd` for contiguous impassable rock regions, keeping isolated boulders as accents. Reuse the existing terrain and fog boundaries, preserve crossings and collision semantics, and compare an unchanged-camera scene against the user's angled RTS reference for cliff height, silhouette and readable passes.

**Why:** Coherent landforms create the sense of a sloped, dimensional battlefield that repeated small rocks cannot. This is the largest environmental step toward the visual reference.

**Effort:** L · **Impact:** L

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'func rock|cliff|ridge|"rock"|heightmap' GodotGame/battlefield_models.gd GodotGame/grid_world.gd
```

```text
GodotGame/battlefield_models.gd:124:func rock(seed: int) -> Node3D:
GodotGame/grid_world.gd:6:	var kinds=["groundA","groundB","groundC","road","bridge","water","rock","wall","forest","mud","barricade"]
GodotGame/grid_world.gd:30:			"rock":node=owner.models.rock(i)
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/battlefield_models.gd'
```

```text
GodotGame/battlefield_models.gd
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/grid_world.gd'
```

```text
GodotGame/grid_world.gd
```

</details>

### ATTR-2. Give cannon fire visible recoil and recovery

**Location:** [GodotGame/tools/author_models.gd:19](/Users/welshofer/Developer/Incursion2/GodotGame/tools/author_models.gd:19)

**Finding:** Static mesh baking exempts tread shoes but merges barrel parts into the turret assembly; firing currently triggers effects without a separately moving gun.

**Proof:**

```gdscript
			for part in assembly.get_children():
				if not part is MeshInstance3D or str(part.name).begins_with("shoe_"):continue
				var spec=part.material_override.get_meta("material_spec")
				var key=JSON.stringify(spec)
				if not groups.has(key):
```

**Do:** Preserve a named recoil assembly (new) while baking in `GodotGame/tools/author_models.gd`, and animate a short rearward barrel stroke with damped recovery in `GodotGame/battlefield.gd` when an authoritative shot starts. Keep the bulk armor meshes batched, scale the motion by class, and verify it does not retrigger on snapshot gaps or pause recovery.

**Why:** Mechanical recoil makes slow tank fire feel heavy and helps the new particles belong to the vehicle, matching the weight suggested by the splash art.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'shoe_|recoil|barrel|kickback' GodotGame/tools/author_models.gd GodotGame/battlefield.gd GodotGame/battlefield_models.gd
```

```text
GodotGame/battlefield.gd:365:			for j in 52:shoes.append(hull.get_node("shoe_%d"%j))
GodotGame/tools/author_models.gd:20:				if not part is MeshInstance3D or str(part.name).begins_with("shoe_"):continue
GodotGame/tools/author_models.gd:33:				if part is MeshInstance3D and str(part.name).begins_with("shoe_"):
GodotGame/battlefield_models.gd:80:			shoe.name="shoe_%d"%(tread+(26 if side>0 else 0))
GodotGame/battlefield_models.gd:119:		var barrel=round_part(turret,spec[0],spec[1],Vector3(0,0.72,spec[2]),STEEL);barrel.rotation.x=PI/2
GodotGame/battlefield_models.gd:238:		var barrel=round_part(turret,0.064,0.84,Vector3(0,0.89,-0.61),STEEL);barrel.rotation.x=PI/2
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/tools/author_models.gd'
```

```text
GodotGame/tools/author_models.gd
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/battlefield.gd'
```

```text
GodotGame/battlefield.gd
```

</details>

### ATTR-3. Replace block barricades with readable cover assets

**Location:** [GodotGame/grid_world.gd:33](/Users/welshofer/Developer/Incursion2/GodotGame/grid_world.gd:33)

**Finding:** Barricades in the authored-grid maps remain plain box meshes despite the updated tank and terrain art.

**Proof:**

```gdscript
			"barricade":
				node=owner.box(Vector3(0.95,0.30,0.85),Color(0.44,0.40,0.28));node.position.y=0.15
		if node!=null:
			node.position+=Vector3(i%64+0.5,0,-(i/64+0.5));node.name="terrain-%d"%i
			parent.add_child(node);owner.props[i]=node;node.hide()
```

**Do:** Replace the box barricade path in `GodotGame/grid_world.gd` with authored concrete or sandbag cover modules and limited variants (new). Give their visible shape a consistent relationship to their existing collision/cover behavior, connect adjacent pieces cleanly, and review at normal battle zoom against the reference's readable walls and fortifications.

**Why:** Cover should look intentional and immediately communicate where a tank can fight from.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'barricade|sandbag|concrete|cover_module' GodotGame/grid_world.gd GodotGame/battlefield_models.gd
```

```text
GodotGame/grid_world.gd:6:	var kinds=["groundA","groundB","groundC","road","bridge","water","rock","wall","forest","mud","barricade"]
GodotGame/grid_world.gd:33:			"barricade":
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/grid_world.gd'
```

```text
GodotGame/grid_world.gd
```

</details>

### ATTR-4. Give tank armor authored surface detail

**Location:** [GodotGame/terrain.gdshader:71](/Users/welshofer/Developer/Incursion2/GodotGame/terrain.gdshader:71)

**Finding:** Tank metal receives generic triplanar detail and a computed roughness variation. The new geometry does not yet have authored armor wear, panels or localized material response.

**Proof:**

```glsl
        vec3 detail=surface(object_position.zy*1.3,surface_kind)*weights.x
                   +surface(object_position.xz*1.3,surface_kind)*weights.y
                   +surface(object_position.xy*1.3,surface_kind)*weights.z;
        albedo*=detail*(surface_kind==3 ? 2.8 : 1.6);
        roughness=clamp(rough+dot(detail,vec3(0.333))*0.2,0.25,1.0);
```

**Do:** Add authored armor surface maps and restrained wear/decal variants (new) to the material path in `GodotGame/terrain.gdshader` and `GodotGame/battlefield_models.gd`. Preserve player identification and class silhouettes, emphasize panel seams, rubber/steel separation and localized roughness, and assess the result at normal zoom under the existing lighting before increasing texture budgets.

**Why:** The splash art's appeal comes partly from material depth and purposeful detail. This builds on the new class models instead of discarding them.

**Effort:** L · **Impact:** L

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'triplanar|object_position|roughness=|normal|decal|wear|armor_texture|damage_texture' GodotGame/terrain.gdshader GodotGame/battlefield_models.gd
```

```text
GodotGame/battlefield_models.gd:18:	tool.set_normal((c-a).cross(b-a).normalized())
GodotGame/battlefield_models.gd:149:		var axis=Vector3(cos(azimuth+0.8),rng.randf_range(-0.6,0.6),sin(azimuth+0.8)).normalized()*rng.randf_range(0.12,0.22)
GodotGame/terrain.gdshader:10:uniform sampler2D terrain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
GodotGame/terrain.gdshader:15:varying vec3 object_position;
GodotGame/terrain.gdshader:16:varying vec3 object_normal;
GodotGame/terrain.gdshader:31:    object_position=VERTEX;
GodotGame/terrain.gdshader:32:    object_normal=NORMAL;
GodotGame/terrain.gdshader:40:    float roughness=rough;
GodotGame/terrain.gdshader:57:        vec3 n=mix(texture(terrain_normal,soil_uv).rgb,texture(terrain_normal,detail_uv).rgb,road);
GodotGame/terrain.gdshader:58:        n=mix(n,texture(terrain_normal,grass_uv).rgb,grass);
GodotGame/terrain.gdshader:59:        n=mix(n,texture(terrain_normal,shore_uv).rgb,shore*0.8)*2.0-1.0;
GodotGame/terrain.gdshader:61:        NORMAL=normalize((VIEW_MATRIX*vec4(n.x,n.z,n.y,0.0)).xyz);
GodotGame/terrain.gdshader:64:        roughness=mix(r,texture(terrain_roughness,shore_uv).r,shore);
GodotGame/terrain.gdshader:69:        vec3 weights=pow(abs(object_normal),vec3(4.0));
GodotGame/terrain.gdshader:71:        vec3 detail=surface(object_position.zy*1.3,surface_kind)*weights.x
GodotGame/terrain.gdshader:72:                   +surface(object_position.xz*1.3,surface_kind)*weights.y
GodotGame/terrain.gdshader:73:                   +surface(object_position.xy*1.3,surface_kind)*weights.z;
GodotGame/terrain.gdshader:75:        roughness=clamp(rough+dot(detail,vec3(0.333))*0.2,0.25,1.0);
GodotGame/terrain.gdshader:81:        roughness=0.3;
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/terrain.gdshader'
```

```text
GodotGame/terrain.gdshader
```

Command (exit 0):

```sh
rg --files -- 'GodotGame/battlefield_models.gd'
```

```text
GodotGame/battlefield_models.gd
```

</details>

### ATTR-5. Show the actual 3D tanks in class selection

**Location:** [Sources/App/TankArenaLobbyView.swift:108](/Users/welshofer/Developer/Incursion2/Sources/App/TankArenaLobbyView.swift:108)

**Finding:** The lobby still displays portraits composed from the older 2D hull/turret sprites, while the active battlefield uses the newly authored 3D models.

**Proof:**

```swift
                Image(nsImage: TankArenaArt.tankImage(tankClass))
                    .resizable().scaledToFit().frame(height: 104).frame(maxWidth: .infinity)
                    .rotationEffect(.degrees(-22))
                    .accessibilityHidden(true)
```

**Do:** Replace the portrait source in `Sources/App/TankArenaLobbyView.swift` with exported preview renders of the actual battlefield class models (new), using a consistent angle, scale, light and background. Keep previews pre-rendered and cached, and regenerate them alongside model changes so class selection matches what arrives on the battlefield.

**Why:** A consistent lobby-to-match presentation makes the artwork feel like one product and lets players recognize their chosen tank.

**Effort:** M · **Impact:** M

**Verified:**

<details>
<summary>Anti-existence, supporting evidence and existing-file checks</summary>

Command (exit 0):

```sh
rg -n 'tankImage|preview|portrait' Sources/App/TankArenaLobbyView.swift Sources/Renderer/TankArenaArt.swift
```

```text
Sources/App/TankArenaLobbyView.swift:108:                Image(nsImage: TankArenaArt.tankImage(tankClass))
Sources/Renderer/TankArenaArt.swift:125:    static func tankImage(_ tankClass: TankClass) -> NSImage {
Sources/Renderer/TankArenaArt.swift:126:        let key = "portrait-\(tankClass.rawValue)"
```

Command (exit 0):

```sh
rg -n 'load\(.*models|assets/models|func tank' GodotGame/battlefield_models.gd
```

```text
198:func tank(player: int, tank_class: String) -> Node3D:
199:	var scene=load("res://assets/models/%s.scn"%tank_class) as PackedScene
```

Command (exit 0):

```sh
rg --files -- 'Sources/App/TankArenaLobbyView.swift'
```

```text
Sources/App/TankArenaLobbyView.swift
```

</details>

## Dropped during verification

- **PERF — Cache the minimap image** — Already implemented: terrain/fog changes gate the expensive minimap image update.
- **PERF — Cache tread-node lookups** — Already implemented: shoe references are collected at tank creation and reused during animation.
- **PERF — Pool transient effects** — Already implemented: fireball, audio and ground-mark pools are bounded.
- **FUNC — Restore mine placement** — Already implemented in the live input path and included in local packaged acceptance.
- **FUNC — Make blind fire damage hidden targets** — Already implemented with dedicated tank, pillbox and range regression tests.
- **FUNC — Add a rematch action** — Already implemented in post-match UI and match identity tests.
- **STAB — Fix shell ricochets through buildings** — Already covered by the solid-cover consumption path and a specific regression test.
- **STAB — Stop tanks passing through one another** — Already implemented and covered for stationary, head-on, glancing and destroyed bodies.
- **STAB — Restore class-specific reload bar updates** — Already wired to authoritative progress and verified in the packaged-app record.
- **REL — Add retries for reliable lobby controls** — Already implemented with same-packet retry and supersession/cancellation tests; terminal result delivery is a distinct remaining issue.
- **REL — Add a native-helper heartbeat** — Already implemented with bounded startup and heartbeat failure handling; a remote-host stall is a different boundary.
- **REL — Prevent solo catch-up after pause** — Already implemented by clearing accumulated time while paused; a dedicated clock test exists.
- **SEC — Authenticate the local renderer** — Already implemented with a per-launch token and version-checked hello.
- **SEC — Bound decompressed network payloads** — Already implemented with input limits, bounded filter chunks and a decoded-size ceiling.
- **SEC — Pin and checksum Godot downloads** — Already implemented for both the editor and export-template installers; the initial checksum search pattern missed the editor's shasum invocation.
- **SEC — Authorize host-only snapshot messages** — Already implemented with host sender checks; pre-decode resource budgeting remains a separate issue.
- **SEC — Remove hidden enemies and private reloads from client views** — Already implemented through filtered player snapshots and redacted hidden-source damage events.
- **SEC — Add hardened runtime and nested signature verification to distribution** — Already present in the release packager for distribution channels; local ad-hoc packages intentionally do not claim distribution readiness.
- **USE — Provide keyboard remapping** — Already implemented, persisted and resettable in the battlefield settings.
- **USE — Offer artillery preview and cancel** — Already implemented. The retained stability item corrects its projection plane rather than adding the flow again.
- **USE — Expose HUD scaling** — Already implemented with a saved scale and scrollable settings, plus local acceptance evidence.
- **ATTR — Animate moving treads and ground tracks** — Already implemented; the remaining gun-recoil recommendation concerns another moving assembly.
- **ATTR — Add textured explosion particles** — Already implemented with a flipbook atlas and particle pools.
- **ATTR — Add engine rumble and distant engines** — Already implemented with movement/load response and coarse directional hidden-engine audio.

<details>
<summary>Complete verification commands and stdout for dropped candidates</summary>

**PERF — Cache the minimap image**

Command (exit 0):

```sh
rg -n 'map_base|map_terrain|map_fog|map_rebuilds' GodotGame/hud.gd
```

```text
15:var map_base: Image
16:var map_terrain: Array=[]
17:var map_fog=PackedByteArray()
19:var map_rebuilds=0
163:	if map_base==null or map_terrain!=terrain or map_fog!=fog:
164:		map_terrain=terrain.duplicate();map_fog=fog.duplicate();map_rebuilds+=1
165:		map_base=Image.create(64,64,false,Image.FORMAT_RGB8);map_base.fill(Color(0.01,0.02,0.03))
170:			map_base.set_pixel(i%64,63-i/64,color*(0.4 if fog[i]>0 else 1.0))
171:		if map.texture==null:map.texture=ImageTexture.create_from_image(map_base)
172:		else:map.texture.update(map_base)
```

**PERF — Cache tread-node lookups**

Command (exit 0):

```sh
rg -n 'shoes.append|model.shoes' GodotGame/battlefield.gd
```

```text
224:				var shoe=model.shoes[j]
365:			for j in 52:shoes.append(hull.get_node("shoe_%d"%j))
```

**PERF — Pool transient effects**

Command (exit 0):

```sh
rg -n 'range\(16\)|range\(24\)|range\(128\)|in 16|in 24|in 128|POOL|pool' GodotGame/effects.gd GodotGame/ground_effects.gd
```

```text
GodotGame/effects.gd:27: # A fixed pool represents coarse compass sectors, not hidden tank positions.
GodotGame/effects.gd:36: for i in 16:
GodotGame/effects.gd:40: for i in 16:
GodotGame/effects.gd:44: for i in 24:
GodotGame/ground_effects.gd:2:# Fixed pools cap ground evidence and overdraw regardless of match length.
GodotGame/ground_effects.gd:17:	for i in 128:
```

**FUNC — Restore mine placement**

Command (exit 0):

```sh
rg -n 'Dropping a mine|Drop a mine|mine_pressed|dropMine' Distribution/LocalAcceptance-20260907.md GodotGame/battlefield.gd
```

```text
Distribution/LocalAcceptance-20260907.md:9:- Dropping a mine decreases inventory from three to two and shows the placed mine.
GodotGame/battlefield.gd:46:var mine_pressed=false
GodotGame/battlefield.gd:163:		fire_pressed=false;ability_pressed=false;mine_pressed=false
GodotGame/battlefield.gd:178:	fire_pressed=false;ability_pressed=false;mine_pressed=false
GodotGame/battlefield.gd:295:		ability_pressed=t>3 and t<3.2;mine_pressed=t>3 and t<3.2
GodotGame/battlefield.gd:296:	send({"type":"input","input":{"move":{"x":0,"y":0},"aim":{"x":direction.x,"y":direction.y},"throttle":throttle,"hullTurn":turn,"turretTurn":turret,"firing":firing,"abilityActivated":ability_pressed,"dropMine":mine_pressed,"abilityTarget":requested_target}})
GodotGame/battlefield.gd:297:	fire_pressed=false;ability_pressed=false;mine_pressed=false;requested_target=null
GodotGame/battlefield.gd:312:			inspecting=not inspecting;artillery_aim=false;fire_pressed=false;ability_pressed=false;mine_pressed=false
GodotGame/battlefield.gd:319:		elif hud.bindings.event_is(event,"mine") and not paused and not inspecting:mine_pressed=true
```

**FUNC — Make blind fire damage hidden targets**

Command (exit 0):

```sh
rg -n 'func test(AllClassesDamageHidden|BlindShot|MaximumRange)' Tests/TankArenaBlindFireTests.swift
```

```text
24:    func testAllClassesDamageHiddenTankWithActualRangeAndArmorApplied() throws {
47:    func testBlindShotCanDamageAndCapturePillboxWithoutRevealingIt() throws {
62:    func testMaximumRangePreventsBombardingDistantTargetsForEveryClass() throws {
```

**FUNC — Add a rematch action**

Command (exit 0):

```sh
rg -n 'REMATCH|RematchPackets' Sources/App/TankArenaLobbyView.swift Tests/TankArenaRevivalTests.swift
```

```text
Tests/TankArenaRevivalTests.swift:117:    func testRematchPacketsCarryDistinctMatchIdentifiers() throws {
Sources/App/TankArenaLobbyView.swift:180:                    Button("REMATCH") { lobby.startMatch() }.buttonStyle(ArenaButtonStyle(prominent: true)).disabled(!lobby.canStartMatch)
```

**STAB — Fix shell ricochets through buildings**

Command (exit 0):

```sh
rg -n 'func testSolidCoverConsumes|func testMuzzleCannot|func testUnobstructedRound' Tests/TankArenaShellCoverTests.swift
```

```text
19:    func testSolidCoverConsumesLegacyBouncingShellBeforeItCanHitTankBeyondWall() throws {
41:    func testMuzzleCannotSpawnRoundThroughAdjacentCoverForAnyTankClass() throws {
58:    func testUnobstructedRoundStillDamagesTank() throws {
```

**STAB — Stop tanks passing through one another**

Command (exit 0):

```sh
rg -n 'func test' Tests/TankArenaVehicleCollisionTests.swift
```

```text
31:    func testEveryClassStopsAtAStationaryTankWithoutPushingThroughIt() throws {
47:    func testHeadOnTanksCanReverseAwayAfterContact() throws {
59:    func testGlancingContactSlidesAroundTankButCannotPushIntoTerrain() throws {
74:    func testDestroyedTanksDoNotBlockAndOccupiedSpawnsChooseFreeGround() throws {
```

**STAB — Restore class-specific reload bar updates**

Command (exit 0):

```sh
rg -n 'update_tank_indicator\(state|reloadProgressByPlayerIndex' GodotGame/battlefield.gd GodotGame/hud.gd
```

```text
GodotGame/hud.gd:155:		ready_bar.max_value=1;ready_bar.value=snapshot.reloadProgressByPlayerIndex.get(str(player),1)
GodotGame/battlefield.gd:376:		hud.update_tank_indicator(state,player,frame.reloadProgressByPlayerIndex.get(str(int(state.playerIndex)),0))
GodotGame/battlefield.gd:454:			var expected=float(frame.reloadProgressByPlayerIndex[str(player)])
```

**REL — Add retries for reliable lobby controls**

Command (exit 0):

```sh
rg -n 'func testControlDelivery|func testNewControl' Tests/TankArenaMapAndDeliveryTests.swift
```

```text
73:    func testControlDeliveryRetriesSamePacketAndCanRecoverAfterExhaustion() async throws {
88:    func testNewControlSupersedesStaleRetryAndDisconnectCancels() async throws {
```

**REL — Add a native-helper heartbeat**

Command (exit 0):

```sh
rg -n 'private func checkHeartbeat|lastHeartbeat|12|heartbeatSent' Sources/Godot/GodotMatchBridge.swift
```

```text
61:    private var lastHeartbeat = 0.0
62:    private var heartbeatSent = 0.0
122:                MainActor.assumeIsolated { self?.lastHeartbeat = CACurrentMediaTime() }
224:    private func checkHeartbeat() {
228:        if now - heartbeatSent > 5 { lastHeartbeat = now }
229:        guard now - lastHeartbeat < 12 else {
232:        heartbeatSent = now
259:            lastHeartbeat = CACurrentMediaTime(); heartbeatSent = lastHeartbeat
266:        case "pong": lastHeartbeat = CACurrentMediaTime()
```

**REL — Prevent solo catch-up after pause**

Command (exit 0):

```sh
rg -n 'guard ready|accumulator = 0|func testSimulationClock' Sources/Godot/TankArenaMatchDriver.swift Tests/GodotMatchTests.swift
```

```text
Tests/GodotMatchTests.swift:14:    func testSimulationClockIgnoresRendererFrameRateAndPausesSoloWithoutCatchup() throws {
Sources/Godot/TankArenaMatchDriver.swift:21:    private var accumulator = 0.0
Sources/Godot/TankArenaMatchDriver.swift:92:        guard ready, !finished, !(isSolo && (!focused || paused)) else { accumulator = 0; return }
```

**SEC — Authenticate the local renderer**

Command (exit 0):

```sh
rg -n 'private let token|greeting.type|command.type == "hello"' Sources/Godot/GodotMatchBridge.swift
```

```text
51:    private let token = UUID().uuidString
200:                          greeting.type == "hello", greeting.version == 1, greeting.token == token,
255:            guard command.type == "hello", command.token == token, command.version == 1 else {
```

**SEC — Bound decompressed network payloads**

Command (exit 0):

```sh
rg -n 'maxSerializedMessageBytes|maxCompressedPayloadBytes|maxDecodedPayloadBytes|bufferCapacity' Sources/Game/TankArenaNetworkMessages.swift
```

```text
74:    private static let maxSerializedMessageBytes = 300_000
75:    private static let maxCompressedPayloadBytes = 280_000
76:    private static let maxDecodedPayloadBytes = 1_200_000
82:        guard binaryData.count <= maxDecodedPayloadBytes else { return nil }
85:        guard compressed.count <= maxCompressedPayloadBytes else { return nil }
97:        guard data.count <= maxSerializedMessageBytes else { return nil }
107:        guard compressedPayload.count <= maxCompressedPayloadBytes else { return nil }
112:            let filter = try OutputFilter(.decompress, using: .lz4, bufferCapacity: 32_768) { chunk in
114:                guard chunk.count <= maxDecodedPayloadBytes - finalData.count else {
```

**SEC — Pin and checksum Godot downloads**

Command (exit 0):

```sh
rg -n 'incursion_digest|incursion_expected|shasum|incursion_version' Scripts/install-godot.sh Scripts/install-godot-templates.sh
```

```text
Scripts/install-godot.sh:6:incursion_version=4.7.2
Scripts/install-godot.sh:7:incursion_digest=c58a24e31d720be9d62f60cb5627c4e695fb72f21b0cfe1bc9ccaa9a3b3ba63e
Scripts/install-godot.sh:12:  "https://github.com/godotengine/godot-builds/releases/download/${incursion_version}-stable/Godot_v${incursion_version}-stable_macos.universal.zip"
Scripts/install-godot.sh:13:printf '%s  %s\n' "$incursion_digest" "$incursion_temp/godot.zip" | shasum -a 256 -c -
Scripts/install-godot-templates.sh:7:  incursion_version="$("$incursion_template" --version)"
Scripts/install-godot-templates.sh:8:  [[ "$incursion_version" == 4.7.2.stable* ]] || { echo 'Unexpected export-template version; reinstall the pinned template.' >&2; exit 1; }
Scripts/install-godot-templates.sh:9:  echo "$incursion_version"
Scripts/install-godot-templates.sh:15:incursion_expected='f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011'
Scripts/install-godot-templates.sh:16:[[ "$(shasum -a 256 "$incursion_archive" | cut -d ' ' -f 1)" == "$incursion_expected" ]] || { echo 'Export-template checksum mismatch.' >&2; exit 1; }
```

**SEC — Authorize host-only snapshot messages**

Command (exit 0):

```sh
rg -n 'guard senderIsHost|message.playerIndex == senderPlayerIndex|isConnectedPlayer' Sources/Game/TankArenaNetworkSession.swift
```

```text
308:        guard isConnectedPlayer(gamePlayerID) else { return }
313:        guard isConnectedPlayer(gamePlayerID) else { return }
332:            guard message.playerIndex == senderPlayerIndex else { return }
348:            guard senderIsHost else { return }
375:            guard senderIsHost else { return }
397:            guard senderIsHost else { return }
429:            guard senderIsHost else { return }
449:            guard senderIsHost else { return }
478:    private func isConnectedPlayer(_ gamePlayerID: String) -> Bool {
```

**SEC — Remove hidden enemies and private reloads from client views**

Command (exit 0):

```sh
rg -n 'view.tanks =|view.projectiles =|view.damageEvents =|view.reloadProgressByPlayerIndex =|view.randomState =|view.stateChecksum =' Sources/Game/TankArenaSimulation.swift
```

```text
227:        view.tanks = view.tanks.filter { $0.playerIndex == playerIndex || enemies.contains($0.playerIndex) }
228:        view.projectiles = view.projectiles.filter { sees($0.position) }
239:        view.damageEvents = view.damageEvents.filter { $0.targetPlayerIndex == playerIndex }.map {
244:        view.reloadProgressByPlayerIndex = view.reloadProgressByPlayerIndex.filter { $0.key == playerIndex }
247:        view.randomState = 0
248:        view.stateChecksum = 0
```

**SEC — Add hardened runtime and nested signature verification to distribution**

Command (exit 0):

```sh
rg -n 'options.*runtime|codesign|notarytool|stapler' Scripts/package-release.py
```

```text
36:if a.channel!='local':options+=['--timestamp','--options','runtime']
54:run('codesign',*options,'--entitlements',helper_entitlements,helper)
55:run('codesign',*options,'--entitlements',parent_entitlements,app)
56:run('codesign','--verify','--deep','--strict','--verbose=2',app)
59:    result=run('xcrun','notarytool','submit',submission,'--keychain-profile',a.notary_profile,'--wait','--output-format','json',capture_output=True,text=True)
62:    run('xcrun','stapler','staple',app);run('xcrun','stapler','validate',app);run('spctl','--assess','--type','execute','--verbose=2',app)
```

**USE — Provide keyboard remapping**

Command (exit 0):

```sh
rg -n 'func rebind|func save|func load_settings|Reset Controls' GodotGame/input_bindings.gd GodotGame/hud.gd
```

```text
GodotGame/hud.gd:137:func save_settings():
GodotGame/input_bindings.gd:7:func load_settings(settings: ConfigFile):
GodotGame/input_bindings.gd:23:func rebind(action: String, key: int) -> String:
GodotGame/input_bindings.gd:31:func save(settings: ConfigFile):
```

**USE — Offer artillery preview and cancel**

Command (exit 0):

```sh
rg -n 'CLICK TO CONFIRM|ESC CANCEL|artillery_aim=false|func confirm_artillery' GodotGame/battlefield.gd
```

```text
21:var artillery_aim=false
308:			if artillery_aim:artillery_aim=false
312:			inspecting=not inspecting;artillery_aim=false;fire_pressed=false;ability_pressed=false;mine_pressed=false
327:		elif event.button_index==MOUSE_BUTTON_RIGHT:artillery_aim=false
331:func confirm_artillery():
336:			requested_target={"x":aim.x,"y":-aim.z};ability_pressed=true;artillery_aim=false;suppress_fire=true;fire_pressed=false
520:			text="ARTILLERY · CLICK TO CONFIRM · ESC CANCEL" if distance<=artillery_range else "ARTILLERY · OUT OF RANGE (%.0f TILES)"%artillery_range
```

**USE — Expose HUD scaling**

Command (exit 0):

```sh
rg -n 'hud_scale|HUD scale 1.5' GodotGame/hud.gd Distribution/LocalAcceptance-20260907.md
```

```text
Distribution/LocalAcceptance-20260907.md:14:- HUD scale 1.5 enlarges text and bars without changing battlefield framing. The settings card scrolls; the two status bars retain matching lengths and left edges. Scale was restored to 1.0.
GodotGame/hud.gd:62:	ui_scale=clampf(float(settings.get_value("game","hud_scale",1.0)),0.75,1.5)
GodotGame/hud.gd:140:	settings.set_value("game","engine_volume",engine_volume);settings.set_value("game","hud_scale",ui_scale);bindings.save(settings)
```

**ATTR — Animate moving treads and ground tracks**

Command (exit 0):

```sh
rg -n 'model.shoes|left_phase|right_phase|ground_fx.advance' GodotGame/battlefield.gd
```

```text
205:		ground_fx.advance(delta,mask,hud.reduced)
224:				var shoe=model.shoes[j]
```

**ATTR — Add textured explosion particles**

Command (exit 0):

```sh
rg -n 'flipbook|explosion.*png|hframes|vframes|AnimatedSprite3D' GodotGame/effects.gd
```

```text
33: var atlas=preload("res://assets/impact-flipbook-v2.png")
41:  var fireball=AnimatedSprite3D.new();fireball.sprite_frames=frames;fireball.billboard=BaseMaterial3D.BILLBOARD_ENABLED;fireball.pixel_size=3.0/cell.x;fireball.shaded=false;fireball.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(fireball);fireball.hide();fireball.animation_finished.connect(func():fireball.hide());fireballs.append(fireball)
```

**ATTR — Add engine rumble and distant engines**

Command (exit 0):

```sh
rg -n 'func update_engine|func update_distant_engines|diesel|tracks_loop' GodotGame/effects.gd
```

```text
22: var rumble=load("res://assets/audio/diesel-loop.wav").duplicate()
67:func update_engine(tank: Dictionary, delta: float, active: bool):
86:func update_distant_engines(contacts: Array, listener: Vector3, delta: float, active: bool):
```

</details>

## Deferred

- **PERF — Reuse A* scratch arrays** — Real allocation opportunity, but existing path caching and short routes make its benefit uncertain; profile before ranking it above active rendering/snapshot work.
- **FUNC — Integrate an in-app battlefield editor** — Deferred until the existing legacy editor's map format is reconciled with the active authored-grid maps; it is a separate substantial product feature.

<details>
<summary>Deferred-candidate source checks</summary>

**Reuse A* scratch arrays**

Command (exit 0):

```sh
rg -n 'var gCost|var cameFrom|var closed' Sources/Game/TankArenaPathfinding.swift
```

```text
83:        var gCost = Array(repeating: Float.infinity, count: totalNodeCount)
84:        var cameFrom = Array(repeating: -1, count: totalNodeCount)
85:        var closed = Array(repeating: false, count: totalNodeCount)
```

**Integrate an in-app battlefield editor**

Command (exit 0):

```sh
rg --files Sources/Editor
```

```text
Sources/Editor/RTSMapDocument.swift
Sources/Editor/RTSMap.swift
Sources/Editor/EditorState.swift
Sources/Editor/UTType+RTSMap.swift
```

</details>

## First move

**REL-1 — Deliver the final match result reliably on every tick.**

The current driver can stop on an odd winning tick without broadcasting the result, and the usual even-tick path relies on an unreliable update. Fixing terminal delivery and its completion ordering gives both friends a dependable result/rematch transition and makes the signed two-Mac acceptance run meaningful. It is a bounded change with clear parity, loss and duplicate-delivery checks, and it protects the central promise of playing a complete match together.


## Burn-down — 20260907

Execution started from `6ee4a17782c5fae99164232f04d309ad8e291d26`; source tree clean, only this new audit was untracked. Integration branch: `codex/burndown/20260907`. Target: private `welshofer/Incursion2`, default branch `codex/incursion-2`. Incursion 1 remains excluded.

### Verification commands

Run from each assigned checkout, with its own `DerivedData`:

```sh
xcodegen generate
GODOT_EXECUTABLE=/Users/welshofer/Developer/Incursion2/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug -sdk macosx -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
GODOT_EXECUTABLE=/Users/welshofer/Developer/Incursion2/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug -sdk macosx -derivedDataPath DerivedData -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
/Users/welshofer/Developer/Incursion2/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot --headless --path GodotGame --script tests/runtime_tests.gd
```

Lint: N/A — no linter or lint target is configured in the project or CI. Build/compiler and Godot parse/runtime validation remain required. Additional targeted tests and packaging checks will be recorded with their actual results.

### Routing and isolation

The root orchestrator uses its inherited session model (exact model ID unavailable in metadata). Frontier bounded workers request `gpt-6-astra`; mechanical/feature workers may request `gpt-5.6-sol` as appropriate. Review uses a model distinct from recorded executor models where available. Three worker slots maximum; all writes occur in distinct git worktrees under ignored `Benchmarks/.verification/worktrees/`, and the integration checkout is this repository. All commands specify the assigned absolute workdir. Shared Godot executable is read-only.

Initial wave: REL-1 (network/driver), STAB-4 (pathfinding/simulation), ATTR-1 (cliff geometry). The root handles STAB-2 (release versioning) in parallel. Subsequent items that share those source or test sets wait until integration. The first integrated product change will be REL-1.

### Item status

| ID | Item | Status | Evidence / commit |
|---|---|---|---|
| PERF-1 | Measure a normal long match at real display sizes | shipped; local matrix verified; external measurement partial | b970e41 + 86a340f; all four 600-second samples passed at exact 1080p/6K sizes; [results](Benchmarks/Results/BurnDownLongMatch-20260908.md) |
| PERF-2 | Reuse common snapshot work across recipients | shipped; reviewed | dac3d89; 86 worker tests, recipient baseline preserved; CPU observation only |
| PERF-3 | Reuse visibility across unchanged simulation ticks | shipped; reviewed | 12e3830; cached/reference visibility equivalence, 98 combined native tests |
| PERF-4 | Keep lobby key art out of repeated image construction | shipped; reviewed; visually inspected | c7ad22e; cached resource; actual lobby resize and rules/class updates retain artwork crop |
| FUNC-1 | Complete the first signed two-Mac friends match | blocked externally | User: second Mac/account not ready; finish available work |
| FUNC-2 | Let the host choose longer battle rules | shipped; reviewed | 88441b1; exact 10/720 and 50/1800 rules; readiness, wire, HUD and 630-second simulation checks |
| FUNC-3 | Teach bots to contest pillboxes and hold ground | shipped; reviewed | 97ada09; real capture, hold, departure, wounded retreat and fog memory checks; root focused reconciliation |
| FUNC-4 | Add class-ability practice to training | shipped; reviewed; automated flow verified | 48dcc3f; real class effects/cooldown and artillery practice; 119 combined native tests |
| STAB-1 | Project artillery onto the ground under the cursor | shipped; reviewed; visually inspected | 3de0dda; 324 camera cases / 648 range probes plus live Metal ground preview centered under cursor |
| STAB-2 | Make release version numbers follow build settings | shipped; reviewed | 88e6b18; version fixture tests and actual Debug bundle values |
| STAB-3 | Classify visible armor impacts without private damage events | shipped; reviewed | 70f6232; public visibility-filtered material tag; real shot privacy tests and distinct effect/audio routing |
| STAB-4 | Make bot paths respect the tank's hull clearance | shipped; reviewed | 09d5557; all classes navigate two tight bends |
| REL-1 | Deliver the final match result reliably on every tick | shipped; reviewed | 5c789fc; parity, delivery/ACK failure, duplicate and deadline coverage |
| REL-2 | Detect a stalled remote host independently of the renderer | shipped; reviewed | 49bfd6c; advancing host tick watchdog, input generation reset; Godot stall checks |
| REL-3 | Reject stale matchmaking results after cancel and retry | shipped; reviewed | 1c112ee; stale success/failure callbacks rejected by attempt identity |
| REL-4 | Include all active native code in release freshness checks | shipped; reviewed | 5bd4727 + 4b5b6c7; active native / import / UID changes reject stale apps |
| REL-5 | Keep failed settings saves visible until resolved | shipped; reviewed | 99ada06; persistent save error and retry; Godot real write-failure checks |
| SEC-1 | Bound peer traffic before decompression and actor queuing | shipped; reviewed | 8d4e55f; bounded ingress before decompression/actor queue; 103 combined native tests |
| USE-1 | Show the player's remapped controls in the lobby | shipped; reviewed | 580d6a2; saved effective bindings and config digest; 104 worker native tests and Godot control checks |
| USE-2 | Show weapons as unavailable while the tank is destroyed | shipped; reviewed | eae01e6; actual HUD death/respawn/first-live controls; native and Godot regression checks |
| USE-3 | Give training directions a visible compass reference | shipped; reviewed; visually inspected | 83fb74b; actual Camera3D compass projection, public six-tile training lane; live training screenshot inspected |
| USE-4 | Distinguish local test builds from Game Center friends builds | shipped; reviewed | 0ffb287; actual entitlement/channel capability; five Python package tests |
| ATTR-1 | Build coherent cliff faces from contiguous rock terrain | shipped; reviewed; visually inspected | 9cdd1f3 + 24f1d50; cliff/runtime checks, Metal renders at spans 48 and 26 |
| ATTR-2 | Give cannon fire visible recoil and recovery | shipped; reviewed; visually inspected | 7e05603; all three class recoil tests, Metal rest/recoil/settled renders |
| ATTR-3 | Replace block barricades with readable cover assets | shipped; reviewed; visually inspected | 4f92b60; chunked beveled concrete cover; Metal normal/close renders |
| ATTR-4 | Give tank armor authored surface detail | shipped; reviewed; visually inspected | 87e39cf; one 1254 px atlas; topology/team/recoil checks and Metal spans 36/18/6 |
| ATTR-5 | Show the actual 3D tanks in class selection | shipped; reviewed; visually inspected | 025ddd3 + bdf6dff; cached actual 3D class renders, regeneration manifest and package/cache tests |

External acceptance dependencies: a second Mac/account, signed TestFlight installation, mainstream-Mac/energy/display-presentation measurements remain unverified. The user confirmed the second Mac/account is not ready and instructed us to finish available work. No blocked dependency is treated as passed.

### Wave 1 — delivery, navigation, cliffs and release metadata

Integrated REL-1 first (`5c789fc`), then STAB-2 (`88e6b18`), ATTR-1 (`9cdd1f3`) and STAB-4 (`09d5557`). Worker model requests were `gpt-6-astra`; executor self-report was inherited/unknown where runtime identity was unavailable. Independent fixed-range reviews requested `gpt-5.6-sol` and approved REL-1/STAB-2 and ATTR-1/STAB-4 separately. Root re-read the driver terminal path, restricted peer sends, continuous swept-circle clearance, exact-endpoint/radius/revision cache, and cliff proxy/chunk lifecycle.

Combined Xcode build/test: **83 tests, 0 failures**, `Benchmarks/.verification/burndown-wave-1-tests.log`, exit 0. Godot runtime: `{"failures":[],"runtime_checks_passed":true}`. Cliff checks: Canyon 502 cells / 16 chunks / 32 surfaces; Training 252 / 12 / 24, failures empty. Python release metadata: 2 tests, OK. Lint N/A (unconfigured). `git diff --check` passed.

Visual gate initially rejected the shared stone atlas's bright speckle. ATTR-1 follow-up `24f1d50` uses a dedicated matte world-space cliff shader with low-frequency strata. Real Metal PNGs were rendered and inspected at identical span 48 and closer span 26. Continuous raised ridges and crossings are readable; this is a terrain geometry/material improvement, not a claim that all art now matches the reference. Local screenshots: `Benchmarks/.verification/worktrees/attr-1/Benchmarks/.verification/cliffs-before-material.png`, `cliffs-after.png`, `cliffs-after-close.png`. Initial relative-script-path render failed; corrected absolute-path render succeeded. Earlier headless screenshot attempts did not produce images and are not visual evidence.

Final combined native rerun after cliff material integration: **83 tests, 0 failures**, `Benchmarks/.verification/burndown-wave-1-final-tests.log`, exit 0. Root inspected `GodotGame/cliff.gdshader:14–38`, `cliff_geometry.gd:30–61`; independent follow-up review approved. Source proof for STAB-4: `TankArenaPathfinding.swift:121` checks swept hull clearance on each A* edge; smoothing and waypoint advancement use the same rule; runtime clearance is the larger of class hull and physics radius. Source proof for REL-1: `TankArenaMatchDriver.swift:125–143` routes any winning tick through terminal delivery before completion; `TankArenaNetworkSession.swift:177–196` sends each player's restricted result separately.

### Packaging and subsequent independent work

REL-4 root implementation `5bd4727` adds shared `Scripts/content_manifest.py`, called by both the build manifest writer and packaging's pre-staging validator. The independent reviewer requested inclusion of Godot `.import` and `.uid` sidecars; `4b5b6c7` added them and stale-app mutations for each. Re-review approved. Four Python tests pass, covering native UI, fog code, resources, project settings, sidecars, missing manifest, version increments, and documentation/cache exclusions. Rules compatibility remains separately defined. Root re-read `content_manifest.py:23–48` and packaging's `validate_content(root, source)` call.

PERF-2 integrated `dac3d89`; independent review approved. Worker full suite: **86 tests, 0 failures**, Godot runtime green. Four recipients across eight ticks retain baseline encoded-view SHA256 `14fa70d2a2976f598d291d18493dc7d21c93c0810bf4957f49d0cc98d3e1d82c`. 8,000 render views build shared state once and invoke zero diagnostic hashes. Single Debug process-CPU samples: 1.640956 s before, 1.605836 s after. This small single-sample difference is not an established speedup. Allocations were not measured. Root re-read `TankArenaSimulation.swift:200–291` and mutation-boundary invalidations.

PERF-4 `c7ad22e` and REL-3 `1c112ee` were implemented inline while independent workers handled host stalls and cover art. Native combined run for these inline changes: **85 tests, 0 failures**, `Benchmarks/.verification/burndown-rel-3-tests.log`; Godot runtime and cliff checks passed. Their review is in progress. A REL-1 retry test intermittently failed under concurrent build load because it assumed a scheduled retry ran within 10 ms; the pending correction waits for the retry callback with a bounded timeout while keeping retry-count and cancellation assertions.

### Waves 2–4 — host recovery, input, rendering and privacy

Fixed-range independent reviews requested `gpt-5.6-sol` and approved all deltas through `580d6a2`; implementer requests were `gpt-6-astra`, with exact runtime model identity inherited/unknown where not inspectable. Root re-read post-change source for every integrated item. Wave 2 combined native build/test: **92 tests, 0 failures** (`burndown-wave-2-tests.log`). Wave 3: **98 tests, 0 failures** (`burndown-wave-3-tests.log`). Wave 4, through SEC-1: **103 tests, 0 failures**, 36.829 seconds (`burndown-wave-4-tests.log`, xcresult `Test-Incursion2-2026.09.08_00-14-25--0700.xcresult`). ATTR-2 and USE-1 await the next combined-tree run. No lint is configured.

The prior REL-1 retry test race was corrected in `7bf06ec`: it now waits for the actual retry callback with a one-second bound, retaining delivery-count and cancellation assertions. No delivery timeout was relaxed. Godot runtime, cliff, cover, host-stall, artillery-projection and settings-save suites passed on their respective integrated trees. Python distribution fixtures: five passed. Final all-suite verification remains required after pending integrations.

Post-change proof: `TankArenaMatchDriver.updateRemoteHostState` tracks only progressing authoritative snapshots; `GodotMatchBridge` carries the input generation and separate host status. `TankArenaLobbyState` consumes only its current matchmaking attempt. `TankArenaBuildCapability` verifies the executable's actual Game Center entitlement as well as distribution metadata. `hud.save_settings` preserves a dedicated retry notice independently of connection status. `TankArenaIngress` rejects malformed or excessive peer traffic before decompression or main-actor queuing, caps pending count/bytes, and invalidates stale match generations. Stress tests submit 40,000 malformed packets with zero queued decode and 10,000 concurrent packets with eight streaming reservations plus room for control ACKs.

PERF-3 inputs cover alive positions, terrain revision and smoke/radar geometry; ghost ages still update each tick. Cached and reference snapshots match. A single small Debug fixture measured stationary visibility work at 0 vs 240 recomputations, CPU 0.001284 vs 0.083068 seconds; moving work remained 240 vs 240 and 0.081512 vs 0.081817 seconds. These are fixture observations, not whole-game speedup claims.

STAB-1 uses an explicit ground plane for artillery, preserving cannon height. Godot checks used the real Camera3D projection for 324 configurations and 648 range probes. Manual Metal cursor alignment remains pending. ATTR-3 Metal renders at normal and close zoom showed continuous, beveled concrete cover within its original footprint. ATTR-2 actual Metal rest/recoil frames showed barrel travel; rest and settled frames have identical image digests. Source: `battlefield.recoil_shot_started` and `advance_recoil`, separate baked `turret/recoil` hierarchy. Pause, visibility gaps and host stalls reset continuity.

USE-1 post-change proof: `TankArenaControlPreferences.load` validates the exported config SHA256 and effective key titles. `TankArenaLobbyView` refreshes on appearance, phase and app activation. `input_bindings.publish_presentation` derives titles from the actual input bindings; atomic config/sidecar writes propagate failure into REL-5's persistent retry notice. Remap, saved reload, activation, reset, stale export and retry tests passed. Root and independent reviewer inspected these paths.

PERF-1 is not yet a measured long-match result. The harness keeps normal fog and AI, records viewport/span and workload identity, and explicitly distinguishes render submission cadence from display presentation. Unsupported GPU timer values, energy and verified presentation remain unavailable rather than zero. A second Mac/account is still not ready per the user's latest reply; FUNC-1 remains blocked externally without repeated requests.

### Waves 5–7 — objective tactics, strategic rounds and final product integration

FUNC-3's worker exhausted three cycles with one unchanged failure: the bot moved only 0.643 tiles after its capture hold. Root instrumented the actual state machine and found a patrol point only 0.08 tiles beyond its arrival radius, causing two slow pivots for negligible travel. One focused reconciliation selects a useful patrol destination more than six tiles away after the hold and resolves newly selected waypoints before path caching. The original >1-tile departure assertion was retained. All **102 worker-tree tests passed** (`/tmp/func-3-reconciliation.log`); the corrected change became `97ada09` and received independent approval. No debug instrumentation was committed.

FUNC-2 carries both a named preset and exact numeric rules in compatibility, clears ready acknowledgments when changed, and drives native simulation and Godot HUD from the agreed rules. The strategic preset is 50 kills / 30 minutes. Its deterministic normal workload advances 18,900 ticks (630 seconds) without artificial invulnerability or early match completion. Worker actual Metal smoke showed FIRST TO 50 and 29:57; this short run was functional evidence, not a performance comparison.

Root combined verification: **107 tests, 0 failures** through objective/controls/recoil (`burndown-wave-5-tests.log`); **111 tests, 0 failures** through strategic rules and destroyed-weapon UI (`burndown-use-2-tests.log`); **115 tests, 0 failures** through impact materials, armor and direction cues (`burndown-wave-6-tests.log`). Final product tree through `48dcc3f`: **119 tests, 0 failures**, 54.457 seconds (`burndown-final-tests.log`, xcresult `Test-Incursion2-2026.09.08_00-36-50--0700.xcresult`). All **15 Godot checks passed**: runtime, ability training, artillery projection, armor, battle rules, benchmark configuration, cliffs, control preferences, cover, direction cues, host stalls, impact materials, life state, recoil and settings save. **Five Python distribution tests passed**. `git diff --check` passed; lint remains N/A.

Independent fixed-range review approved FUNC-2, FUNC-3, USE-2, USE-3, STAB-3 and ATTR-4. Integrated STAB-3/ATTR-4 patch IDs match the approved worker commits. Requested reviewer was `gpt-5.6-sol`; workers requested `gpt-6-astra`, actual runtime identity remained inherited/unknown where not inspectable. Final ATTR-5/FUNC-4 review is pending at this record boundary.

STAB-3 source proof: `TankArenaSimulation.updateProjectiles` sets armor for tank contact and masonry for terrain/pillbox contact; `TankArenaImpactState.material` is optional and contains no identity, health or damage. Existing recipient visibility filtering still controls delivery. `battlefield` now consumes that tag, while `effects.blast` uses existing bounded pools for steel/sparks versus stone/dust. Tests fire actual rounds at visible and hidden targets and prove private damage events are unnecessary for public visible feedback.

USE-2 proof: `frame_logic.is_alive` requires positive health and no pending respawn; main/tank cannon bars, gun/equipment labels and `update_targeting` use that state. Dead frames hide the reticle/preview and clear queued actions; first live state restores the controls. USE-3 proof: `direction_cues.update_camera` projects real world north/east and the fixed public range start plus six tiles. No hidden enemy data enters this path. Gold lane and compass were inspected in the actual training battlefield. The native lobby was resized from approximately 1326 to 1113 logical pixels wide and changed class/rules; crop and image presentation stayed stable. Entering training hid the native window, and closing the battlefield returned one lobby window.

STAB-1's live Metal preview was inspected centered under the pointer at the gold lane endpoint. A CUA Escape key injection did not visibly change the older training screen; right-click cancellation worked. Do not treat that injection attempt as successful manual Escape verification; the dedicated real Godot event/confirmation tests passed. Final release UI validation follows packaging.

ATTR-4's unchanged generated atlas SHA256 is `78509b05efd14f59d937f74802a0d6de52ce18853b461f0fa29e4e406415a364`, 1254×1254, 2,760,867-byte source / 1,053,036-byte GPU-compressed mipmapped import. Full image-generation prompt and provenance are committed beside the asset. Root compared actual Metal before/after images at spans 18 and 36 and inspected span 6 detail. Authored panel coordinates stay attached during turret/recoil movement; broad team paint and clean accents remain. A material-group regression found during implementation was corrected before commit, with authored-versus-baked triangle counts now tested. ATTR-5 exports the actual three class models with one angle/light/span and stores only three cached transparent PNGs (186,492 bytes total); source/PNG hashes detect stale previews.

FUNC-4 source proof: Swift observes the selected class's owned effect and actual cooldown; only completion flags serialize. Authenticated training-only preview/cancel messages are accepted only when live, focused, unpaused and in the current input generation. Artillery confirmation additionally requires an actual owned strike and cooldown; cooldown completion requires real recovery. Normal matches cannot progress training. Native tests exercise all three abilities and invalid/no-event cases; Godot tests exercise preview/cancel/click behavior and completion beyond the original six lessons.

Current local measurement hardware was verified: M5 Max, 18 CPU / 40 GPU cores, 128 GB; main Pro Display XDR is 6016×3384. Noninteractive `powermetrics` access returned `sudo: a password is required`; energy remains unavailable. No credentials or broader access were requested. Second Mac/account remains unavailable per user. Long normal/effects runs on this Mac are next; no new performance result is claimed yet.

### Reviewed release package — 2026-09-08

Final independent review approved FUNC-4. ATTR-5 initially received a P2 because its generated-preview manifest omitted the armor atlas `.import` sidecar. Follow-up `bdf6dff` adds that input and an explicit required-key assertion; a mipmap-only mutation is rejected. Real Metal regeneration produced byte-identical PNGs. Re-review approved. Root inspected the actual native lobby with all three new 3D portraits. The generated Xcode project and run record also received independent approval. There are no unresolved code-review requests.

After the follow-up, the full combined native suite passed again: **119 tests, 0 failures** (`burndown-reviewed-tests.log`, xcresult `Test-Incursion2-2026.09.08_00-42-46--0700.xcresult`). Release build passed (`burndown-reviewed-release-build.log`). Local packaging passed (`burndown-package.log`), including deep/strict signature verification and version/content freshness checks. Package: `Distribution/builds/burndown-20260908/Incursion2.app` and `Incursion2.zip`. Version **0.1.0 (1)**; content hash `7a64e6b9f68ad8e59ec8755f4572c4357755bc1fd08f898c2a08baa349b055fd`; rules hash `42305621bab64c6102a3334926dcfb7c034be8cabc8980d46b82c697f85b8eb3`. This is an ad-hoc local/solo test package using the Godot 4.7.2 release template, not a signed friends/TestFlight release, and is not notarized.

The available-device long-match matrix is running against that immutable package: one ten-minute normal/effects pair at 1920×1080 and one at 6016×3384 fullscreen, each after 30 seconds warmup, with the same 36-tile camera width, map/seed, strategic rules and trace policy. This is one local pair per resolution, not the repeated statistical comparison recommended by the protocol. Record all four outcomes and limits before claiming a result. No builds or asset renders overlap the samples. The main Pro Display XDR physical dimensions were verified with system information. Mainstream-Mac, power and verified scanout measurements remain unavailable.

### CI reconciliation — 2026-09-08

The branch CI run passed all checks, while PR run `34200971962` failed only `testControlDeliveryRetriesSamePacketAndCanRecoverAfterExhaustion`: its fixed 30 ms sleep resumed before main-actor retry tasks, leaving one attempt instead of three. Root replaced that timing assumption with an XCTest expectation for the actual `start` packet `.failed` transition, bounded at two seconds. Exact retry-count, exhausted-state, recovery and completion assertions remain unchanged. No production timing changed. Independent read-only diagnosis agreed; exact-patch review follows this commit. Full native verification passed again: **119 tests, 0 failures**, 55.042 seconds (`burndown-ci-reconciliation-tests.log`, xcresult `Test-Incursion2-2026.09.08_00-55-46--0700.xcresult`). `git diff --check` passed.

The GPU aggregate helper's limitation text now directs readers to each run's tracing policy: historical clean samples and the new overlapping ten-second traces must not be conflated. This changes reporting text only. The first 1080p normal sample completed before reconciliation; no tests/builds overlapped it, and the immutable release app is unchanged.

### GPU aggregation reconciliation — 2026-09-08

The completed effects trace exposed a measurement bug in the pre-existing aggregate helper: Instruments gave auxiliary blit submissions separate frame-number IDs. Treating every ID as a rendered frame produced an implausible 0.016 ms median across 1,199 groups. Raw traces and the original aggregate log are retained. Root now classifies render-containing groups using actual Vertex/Fragment channels or Render Command labels, unions all activity inside each group, and trims its first/last groups. Auxiliary-only groups remain separately counted; a second all-process union includes auxiliary, unassigned and boundary activity without double-counting temporal overlap. Its observed interval span is explicit. These are Instruments groups, not presented frames.

Independent read-only method review agreed and required coverage of auxiliary overlap, missing IDs and boundary trimming. Three focused Python fixtures pass (`gpu-aggregation-tests.log`, 0.000 seconds), including those cases and absent render measurements; `git diff --check` passes. Reprocessing the already-exported XML takes under 0.2 seconds per run and does not rerun the game. The corrected 1080p render-group medians are 2.0983 ms normal / 2.1652 ms effects; all-process active unions are 1,259.7256 / 1,311.0240 ms over approximately 9,985.7 / 9,985.8 ms observed spans. Exact-patch review follows this commit. No runtime code, package or workload changed. No native/Godot builds or asset renders overlap the benchmark samples; these small reporting-only checks ran while the 6K sample was active.

CI reconciliation `833eb1c` received exact-patch approval, and both remote build/test runs passed: branch `34201974895` (3m29s), PR `34201979253` (6m7s), plus the security check.

### Available-work completion — 2026-09-08

**25 items are implemented and verified; PERF-1 is implemented with the available-device matrix verified but external measurements incomplete; FUNC-1 is blocked externally.** No surviving implementation item is silently pending. The user confirmed that the second Mac/account is not ready and asked us to finish available work. Original Dropped/Deferred entries remain excluded. Incursion 1 was not modified.

All four long-match samples completed: normal and sustained effects at 1920 × 1080 window and 6016 × 3384 fullscreen, 30-second warmup plus 600-second sample each, exact 36-tile camera width and the same immutable release package. Median render intervals were 16.67–16.68 ms; whole-run p99 never exceeded 20.13 ms. End native ticks were 18,894–18,900. Corrected GPU render-group medians were 2.0983 / 2.1652 ms at 1080p and 6.5422 / 6.6102 ms at 6K. These are one local normal/effects pair per resolution and render submissions, not before/after speedup or verified display presentation. Live AI outcomes can differ between runs. Final 6K GPU data covers an observed 8.97-second span versus about 9.99 seconds for the other traces; this is recorded explicitly, not treated as zero activity outside that span. Actual packaged screenshots from every sample were inspected.

[Full results and sanitized evidence](Benchmarks/Results/BurnDownLongMatch-20260908.md), [reproduction matrix](Benchmarks/LongMatchMatrix.md), and [local acceptance](Distribution/LocalAcceptance-20260908.md) retain the exact configuration, CPU/GPU statistics, minute buckets, memory summaries, fingerprints and limits. Raw traces remain local because they contain process/environment details. PERF-1 still lacks mainstream-Mac, energy, verified scanout and repeated statistical comparison. FUNC-1 still lacks signed two-Mac Game Center match/rematch/disconnect and TestFlight installation. Manual Escape/complete ability-lesson and subjective audio acceptance remain unverified; the automated behavior checks are green.

Independent exact-patch review approved GPU reconciliation `86a340f`, including three regression fixtures and the corrected method. Both remote build/test runs for that commit passed (`34203232588`, 4m36s; `34203239726`, 5m29s), plus the security check. Final evidence-only changes receive the same review gate before merge. Root re-read the source changes and verified the post-change proof recorded for every item. Totals: **119 native tests, 15 Godot suites, five package fixtures and three GPU-analysis fixtures passed**. Build, package freshness, version and deep/strict signing checks passed; no linter is configured.

Publication target: private [PR #1](https://github.com/welshofer/Incursion2/pull/1), `codex/burndown/20260907` into `codex/incursion-2`. The PR remains draft until the completed report is reviewed and final remote checks are green. No backend or App Store deployment, TestFlight upload or notarization was performed. The local solo package is available at `Distribution/builds/burndown-20260908/Incursion2.app` and `Incursion2.zip`; it intentionally disables Game Center.

### Published outcome — 2026-09-08

Private [PR #1](https://github.com/welshofer/Incursion2/pull/1) was **merged** into `codex/incursion-2` at **2026-09-08 08:39:25 UTC**, merge commit `f604222fa7535e02da985026d9fdd5ea89e3daff`. The merge tree exactly matches reviewed/tested head `1e05c84cbcc78d645d726dc225cef27b734e6f7b` (empty tree diff). Final pre-merge branch CI `34205144203` passed in 4m51s; PR CI `34205149394` passed in 4m21s; the security check passed. The exact final evidence range `86a340f..1e05c84` received independent approval after its statistics were matched against all four raw captures. Root re-read the published evidence and updated the main local checkout by fast-forward.

**Shipped: 25 completed items plus PERF-1's implementation and local measurements, with its external validation still partial. Blocked: FUNC-1's signed two-Mac acceptance.** There are no uncommitted product changes or unresolved review requests. The local solo Release package and four completed benchmark runs are linked above. This final follow-up records publication only; it changes no runtime content, tests, assets or package fingerprints. No external deployment, TestFlight/App Store upload or notarization was performed. Incursion 1 remains unchanged.
