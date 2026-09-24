# Lift-Up Plan: Incursion 2

> Historical audit at baseline `8f2757a`. Later implementation outcomes
> supersede these proposed actions. See the [first-cycle outcome](implementation-status.md#historical-first-cycle-status--7-september-2026)
> and [current implementation and acceptance status](implementation-status.md).
> Item IDs refer to this file only; the other audit cycle reuses them.

> Platform: macOS — Swift 6 / SwiftUI lobby and authoritative Swift simulation, Godot Forward+ over Metal for the active battlefield; minimum macOS 15.
> Surveyed: 2026-09-07
> Baseline: codex/incursion-2@8f2757a (`8f2757ad4ff934f118379b146d104324d614b92e`) — clean tree at preflight; fetched origin, up to date with origin/codex/incursion-2 (0 ahead, 0 behind); final HEAD drift check unchanged. This report is the only audit artifact added afterward.
> Scope: Full Incursion 2 repository at /Users/welshofer/Developer/Incursion2. Incursion 1 is excluded and preserved.
> Coverage: Partial — surveyed the active app, simulation, Game Center transport, Swift/Godot bridge, renderer, shaders, audio, packaging, CI, tests and benchmark records. Sampled the legacy editor and reference renderers; did not audit every legacy editor flow or binary art asset. No new live two-player session, subjective listening test or controlled GPU benchmark was performed during this audit.
> Attractiveness anchor: Your Incursion splash artwork and supplied classic isometric strategy-game references, adapted to the current 3D battlefield and fixed oblique camera.

The game has a working foundation, but the largest remaining gaps are dependable distribution, a verified friends-match flow, and authored battlefield assets that approach the splash art. Another engine change is not justified by this audit: measure the actual playable scene first, then direct the art effort toward tank silhouettes, terrain and structures.

The pinned baseline already includes tank-to-tank collision, blind-fire damage and a **22-tile cannon range limit**. That range is a gameplay tuning value, not a claim of metre-for-metre military simulation. Local verification passed **61 tests with zero failures** and a Release build; these implementation changes were committed and pushed before this plan. Evidence: [Benchmarks/.logs/tank-collision-blind-fire-final-tests.log:1053](/Users/welshofer/Developer/Incursion2/Benchmarks/.logs/tank-collision-blind-fire-final-tests.log:1053) and [Benchmarks/.logs/tank-collision-blind-fire-release.log:735](/Users/welshofer/Developer/Incursion2/Benchmarks/.logs/tank-collision-blind-fire-release.log:735). Live Game Center acceptance and the latest full window return cycle remain pending.

**Selected:** 34 items — Performance 5, Functionality 5, Stability 5, Reliability 5, Security 4, Usability 5, Attractiveness / Sexiness 5. Each section is ranked within its lens; ranking across lenses starts with the single First move at the end. Effort: S under a day, M roughly 1–5 days, L more than a week or coordination across machines/people. Impact: S local, M meaningful, L a substantial product or release improvement.

All verification commands below ran from this repository root. Their stdout is preserved verbatim; an empty result is marked explicitly. Evidence sections can be expanded without interrupting the action list. Performance savings are hypotheses unless a cited measurement says otherwise. Visual proposals are design judgments grounded in the current construction and your reference art. **This artifact is a plan; none of its findings were implemented during the audit.**

## Performance

### PERF-1. Benchmark the actual playable art and effects

**Location:** [GodotGame/battlefield.gd:181](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:181)

**Do:** Add a deterministic playable stress route (new) with fixed camera span, physical viewport, tanks and effects. Record frame-time percentiles, GPU time, CPU and energy (new measurements), including a mainstream Apple Silicon Mac; keep the existing render-update counter clearly separate from displayed frame pacing.

**Why:** The current counter cannot prove presentation smoothness. Earlier engine comparisons used a separate fixture, and the latest live observation was only 60 render updates/s at 6016×3260, documented in Benchmarks/Results/PlayableValidation.md. Measure this asset set before spending another round of work on speculative engine or camera changes.

**Effort:** M · **Impact:** L

**Proof:**

```text
	hud.diagnostics.text="RENDER UPDATES %d/s · TICK %d · %d×%d · WIDTH %.0f\nPOINTER %.0f, %.0f · WORLD %.2f, %.2f"%[Engine.get_frames_per_second(),frame.tick,get_viewport().size.x,get_viewport().size.y,span,pointer.x,pointer.y,aim.x,-aim.z]
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'frame_time|gpu_time|percentile|RENDER UPDATES|xctrace' GodotGame/battlefield.gd Benchmarks/scripts/sample_playable.py Benchmarks/scripts/run_benchmark.py
```

```text
Benchmarks/scripts/run_benchmark.py:47:   trace=subprocess.Popen(['xcrun','xctrace','record','--template','Game Performance','--attach',str(proc.pid),'--time-limit','10s','--output',str(out/'gpu.trace'),'--no-prompt'],env=env,stdout=open(out/'trace.log','w'),stderr=subprocess.STDOUT)
GodotGame/battlefield.gd:181:	hud.diagnostics.text="RENDER UPDATES %d/s · TICK %d · %d×%d · WIDTH %.0f\nPOINTER %.0f, %.0f · WORLD %.2f, %.2f"%[Engine.get_frames_per_second(),frame.tick,get_viewport().size.x,get_viewport().size.y,span,pointer.x,pointer.y,aim.x,-aim.z]
```

```text
$ rg -n -e '\b(func\s+_process\b|_process\s*\(|struct\s+_process\b)' GodotGame/battlefield.gd
```

```text
139:func _process(delta):
```

```text
$ rg --files --hidden Benchmarks/Results | rg -e '^Benchmarks/Results/PlayableValidation\.md$'
```

```text
Benchmarks/Results/PlayableValidation.md
```

```text
$ rg -n -e '6016|3260|60 render|fixture|sample_playable|not.*compar|already.running' Benchmarks/Results/PlayableValidation.md Benchmarks/scripts/sample_playable.py Benchmarks/scripts/run_benchmark.py
```

```text
Benchmarks/scripts/sample_playable.py:1:"""Sample an already-running playable match without controlling its windows.
Benchmarks/scripts/run_benchmark.py:10:env.update(INC2_BENCH_FIXTURE=str(root/'Benchmarks/Godot/fixture'),INC2_BENCH_OUTPUT=str(out),INC2_BENCH_SECONDS=str(a.seconds),INC2_BENCH_WIDTH=str(a.width),INC2_BENCH_HEIGHT=str(a.height),INC2_BENCH_MESH_MODE=a.mesh,INC2_BENCH_PARTICLES='0' if a.no_effects else '1',INC2_BENCH_BACKGROUND='1' if a.background else '0')
Benchmarks/scripts/run_benchmark.py:13:fixture_path=root/'Benchmarks/Godot/fixture/scene.json'
Benchmarks/scripts/run_benchmark.py:15: fixture=json.loads(fixture_path.read_text())
Benchmarks/scripts/run_benchmark.py:16: assert fixture.get('mesh_mode', 'original')==a.mesh, 'Run RealityKit in the requested mesh mode first.'
Benchmarks/scripts/run_benchmark.py:64:fixture=json.loads(fixture_path.read_text());counts=collections.Counter(n['mesh'] for n in fixture['nodes'] if 'mesh' in n)
Benchmarks/scripts/run_benchmark.py:66:metadata['fixture_sha256']=hashlib.sha256(fixture_path.read_bytes()).hexdigest()
Benchmarks/scripts/run_benchmark.py:68:metadata['scene_triangles']=sum(counts[i]*sum(len(part['indices'])//3 for part in mesh['parts']) for i,mesh in enumerate(fixture['meshes']))
Benchmarks/Results/PlayableValidation.md:12:| Foreground | 6016 × 3260 | 2.9% | 14.6% | 7.53 |
Benchmarks/Results/PlayableValidation.md:13:| Minimized | Previously 6016 × 3260 | 0.7% | 0.0% | No Godot GPU intervals recorded |
Benchmarks/Results/PlayableValidation.md:21:Foreground checks showed 60 rendering updates/s. The 2560 × 1600 presentation
Benchmarks/Results/PlayableValidation.md:37:`scripts/sample_playable.py` samples an already-running match without operating
Benchmarks/Results/PlayableValidation.md:51:1600, remapped them to **3552,1553** at 6016 × 3260, then returned exactly to
Benchmarks/Results/PlayableValidation.md:72:The live 6016 x 3260 viewport showed 60 render updates/s at the unchanged horizontal
```

</details>

The existing comparative harness already records GPU traces; its fixture is under `Benchmarks/Godot`, while this recommendation covers the current `GodotGame` asset/effect set and repeatable gameplay load. Preserve the camera framing and viewport when comparing.

### PERF-2. Redraw the tactical map only when its inputs change

**Location:** [GodotGame/hud.gd:112](/Users/welshofer/Developer/Incursion2/GodotGame/hud.gd:112)

**Do:** In update_frame, add cached terrain/fog imagery and explicit invalidation (new), then update moving markers separately. Skip hidden-map image work and rebuild once when it becomes visible; verify fog changes still invalidate the image.

**Why:** The current path allocates an image and walks the 64×64 board during snapshot updates even when the map is hidden. This is a bounded, measurable CPU/allocation improvement rather than a claimed GPU fix.

**Effort:** M · **Impact:** M

**Proof:**

```text
	map.visible=show_map
	if terrain.size()!=4096 or fog.size()!=4096:return
	var image=Image.create(64,64,false,Image.FORMAT_RGB8);image.fill(Color(0.01,0.02,0.03))
	for i in 4096:
		if fog[i]==255:continue
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'if .*show_map|dirty|cached_map|map.texture.update|Image.create' GodotGame/hud.gd GodotGame/battlefield.gd
```

```text
GodotGame/hud.gd:76:			elif setting[2]=="map": show_map=value
GodotGame/hud.gd:114:	var image=Image.create(64,64,false,Image.FORMAT_RGB8);image.fill(Color(0.01,0.02,0.03))
GodotGame/hud.gd:124:	else:map.texture.update(image)
GodotGame/battlefield.gd:66:	fog_texture=ImageTexture.create_from_image(Image.create_from_data(64,64,false,Image.FORMAT_R8,mask))
GodotGame/battlefield.gd:248:		elif event.physical_keycode==KEY_TAB:hud.show_map=not hud.show_map
GodotGame/battlefield.gd:266:		if mask.size()==4096:fog_texture.update(Image.create_from_data(64,64,false,Image.FORMAT_R8,mask))
```

```text
$ rg -n -e '\b(func\s+update_frame\b|update_frame\s*\(|struct\s+update_frame\b)' GodotGame/hud.gd
```

```text
95:func update_frame(snapshot: Dictionary, player: int, terrain: Array, fog: PackedByteArray):
```

</details>

### PERF-3. Cache tread node references during tank creation

**Location:** [GodotGame/battlefield.gd:166](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:166)

**Do:** Cache each tank's tread node references (new) in consume when the model is created, and use them in _process. Preserve the existing per-track motion and class transforms; compare CPU time before and after.

**Why:** Each visible tank performs 52 string-based node lookups on every render update. At four visible tanks and 60 updates/s that is 12,480 potential lookups/s, calculated from the loop, not a measured bottleneck.

**Effort:** S · **Impact:** S

**Proof:**

```text
			for j in 52:
				var side=-1.0 if j<26 else 1.0
				var travel=model.left if side<0 else model.right
				var a=((j%26)/26.0+travel/2.8)*TAU
				var shoe=hull.get_node("shoe_%d"%j)
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'get_node\("shoe_|tread_nodes|shoe_nodes' GodotGame/battlefield.gd GodotGame/battlefield_models.gd
```

```text
GodotGame/battlefield.gd:170:				var shoe=hull.get_node("shoe_%d"%j)
```

```text
$ rg -n -e '\b(func\s+consume\b|consume\s*\(|struct\s+consume\b)' GodotGame/battlefield.gd
```

```text
121:		if message is Dictionary and message.get("type")=="frame" and int(message.get("version",0))==1:consume(message)
257:func consume(message: Dictionary):
```

```text
$ rg -n -e '\b(func\s+_process\b|_process\s*\(|struct\s+_process\b)' GodotGame/battlefield.gd
```

```text
139:func _process(delta):
```

</details>

### PERF-4. Apply scenery visibility changes incrementally

**Location:** [GodotGame/battlefield.gd:267](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:267)

**Do:** In consume, track changed fog/terrain cells (new) and update only affected scenery visibility. Retain a full refresh for the first frame and recovery snapshots; use the existing remembered-terrain semantics.

**Why:** Every delivered snapshot currently reassigns visibility across all static props. Stationary combat should not repeatedly traverse the full scenery collection when fog and terrain are unchanged.

**Effort:** M · **Impact:** M

**Proof:**

```text
	for index in assets.props:
		assets.props[index].visible=mask[index]<255 and terrain[index]==assets.original_terrain[index]
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'for index in assets.props|dirty_props|changed_props|mask_changed' GodotGame/battlefield.gd GodotGame/scene_assets.gd
```

```text
GodotGame/battlefield.gd:267:	for index in assets.props:
```

```text
$ rg -n -e '\b(func\s+consume\b|consume\s*\(|struct\s+consume\b)' GodotGame/battlefield.gd
```

```text
121:		if message is Dictionary and message.get("type")=="frame" and int(message.get("version",0))==1:consume(message)
257:func consume(message: Dictionary):
```

</details>

### PERF-5. Stop constructing scenery that is immediately discarded

**Location:** [GodotGame/scene_assets.gd:93](/Users/welshofer/Developer/Incursion2/GodotGame/scene_assets.gd:93)

**Do:** Refactor load_world to instantiate the final terrain and tank representations directly. Add a prepared runtime scene resource (new) or filter replaced fixture branches before allocation, while retaining the terrain-placement agreement check.

**Why:** The loader first builds imported props and tank templates, then frees them after constructing their replacements. Removing that duplicated startup work should shorten deployment and reduce peak allocations; measure the result.

**Effort:** M · **Impact:** M

**Proof:**

```text
			var old=props[index];replacement.transform=old.transform
			old.get_parent().add_child(replacement);old.queue_free()
			replacement.name="terrain-%d"%index;replacement.hide();props[index]=replacement
	for template in templates.values():template.queue_free()
	templates.clear()
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'queue_free|templates|skip_prototype|precompiled|PackedScene' GodotGame/scene_assets.gd GodotGame/battlefield_models.gd
```

```text
GodotGame/scene_assets.gd:4:var templates: Dictionary = {}
GodotGame/scene_assets.gd:82:			templates[str(i%4+1)+tank_class]=node
GodotGame/scene_assets.gd:94:			old.get_parent().add_child(replacement);old.queue_free()
GodotGame/scene_assets.gd:96:	for template in templates.values():template.queue_free()
GodotGame/scene_assets.gd:97:	templates.clear()
```

```text
$ rg -n -e '\b(func\s+load_world\b|load_world\s*\(|struct\s+load_world\b)' GodotGame/scene_assets.gd
```

```text
36:func load_world(parent: Node3D, fog: ImageTexture):
```

</details>

## Functionality

### FUNC-1. Prove a complete friends match on two signed Macs

**Location:** [Tests/GodotMatchTests.swift:42](/Users/welshofer/Developer/Incursion2/Tests/GodotMatchTests.swift:42)

**Do:** Add a two-installation acceptance scenario (new) covering invitation, readiness, deployment, damage, capture, disconnect and rematch. Run it with independently signed builds and two Game Center accounts, and record the observed outcomes (new evidence).

**Why:** The existing bundled-renderer test exercises solo mode. Game Center implementation exists, but GodotGame/validation.json still lists live two-player acceptance as pending; that is the central gap between a local demo and a game for friends.

**Effort:** L · **Impact:** L

**Proof:**

```text
        let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
            classSelections: [1: .medium], humanPlayerIndices: [1, 2, 3, 4], randomSeed: 9,
            onMatchEnded: { _ in })
        defer { bridge.stop(); try? FileManager.default.removeItem(at: output) }
        try bridge.start(headless: true, testOutput: output.path)
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'mode: \.host|mode: \.client|twoPlayer|two_player|mode: \.solo|live_checks_pending|two-player' Tests/GodotMatchTests.swift Tests GodotGame/validation.json
```

```text
GodotGame/validation.json:32:  "live_checks_pending": [
GodotGame/validation.json:33:    "Live two-player Game Center session",
Tests/GodotMatchTests.swift:16:            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
Tests/GodotMatchTests.swift:42:        let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
Tests/GodotMatchTests.swift:16:            let driver = try TankArenaMatchDriver(mode: .solo, localPlayerIndex: 1,
Tests/GodotMatchTests.swift:42:        let bridge = try GodotMatchBridge(mode: .solo, localPlayerIndex: 1,
Tests/Incursion2PrototypeTests.swift:164:        let session = try Battlefield3DSession(mode: .solo, localPlayerIndex: 1, classSelections: nil, humanPlayerIndices: nil, randomSeed: 1)
```

```text
$ rg -n -e '\b(func\s+testBundledGodotCanDriveRealMatchOverAuthenticatedBridge\b|testBundledGodotCanDriveRealMatchOverAuthenticatedBridge\s*\(|struct\s+testBundledGodotCanDriveRealMatchOverAuthenticatedBridge\b)' Tests/GodotMatchTests.swift
```

```text
40:    func testBundledGodotCanDriveRealMatchOverAuthenticatedBridge() async throws {
```

</details>

### FUNC-2. Preserve earned mine capacity in online snapshots

**Location:** [Sources/Game/TankArenaNetworkSession.swift:627](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaNetworkSession.swift:627)

**Do:** In sanitizeTankStates, replace the hard-coded three-mine ceiling with the authoritative configured carry limit. Add a host/client serialization regression (new) for earning and spending four through six mines. Preserve the configured unlimited-cap convention.

**Why:** The simulation can reward mines up to six, but the network sanitizer clips the displayed inventory back to three. Online players cannot accurately see the equipment they earned.

**Effort:** S · **Impact:** M

**Proof:**

```text
            clean.minesRemaining = max(0, min(3, clean.minesRemaining))
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'mineCarryCap|minesRemaining' Sources/Game/TankArenaNetworkSession.swift Sources/Game/TankArenaConfig.swift Sources/Game/TankArenaSimulation.swift
```

```text
Sources/Game/TankArenaConfig.swift:120:    var mineCarryCap: Int
Sources/Game/TankArenaConfig.swift:126:        mineCarryCap: 6
Sources/Game/TankArenaConfig.swift:366:        if killRewards.mineCarryCap < 0 {
Sources/Game/TankArenaConfig.swift:367:            throw TankArenaConfigError.invalidKillRewardMineCap(killRewards.mineCarryCap)
Sources/Game/TankArenaNetworkSession.swift:627:            clean.minesRemaining = max(0, min(3, clean.minesRemaining))
Sources/Game/TankArenaSimulation.swift:50:    private var killRewardMineCarryCap: Int { config.killRewards.mineCarryCap }
Sources/Game/TankArenaSimulation.swift:452:                minesRemaining: minesPerSpawn,
Sources/Game/TankArenaSimulation.swift:825:            if input.dropMine, tank.minesRemaining > 0, tank.mineCooldownTicksRemaining <= 0 {
Sources/Game/TankArenaSimulation.swift:827:                    tank.minesRemaining -= 1
Sources/Game/TankArenaSimulation.swift:1199:                    let rewardedMines = ownerTank.minesRemaining + killRewardMineBonus
Sources/Game/TankArenaSimulation.swift:1201:                        ownerTank.minesRemaining = min(killRewardMineCarryCap, rewardedMines)
Sources/Game/TankArenaSimulation.swift:1203:                        ownerTank.minesRemaining = rewardedMines
Sources/Game/TankArenaSimulation.swift:1421:        tank.minesRemaining = minesPerSpawn
```

```text
$ rg -n -e '\b(func\s+sanitizeTankStates\b|sanitizeTankStates\s*\(|struct\s+sanitizeTankStates\b)' Sources/Game/TankArenaNetworkSession.swift
```

```text
486:            tanks: sanitizeTankStates(snapshot.tanks),
510:            tanks: sanitizeTankStates(snapshot.tanks),
598:    private func sanitizeTankStates(_ tankStates: [TankArenaTankState]) -> [TankArenaTankState] {
```

</details>

### FUNC-3. Add a low-pressure training range

**Location:** [Sources/App/TankArenaLobbyState.swift:156](/Users/welshofer/Developer/Incursion2/Sources/App/TankArenaLobbyState.swift:156)

**Do:** Add a practice launch mode (new) with stationary targets and guided steps for driving, slow turret traverse, reload, mines, capture and blind fire. Keep its completion separate from competitive results and allow immediate restart.

**Why:** The current solo entry immediately starts the standard battle. A training range lets friends learn the deliberate tank controls and gives development a repeatable place to evaluate handling and sound.

**Effort:** M · **Impact:** L

**Proof:**

```text
        matchLocalPlayerIndex = 1
        clearMatchResults()
        networkSession = nil
        phase = .inMatch
    }
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'training|tutorial|practice|startSoloMatch' Sources/App/TankArenaLobbyState.swift Sources/App/TankArenaLobbyView.swift Sources/Game/TankArenaConfig.swift
```

```text
Sources/App/TankArenaLobbyView.swift:69:                Button { lobby.startSoloMatch() } label: {
Sources/App/TankArenaLobbyView.swift:165:                    Button("PLAY AGAIN") { lobby.startSoloMatch() }.buttonStyle(ArenaButtonStyle(prominent: true))
Sources/App/TankArenaLobbyState.swift:152:    func startSoloMatch() {
```

```text
$ rg -n -e '\b(func\s+startSoloMatch\b|startSoloMatch\s*\(|struct\s+startSoloMatch\b)' Sources/App/TankArenaLobbyState.swift
```

```text
152:    func startSoloMatch() {
```

</details>

### FUNC-4. Turn River Valley into a selectable map system

**Location:** [Sources/Godot/TankArenaMatchDriver.swift:35](/Users/welshofer/Developer/Incursion2/Sources/Godot/TankArenaMatchDriver.swift:35)

**Do:** Introduce a host-selected map descriptor (new), and have the driver construct the selected map instead of always generating River Valley. Add a second authored map (new) with different crossing and cover choices; synchronize its content identity before starting, using the compatibility work in REL-2.

**Why:** The active driver fixes both the 64×64 dimensions and map generator. Larger strategic replay value needs genuinely different routes and objectives, not just a new random seed on this same layout.

**Effort:** L · **Impact:** L

**Proof:**

```text
            simulation = try TankArenaSimulation(config: Incursion2Battlefield.config,
                humanPlayerCount: humans.count, arenaWidthTiles: 64, arenaHeightTiles: 64,
                randomSeed: randomSeed, humanPlayerIndices: humans,
                classSelections: classSelections, battlefield: Incursion2Battlefield.generate())
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'mapID|mapId|mapSelection|battlefield:|arenaWidthTiles:' Sources/Godot/TankArenaMatchDriver.swift Sources/App/TankArenaLobbyState.swift Sources/Game/TankArenaMapGenerator.swift
```

```text
Sources/Godot/TankArenaMatchDriver.swift:36:                humanPlayerCount: humans.count, arenaWidthTiles: 64, arenaHeightTiles: 64,
Sources/Godot/TankArenaMatchDriver.swift:38:                classSelections: classSelections, battlefield: Incursion2Battlefield.generate())
```

```text
$ rg -n -e '^\s*init\(' Sources/Godot/TankArenaMatchDriver.swift
```

```text
26:    init(mode: TankArenaSceneMode, localPlayerIndex: Int, classSelections: [Int: TankClass]?,
```

</details>

### FUNC-5. Let artillery select a ground target

**Location:** [Sources/Game/TankArenaSimulation.swift:865](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaSimulation.swift:865)

**Do:** Extend activateAbility with a validated ground-target input (new) and add a targeting preview/confirm interaction (new). Bound the target to the arena and ability range, while preserving the warning delay and host authority.

**Why:** Artillery currently lands a fixed distance along the turret heading. Choosing a location would make it a deliberate tactical tool and avoid wasting it outside the board near an edge.

**Effort:** M · **Impact:** M

**Proof:**

```text
            let aimDir = directionFromAngle(tank.turretAngle)
            let targetPos = tank.position + aimDir * artilleryTargetDistance
            let strike = TankArenaArtilleryStrikeState(
                id: nextEffectID,
                ownerPlayerIndex: tank.playerIndex,
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'targetPos = tank.position|artilleryTargetDistance|groundTarget|targetPositionInput' Sources/Game/TankArenaSimulation.swift Sources/Game/TankArenaTypes.swift GodotGame/battlefield.gd
```

```text
Sources/Game/TankArenaSimulation.swift:35:    private var artilleryTargetDistance: Double { config.physics.artilleryTargetDistance }
Sources/Game/TankArenaSimulation.swift:866:            let targetPos = tank.position + aimDir * artilleryTargetDistance
```

```text
$ rg -n -e '\b(func\s+activateAbility\b|activateAbility\s*\(|struct\s+activateAbility\b)' Sources/Game/TankArenaSimulation.swift
```

```text
822:                activateAbility(for: &tank, tuning: tuning)
838:    private func activateAbility(for tank: inout TankArenaTankState, tuning: TankClassTuning) {
```

</details>

## Stability

### STAB-1. Avoid phantom firing effects when an enemy reappears

**Location:** [GodotGame/battlefield.gd:278](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:278)

**Do:** In consume, gate inferred firing effects on consecutive visible snapshots, or consume explicit shot events (new). Add a visibility-loss/reappearance regression (new) where an enemy returns already reloading.

**Why:** The retained model can have an old zero reload value while an enemy fires unseen. Reappearing with a positive reload then produces a muzzle flash and shot sound for a shot that did not occur at that moment.

**Effort:** S · **Impact:** M

**Proof:**

```text
		if not first and focused and not paused and state.reloadTicksRemaining>model.state.reloadTicksRemaining:
			var a=state.turretAngle;fx.shot(point(state.position,0.72)+Vector3(-sin(a),0,-cos(a))*1.3)
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'shot_event|shotTick|lastShot|reloadTicksRemaining>model.state' GodotGame/battlefield.gd Sources/Godot/GodotMatchBridge.swift
```

```text
GodotGame/battlefield.gd:278:		if not first and focused and not paused and state.reloadTicksRemaining>model.state.reloadTicksRemaining:
```

```text
$ rg -n -e '\b(func\s+consume\b|consume\s*\(|struct\s+consume\b)' GodotGame/battlefield.gd
```

```text
121:		if message is Dictionary and message.get("type")=="frame" and int(message.get("version",0))==1:consume(message)
257:func consume(message: Dictionary):
```

</details>

### STAB-2. Honor the configured mine lifetime

**Location:** [Sources/Game/TankArenaSimulation.swift:968](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaSimulation.swift:968)

**Do:** Decrement each mine's lifetime in updateMines and remove it at expiry before checking detonation. Add boundary tests (new) for armed and unarmed mines, preserving the configured duration.

**Why:** Mines receive a lifetime when created, but their update loop only decrements arming time. Untriggered mines can therefore outlive the configured limit.

**Effort:** S · **Impact:** M

**Proof:**

```text
        for mine in mines {
            var updatedMine = mine
            if updatedMine.armTicksRemaining > 0 {
                updatedMine.armTicksRemaining -= 1
            }
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'updatedMine.lifeTicksRemaining|mine.lifeTicksRemaining|lifeTicksRemaining: mineLifetimeTicks' Sources/Game/TankArenaSimulation.swift Sources/Game/TankArenaTypes.swift
```

```text
Sources/Game/TankArenaSimulation.swift:955:            lifeTicksRemaining: mineLifetimeTicks
```

```text
$ rg -n -e '\b(func\s+updateMines\b|updateMines\s*\(|struct\s+updateMines\b)' Sources/Game/TankArenaSimulation.swift
```

```text
371:        updateMines()
962:    private func updateMines() {
```

</details>

### STAB-3. Keep death cleanup from resurrecting mines

**Location:** [Sources/Game/TankArenaSimulation.swift:1012](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaSimulation.swift:1012)

**Do:** Make updateMines and applyProjectileDamage share a single removal decision for mines owned by a tank killed during the mine pass. Use a removal set (new) or equivalent end-of-pass filtering, and add a two-mine death regression (new).

**Why:** Damage handling removes the dead owner's mines from the live array, while updateMines later replaces that array with its separately accumulated survivors. A survivor accumulated before the death can be reintroduced.

**Effort:** S · **Impact:** M

**Proof:**

```text
        mines = remaining
    }
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'mines = remaining|mines.removeAll|removedMine|deadMineOwner' Sources/Game/TankArenaSimulation.swift
```

```text
1012:        mines = remaining
1189:        mines.removeAll { $0.ownerPlayerIndex == targetPlayerIndex }
```

```text
$ rg -n -e '\b(func\s+updateMines\b|updateMines\s*\(|struct\s+updateMines\b)' Sources/Game/TankArenaSimulation.swift
```

```text
371:        updateMines()
962:    private func updateMines() {
```

```text
$ rg -n -e '\b(func\s+applyProjectileDamage\b|applyProjectileDamage\s*\(|struct\s+applyProjectileDamage\b)' Sources/Game/TankArenaSimulation.swift
```

```text
916:            applyProjectileDamage(
987:                applyProjectileDamage(
1099:                        applyProjectileDamage(ownerPlayerIndex: projectile.ownerPlayerIndex,
1158:    private func applyProjectileDamage(
1294:            applyProjectileDamage(
```

</details>

### STAB-4. Validate scene fixture arrays before indexing

**Location:** [GodotGame/scene_assets.gd:51](/Users/welshofer/Developer/Incursion2/GodotGame/scene_assets.gd:51)

**Do:** Add fixture validation (new) at the start of load_world for schema, vector lengths, indices, parent references and material references. Return a controlled startup error (new) instead of building a partial world, and exercise malformed fixtures in importer tests (new).

**Why:** The loader indexes vector triplets and referenced arrays directly. An incorrectly exported art fixture can otherwise break deployment with a script error instead of explaining which asset is invalid.

**Effort:** M · **Impact:** M

**Proof:**

```text
			for i in range(0,part.positions.size(),3): vertices.append(Vector3(part.positions[i],part.positions[i+1],part.positions[i+2]))
			for i in range(0,part.normals.size(),3): normals.append(Vector3(part.normals[i],part.normals[i+1],part.normals[i+2]))
			for i in range(0,part.uv.size(),2): uv.append(Vector2(part.uv[i],part.uv[i+1]))
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'validate_fixture|validate_mesh|positions.size\(\)%|positions.size\(\) %|indices.*<|JSON.parse_string' GodotGame/scene_assets.gd Tests/GodotMatchTests.swift
```

```text
GodotGame/scene_assets.gd:39:	var fixture = JSON.parse_string(FileAccess.get_file_as_string("res://assets/battlefield.json"))
```

```text
$ rg -n -e '\b(func\s+load_world\b|load_world\s*\(|struct\s+load_world\b)' GodotGame/scene_assets.gd
```

```text
36:func load_world(parent: Node3D, fog: ImageTexture):
```

</details>

### STAB-5. Validate numeric combat tuning before the first shot

**Location:** [Sources/Game/TankArenaConfig.swift:369](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaConfig.swift:369)

**Do:** Extend validate with finite, positive bounds for shell range, speed, reload and acceleration, plus valid collider sizes. Add invalid-configuration tests (new) including NaN, infinity and extreme finite values; reject them before simulation construction.

**Why:** Configuration validation currently checks class presence, not its numeric tuning or the new optional range. Later calculations turn range into an integer lifetime, so an invalid tuning value can trap or produce unusable combat.

**Effort:** S · **Impact:** M

**Proof:**

```text
        for tankClass in TankClass.allCases where classTuning[tankClass] == nil {
            throw TankArenaConfigError.missingClassTuning(tankClass)
        }
    }
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'maximumShellRangeTiles|reloadSeconds <=|moveSpeedTilesPerSecond <=|func validate|\.isFinite' Sources/Game/TankArenaConfig.swift Sources/Game/TankArenaSimulation.swift
```

```text
Sources/Game/TankArenaConfig.swift:132:    var maximumShellRangeTiles: Double? = nil
Sources/Game/TankArenaConfig.swift:350:    func validate() throws {
Sources/Game/TankArenaSimulation.swift:45:    private var maximumShellRangeTiles: Double { config.physics.maximumShellRangeTiles ?? 22 }
Sources/Game/TankArenaSimulation.swift:351:        guard vector.x.isFinite && vector.y.isFinite else { return .zero }
Sources/Game/TankArenaSimulation.swift:353:        guard lengthSquared.isFinite else { return .zero }
Sources/Game/TankArenaSimulation.swift:1018:        max(1, Int(ceil(maximumShellRangeTiles / max(0.001, velocity.length))) + 2)
Sources/Game/TankArenaSimulation.swift:1077:            let remaining = maximumShellRangeTiles - travelled
Sources/Game/TankArenaSimulation.swift:1095:                            maxRange: maximumShellRangeTiles, physics: config.physics)
Sources/Game/TankArenaSimulation.swift:1126:            distance: projectile.distanceTravelled ?? 0, maxRange: maximumShellRangeTiles, physics: config.physics)
Sources/Game/TankArenaSimulation.swift:1735:        guard value.isFinite else { return 0 }
```

```text
$ rg -n -e '\b(func\s+validate\b|validate\s*\(|struct\s+validate\b)' Sources/Game/TankArenaConfig.swift
```

```text
350:    func validate() throws {
```

</details>

## Reliability

### REL-1. Make a fresh checkout build and test in CI

**Location:** [Scripts/bundle-godot.sh:7](/Users/welshofer/Developer/Incursion2/Scripts/bundle-godot.sh:7)

**Do:** Pin a supported Xcode/SDK and provision a verified Godot runtime in .github/workflows/ci.yml. Resolve the recorded compiler isolation diagnostics in Sources/Editor/RTSMapDocument.swift and Sources/App/TankArenaLobbyState.swift, then make a clean-checkout build, asset import and all tests the release gate (new).

**Why:** Local Debug tests and Release builds pass, but CI run 34154611623 fails on Swift isolation diagnostics. The workflow also does not provision the Godot executable required by the build script. This blocks repeatable builds for other machines.

**Effort:** M · **Impact:** L

**Proof:**

```text
if [[ ! -x "$incursion_godot" ]]; then
    echo "error: Godot 4.7.2 is missing. See GodotGame/README.md or set GODOT_EXECUTABLE."
    exit 1
fi
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e '--version|checksum|sha256|GODOT_EXECUTABLE|missing' Scripts/bundle-godot.sh .github/workflows/ci.yml
```

```text
Scripts/bundle-godot.sh:6:incursion_godot="${GODOT_EXECUTABLE:-$SRCROOT/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot}"
Scripts/bundle-godot.sh:8:    echo "error: Godot 4.7.2 is missing. See GodotGame/README.md or set GODOT_EXECUTABLE."
```

```text
$ rg --files --hidden .github/workflows | rg -e '^\.github/workflows/ci\.yml$'
```

```text
.github/workflows/ci.yml
```

```text
$ rg --files --hidden Sources/Editor | rg -e '^Sources/Editor/RTSMapDocument\.swift$'
```

```text
Sources/Editor/RTSMapDocument.swift
```

```text
$ rg --files --hidden Sources/App | rg -e '^Sources/App/TankArenaLobbyState\.swift$'
```

```text
Sources/App/TankArenaLobbyState.swift
```

```text
$ gh run view 34154611623 --repo welshofer/Incursion2 --log-failed | rg -e 'error:|##\[error\]|Command .*failed'
```

```text
build-and-test	Build	2026-09-07T19:12:35.1295100Z /Users/runner/work/Incursion2/Incursion2/Sources/Editor/RTSMapDocument.swift:66:20: error: call to main actor-isolated instance method 'applyTerrainDiffs' in a synchronous nonisolated context
build-and-test	Build	2026-09-07T19:12:35.1299050Z /Users/runner/work/Incursion2/Incursion2/Sources/Editor/RTSMapDocument.swift:67:20: error: call to main actor-isolated instance method 'registerTerrainUndoRecursive(_:undoManager:)' in a synchronous nonisolated context
build-and-test	Build	2026-09-07T19:12:35.1307680Z /Users/runner/work/Incursion2/Incursion2/Sources/Editor/RTSMapDocument.swift:175:24: error: call to main actor-isolated instance method 'moveObjectLive(id:toCol:row:)' in a synchronous nonisolated context
build-and-test	Build	2026-09-07T19:12:35.1312360Z /Users/runner/work/Incursion2/Incursion2/Sources/Editor/RTSMapDocument.swift:176:20: error: call to main actor-isolated instance method 'registerMoveUndoRecursive(id:fromCol:fromRow:toCol:toRow:undoManager:)' in a synchronous nonisolated context
build-and-test	Build	2026-09-07T19:12:35.1321610Z /Users/runner/work/Incursion2/Incursion2/Sources/Editor/RTSMapDocument.swift:209:37: error: call to main actor-isolated instance method 'removeObjectNoUndo(id:)' in a synchronous nonisolated context
build-and-test	Build	2026-09-07T19:12:35.1328570Z /Users/runner/work/Incursion2/Incursion2/Sources/Editor/RTSMapDocument.swift:210:24: error: call to main actor-isolated instance method 'registerRemoveUndo(_:undoManager:)' in a synchronous nonisolated context
build-and-test	Build	2026-09-07T19:12:35.1343460Z /Users/runner/work/Incursion2/Incursion2/Sources/Editor/RTSMapDocument.swift:219:20: error: call to main actor-isolated instance method 'insertObject' in a synchronous nonisolated context
build-and-test	Build	2026-09-07T19:12:35.1352320Z /Users/runner/work/Incursion2/Incursion2/Sources/Editor/RTSMapDocument.swift:220:20: error: call to main actor-isolated instance method 'registerInsertUndo(_:undoManager:)' in a synchronous nonisolated context
build-and-test	Build	2026-09-07T19:12:35.1411550Z /Users/runner/work/Incursion2/Incursion2/Sources/App/TankArenaLobbyState.swift:179:57: error: non-sendable result type 'GKMatch' cannot be sent from nonisolated context in call to instance method 'findMatch(for:)'
build-and-test	Build	2026-09-07T19:12:35.1602810Z ##[error]Process completed with exit code 65.
```

```text
$ rg -n -e 'runs-on|Xcode|Godot|godot|xcodebuild|xcodegen' .github/workflows/ci.yml
```

```text
11:    runs-on: macos-15
16:      - name: Install XcodeGen
17:        run: brew install xcodegen
20:        run: xcodegen generate
23:        run: xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug -sdk macosx CODE_SIGNING_ALLOWED=NO build
26:        run: xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug -sdk macosx -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO test
```

</details>

The recorded [CI failure](https://github.com/welshofer/Incursion2/actions/runs/34154611623) stops at compiler isolation errors before the Godot bundling step. Missing Godot provisioning is a separate blocker visible in the workflow, not the error reported by that run.

### REL-2. Reject incompatible builds before entering a match

**Location:** [Sources/Game/TankArenaNetworkMessages.swift:48](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaNetworkMessages.swift:48)

**Do:** Add build, rules and map-content compatibility fields (new) to TankArenaStartMatchMessage and the lobby handshake. Surface an update-required message (new) before deployment when peers disagree, instead of silently accepting a shared protocol version.

**Why:** The start message carries a seed, players and classes, while renderer terrain comes from a bundled fixture. Two friends on different asset/rules builds can join the same matchmaking group without confirming that their displayed battlefield matches the host.

**Effort:** M · **Impact:** L

**Proof:**

```text
    var randomSeed: UInt64
    var humanPlayerIndices: [Int]
    var classSelections: [Int: TankClass]
    var playerIndexByGamePlayerID: [String: Int]
}
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'protocolVersion|contentHash|mapHash|buildVersion|rulesHash|struct TankArenaStartMatchMessage' Sources/Game/TankArenaNetworkMessages.swift Sources/App/TankArenaLobbyState.swift Sources/Game/TankArenaNetworkSession.swift
```

```text
Sources/Game/TankArenaNetworkMessages.swift:47:struct TankArenaStartMatchMessage: Codable, Sendable {
Sources/Game/TankArenaNetworkMessages.swift:69:    private static let protocolVersion: UInt8 = 4 // Restricted battlefield views include public standings
Sources/Game/TankArenaNetworkMessages.swift:83:        let protocolTag = Self.protocolVersion
Sources/Game/TankArenaNetworkMessages.swift:95:        guard data.first == protocolVersion else { return nil }
```

```text
$ rg -n -e '\b(func\s+TankArenaStartMatchMessage\b|TankArenaStartMatchMessage\s*\(|struct\s+TankArenaStartMatchMessage\b)' Sources/Game/TankArenaNetworkMessages.swift
```

```text
47:struct TankArenaStartMatchMessage: Codable, Sendable {
```

</details>

### REL-3. Surface transport send failures to the match flow

**Location:** [Sources/Game/TankArenaNetworkSession.swift:205](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaNetworkSession.swift:205)

**Do:** Have sendToAll and send report failure through a typed session event (new). Handle failed lobby/start messages with a visible recoverable state and an idempotent retry (new); do not blindly retry stale real-time inputs.

**Why:** Send exceptions currently become log messages only. A host can transition into a match after a failed start transmission while peers remain in the lobby, with no actionable explanation.

**Effort:** M · **Impact:** L

**Proof:**

```text
            NSLog("TankArenaNetworkSession: sendToAll failed: \(error.localizedDescription)")
        }
    }
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'on.*Error|on.*Failure|retry|backoff|sendToAll failed|send failed' Sources/Game/TankArenaNetworkSession.swift Sources/App/TankArenaLobbyState.swift
```

```text
Sources/Game/TankArenaNetworkSession.swift:205:            NSLog("TankArenaNetworkSession: sendToAll failed: \(error.localizedDescription)")
Sources/Game/TankArenaNetworkSession.swift:213:            NSLog("TankArenaNetworkSession: send failed: \(error.localizedDescription)")
```

```text
$ rg -n -e '\b(func\s+sendToAll\b|sendToAll\s*\(|struct\s+sendToAll\b)' Sources/Game/TankArenaNetworkSession.swift
```

```text
152:        sendToAll(data, mode: .reliable)
171:        sendToAll(data, mode: .reliable)
178:        sendToAll(data, mode: .reliable)
192:        sendToAll(data, mode: .reliable)
201:    private func sendToAll(_ data: Data, mode: GKMatch.SendDataMode) {
```

```text
$ rg -n -e '\b(func\s+send\b|send\s*\(|struct\s+send\b)' Sources/Game/TankArenaNetworkSession.swift
```

```text
138:        send(data, to: [player], mode: .unreliable)
145:        send(data, to: [player], mode: .reliable)
209:    private func send(_ data: Data, to players: [GKPlayer], mode: GKMatch.SendDataMode) {
211:            try match.send(data, to: players, dataMode: mode)
227:        send(data, to: [hostPlayer], mode: mode)
```

</details>

### REL-4. Detect an established battlefield connection that stalls

**Location:** [GodotGame/battlefield.gd:107](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:107)

**Do:** Add an established-session heartbeat (new) independent of simulation updates, with a watchdog in network_poll/consume. Respect deliberate pause and focus suspension so they cannot trigger a false stall; when the heartbeat fails, clear input and show a recoverable connection state (new) with a bounded retry or clean return.

**Why:** The current path notices a closed TCP connection, but an open socket with no fresh frames can leave the player looking at a frozen battlefield. Initial connection timeout coverage does not cover a later stall.

**Effort:** M · **Impact:** M

**Proof:**

```text
	if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
		if hello_sent:get_tree().quit()
		return
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'heartbeat|watchdog|received_at|timeout|deadline|seconds\(30\)' GodotGame/battlefield.gd Sources/Godot/GodotMatchBridge.swift
```

```text
GodotGame/battlefield.gd:10:var received_at=0.0
GodotGame/battlefield.gd:154:		var fraction=clampf((now()-received_at)/(1.0/15.0),0,1)
GodotGame/battlefield.gd:260:	frame=message.snapshot;received_at=now()
Sources/Godot/GodotMatchBridge.swift:132:            try? await Task.sleep(for: .seconds(30))
```

```text
$ rg -n -e '\b(func\s+network_poll\b|network_poll\s*\(|struct\s+network_poll\b)' GodotGame/battlefield.gd
```

```text
105:func network_poll():
140:	network_poll()
```

```text
$ rg -n -e '\b(func\s+consume\b|consume\s*\(|struct\s+consume\b)' GodotGame/battlefield.gd
```

```text
121:		if message is Dictionary and message.get("type")=="frame" and int(message.get("version",0))==1:consume(message)
257:func consume(message: Dictionary):
```

</details>

### REL-5. Verify the complete Release window recovery cycle

**Location:** [GodotGame/validation.json:34](/Users/welshofer/Developer/Incursion2/GodotGame/validation.json:34)

**Do:** Add a Release lifecycle acceptance checklist/test harness (new) covering deploy, leave, rematch, minimize, Dock reopen, sleep/wake and helper failure. Run it across two displays and record the observed native/helper window states (new evidence).

**Why:** The latest validation explicitly leaves the single-window return cycle pending. The dummy-window fix crosses two application lifetimes, so this needs direct recovery checks beyond the headless renderer suite.

**Effort:** M · **Impact:** M

**Proof:**

```text
    "Latest single-window leave/reopen round trip; live check stopped while user was interacting",
    "Subjective loudness and quality of the local and fog-of-war engine mix"
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'live_checks_pending|single-window|two-player|reopen' GodotGame/validation.json Tests/GodotMatchTests.swift
```

```text
GodotGame/validation.json:26:    "Native Return to Battlefield reopens the minimized window",
GodotGame/validation.json:32:  "live_checks_pending": [
GodotGame/validation.json:33:    "Live two-player Game Center session",
GodotGame/validation.json:34:    "Latest single-window leave/reopen round trip; live check stopped while user was interacting",
```

</details>

## Security

Four findings survived verification. Existing sender binding, compressed-input limits and local authentication eliminated three candidates; no speculative CVE or generic security item was added to fill a fifth slot. This is a source review, not an exploit exercise or comprehensive dependency vulnerability audit.

### SEC-1. Bound decompression before allocating expanded input

**Location:** [Sources/Game/TankArenaNetworkMessages.swift:111](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaNetworkMessages.swift:111)

**Do:** Replace the expanding decode call in decode with bounded streaming decompression (new) that stops at the existing decoded-size limit. Add compressed expansion and malformed-stream cases (new), and reject unknown peers before doing expensive decoding.

**Why:** The allocated destination buffer is not passed to the decompressor; the size guard runs after the full result exists. A connected peer can make decoding allocate more than the intended cap. This is an allocation-bound defect, not a claim that an exploit was tested.

**Effort:** M · **Impact:** L

**Proof:**

```text
                try? (compressedPayload as NSData).decompressed(using: .lz4) as Data
            }
        }
        
        guard let finalData = result, finalData.count <= maxDecodedPayloadBytes else {
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'decompressed|compression_stream|compression_decode_buffer|maxDecodedPayloadBytes|destBytes|srcBytes' Sources/Game/TankArenaNetworkMessages.swift Sources/Game/TankArenaNetworkSession.swift
```

```text
Sources/Game/TankArenaNetworkMessages.swift:72:    private static let maxDecodedPayloadBytes = 1_200_000
Sources/Game/TankArenaNetworkMessages.swift:78:        guard binaryData.count <= maxDecodedPayloadBytes else { return nil }
Sources/Game/TankArenaNetworkMessages.swift:106:        var decompressed = Data(count: maxDecodedPayloadBytes)
Sources/Game/TankArenaNetworkMessages.swift:107:        let result = decompressed.withUnsafeMutableBytes { destBytes in
Sources/Game/TankArenaNetworkMessages.swift:108:            compressedPayload.withUnsafeBytes { srcBytes in
Sources/Game/TankArenaNetworkMessages.swift:110:                // but we explicitly enforce maxDecodedPayloadBytes
Sources/Game/TankArenaNetworkMessages.swift:111:                try? (compressedPayload as NSData).decompressed(using: .lz4) as Data
Sources/Game/TankArenaNetworkMessages.swift:115:        guard let finalData = result, finalData.count <= maxDecodedPayloadBytes else {
```

```text
$ rg -n -e '\b(func\s+decode\b|decode\s*\(|struct\s+decode\b)' Sources/Game/TankArenaNetworkMessages.swift
```

```text
92:    static func decode(data: Data) -> (type: TankArenaMessageType, matchID: UInt64, payload: Data)? {
122:        try? PropertyListDecoder().decode(type, from: payload)
```

</details>

### SEC-2. Range-check remote dimensions before converting them to integers

**Location:** [Sources/Game/TankArenaNetworkSession.swift:465](/Users/welshofer/Developer/Incursion2/Sources/Game/TankArenaNetworkSession.swift:465)

**Do:** In sanitizeFullSnapshot, bound each dimension to supported arena sizes before integer conversion, or use a failable exact conversion. Add hostile finite dimensions and non-integral dimensions to boundary tests (new), retaining the existing terrain-count cap.

**Why:** A finite floating-point value can still exceed the integer range. Conversion currently happens before the product/count guards, allowing a malformed host snapshot to trap a client.

**Effort:** S · **Impact:** L

**Proof:**

```text
        guard snapshot.arenaSize.x.isFinite, snapshot.arenaSize.y.isFinite else { return nil }

        let width = Int(snapshot.arenaSize.x)
        let height = Int(snapshot.arenaSize.y)
        guard Double(width) == snapshot.arenaSize.x, Double(height) == snapshot.arenaSize.y else { return nil }
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'Int\(snapshot.arenaSize|Int\(exactly|arenaSize.x.*<|arenaSize.y.*<|isFinite' Sources/Game/TankArenaNetworkSession.swift
```

```text
465:        guard snapshot.arenaSize.x.isFinite, snapshot.arenaSize.y.isFinite else { return nil }
467:        let width = Int(snapshot.arenaSize.x)
468:        let height = Int(snapshot.arenaSize.y)
533:            guard (0..<8).contains(sound.bearing), sound.intensity.isFinite, sound.load.isFinite,
612:            clean.bodyAngle = clean.bodyAngle.isFinite ? clean.bodyAngle : 0
613:            clean.turretAngle = clean.turretAngle.isFinite ? clean.turretAngle : 0
624:            clean.currentSpeed = clean.currentSpeed.isFinite ? max(-3.0, min(3.0, clean.currentSpeed)) : 0
653:            clean.distanceTravelled = clean.distanceTravelled.flatMap { $0.isFinite ? max(0, $0) : nil }
674:            clean.turretAngle = clean.turretAngle.isFinite ? clean.turretAngle : 0
753:            clean.bodyAngle = clean.bodyAngle.isFinite ? clean.bodyAngle : 0
792:            clean.radiusTiles = min(64.0, max(0.0, clean.radiusTiles.isFinite ? clean.radiusTiles : 0.0))
812:            clean.radiusTiles = min(64.0, max(0.0, clean.radiusTiles.isFinite ? clean.radiusTiles : 0.0))
832:            clean.radiusTiles = min(64.0, max(0.0, clean.radiusTiles.isFinite ? clean.radiusTiles : 0.0))
844:            sanitized[playerIndex] = progress.isFinite ? max(0, min(1, progress)) : 0
857:        guard elapsedSeconds.isFinite else {
990:        guard vector.x.isFinite, vector.y.isFinite else { return .zero }
992:        guard lengthSquared.isFinite else { return .zero }
998:        guard value.isFinite else { return 0 }
```

```text
$ rg -n -e '\b(func\s+sanitizeFullSnapshot\b|sanitizeFullSnapshot\s*\(|struct\s+sanitizeFullSnapshot\b)' Sources/Game/TankArenaNetworkSession.swift
```

```text
143:        guard let snapshot = sanitizeFullSnapshot(snapshot) else { return }
150:        guard let snapshot = sanitizeFullSnapshot(snapshot) else { return }
354:            guard let snapshot = sanitizeFullSnapshot(snapshot) else { return }
463:    private func sanitizeFullSnapshot(_ snapshot: TankArenaSnapshot) -> TankArenaSnapshot? {
```

</details>

### SEC-3. Reject stray loopback connections without killing the match

**Location:** [Sources/Godot/GodotMatchBridge.swift:139](/Users/welshofer/Developer/Incursion2/Sources/Godot/GodotMatchBridge.swift:139)

**Do:** Keep candidates provisional in accept until handle validates their handshake. Add a short per-candidate deadline (new) and reject only that candidate on bad authentication, allowing the legitimate renderer to connect.

**Why:** The first loopback connection occupies the sole slot, and an invalid greeting fails the whole bridge. This permits a local process to disrupt a match without knowing the token; it does not bypass game authority.

**Effort:** S · **Impact:** M

**Proof:**

```text
        guard connection == nil, !stopped else { candidate.cancel(); return }
        connection = candidate
        candidate.start(queue: .global(qos: .userInitiated))
        read(candidate)
    }
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'connection = candidate|candidate.cancel|authenticated|connection could not be verified|preauth|handshakeDeadline' Sources/Godot/GodotMatchBridge.swift
```

```text
50:    private var authenticated = false
139:        guard connection == nil, !stopped else { candidate.cancel(); return }
140:        connection = candidate
168:        if !authenticated {
170:                fail("The battlefield connection could not be verified."); return
172:            authenticated = true; connected = true; status = "Battlefield active"
195:        guard authenticated, !sending, !stopped, (driver.focused || forcePending),
218:        if authenticated, !stopped, let connection {
```

```text
$ rg -n -e '\b(func\s+accept\b|accept\s*\(|struct\s+accept\b)' Sources/Godot/GodotMatchBridge.swift
```

```text
84:            Task { @MainActor [weak self] in self?.accept(connection) }
138:    private func accept(_ candidate: NWConnection) {
```

```text
$ rg -n -e '\b(func\s+handle\b|handle\s*\(|struct\s+handle\b)' Sources/Godot/GodotMatchBridge.swift
```

```text
156:                        if let command { handle(command) }
167:    private func handle(_ command: GodotCommand) {
```

</details>

### SEC-4. Produce a signed distribution build with the correct capabilities

**Location:** [Scripts/build-godot-app.sh:6](/Users/welshofer/Developer/Incursion2/Scripts/build-godot-app.sh:6)

**Do:** Add a distribution packaging path (new) that exports the Godot runtime/PCK, signs the helper and parent with the required runtime and Game Center capabilities, and notarizes/staples the final app. Validate a downloaded copy on another Mac (new acceptance evidence), retaining the local unsigned development command separately.

**Why:** The current convenience build explicitly disables signing, the helper is re-signed for local use, and the app entitlement file is empty. That is a development artifact rather than a verified installation for friends.

**Effort:** L · **Impact:** L

**Proof:**

```text
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Release \
    -derivedDataPath "$incursion_root/DerivedData" -destination 'platform=macOS' \
    CODE_SIGNING_ALLOWED=NO build
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'CODE_SIGNING_ALLOWED|notary|staple|exportArchive|Developer' Scripts/build-godot-app.sh Scripts/bundle-godot.sh project.yml Incursion2.entitlements
```

```text
Scripts/build-godot-app.sh:8:    CODE_SIGNING_ALLOWED=NO build
```

```text
$ rg -n -e 'codesign|CODE_SIGN|entitlements|<dict|</dict' Scripts/bundle-godot.sh project.yml Incursion2.entitlements
```

```text
Incursion2.entitlements:4:<dict/>
Scripts/bundle-godot.sh:30:<plist version="1.0"><dict>
Scripts/bundle-godot.sh:36:</dict></plist>
Scripts/bundle-godot.sh:40:/usr/bin/codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$incursion_resources/GodotRuntime/Godot.app"
project.yml:14:    CODE_SIGN_STYLE: Automatic
project.yml:27:    entitlements:
project.yml:28:      path: Incursion2.entitlements
```

</details>

## Usability

### USE-1. Show range and turret alignment at the targeting cursor

**Location:** [GodotGame/battlefield.gd:182](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:182)

**Do:** Add range and turret-alignment states to the reticle (new), driven by the authoritative cannon limits passed through the bridge (new metadata). Keep blind-but-in-range fire allowed; distinguish it from an out-of-range aim point and from a turret still traversing.

**Why:** Shots now have a 22-tile limit and slow traverse, but the cursor has one presentation state. Immediate targeting feedback will make an intentional limitation understandable instead of looking like another aiming bug.

**Effort:** M · **Impact:** L

**Proof:**

```text
	reticle.visible=hud.mouse_aim and pointer_valid and not paused
	reticle.position=aim
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'maximumShellRange|range_limit|out_of_range|reticle|alignment' GodotGame/battlefield.gd GodotGame/hud.gd
```

```text
GodotGame/battlefield.gd:24:var reticle: Node3D
GodotGame/battlefield.gd:88:	reticle=Node3D.new();add_child(reticle)
GodotGame/battlefield.gd:90:		var mark=assets.box(Vector3(0.075,0.022,0.075),Color(1,0.86,0.43));mark.position=p;reticle.add_child(mark)
GodotGame/battlefield.gd:182:	reticle.visible=hud.mouse_aim and pointer_valid and not paused
GodotGame/battlefield.gd:183:	reticle.position=aim
GodotGame/battlefield.gd:394:	var alignment=rad_to_deg(acos(clampf(forward.dot(Vector3(0.6,0,-0.8)),-1,1)))
GodotGame/battlefield.gd:395:	var result={"turret_alignment_degrees":alignment,"tick":frame.tick,"moved_tiles":point(local.position).distance_to(point(test_first.position)),"hull_rotation":abs(angle_difference(test_first.bodyAngle,local.bodyAngle)),"shell_or_impact_seen":test_seen_shell,"mine_used":test_mine,"paused_tick_unchanged":test_pause_tick==test_resume_tick and test_first_resume_tick-test_pause_tick<=2,"resumed_ticks":int(frame.tick)-test_resume_tick,"cursor_error_pixels":error,"terrain_count":terrain.size(),"explored_tiles":mask.count(0)+mask.count(174),"renderer":RenderingServer.get_current_rendering_method(),"headless":(DisplayServer.get_name()=="headless")}
GodotGame/hud.gd:51:	pickup_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;pickup_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
```

```text
$ rg -n -e '\b(func\s+aim_point\b|aim_point\s*\(|struct\s+aim_point\b)' GodotGame/battlefield.gd
```

```text
180:	var aim=aim_point(pointer)
200:func aim_point(screen: Vector2) -> Vector3:
391:		error=max(error,camera.unproject_position(aim_point(screen)).distance_to(screen))
```

```text
$ rg -n -e '\b(func\s+send_input\b|send_input\s*\(|struct\s+send_input\b)' GodotGame/battlefield.gd
```

```text
186:		input_elapsed=0;send_input(aim)
220:func send_input(aim: Vector3):
```

</details>

### USE-2. Make controls remappable

**Location:** [GodotGame/battlefield.gd:226](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:226)

**Do:** Route send_input and _unhandled_input through named input actions (new), with a rebinding/reset screen (new). Derive displayed control hints from the chosen bindings and reject conflicting essential bindings.

**Why:** Movement, fire and abilities currently read fixed physical keys. Friends with different layouts or accessibility needs should be able to keep familiar controls without changing game code.

**Effort:** M · **Impact:** M

**Proof:**

```text
	var throttle=float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))
	var turn=float(Input.is_physical_key_pressed(KEY_A))-float(Input.is_physical_key_pressed(KEY_D))
	var turret=float(Input.is_physical_key_pressed(KEY_LEFT))-float(Input.is_physical_key_pressed(KEY_RIGHT))
	var firing=fire_pressed or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_SPACE)
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'InputMap|action_.*pressed|KEY_W|KEY_A|rebind|binding' GodotGame/battlefield.gd GodotGame/hud.gd GodotGame/project.godot
```

```text
GodotGame/battlefield.gd:226:	var throttle=float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))
GodotGame/battlefield.gd:227:	var turn=float(Input.is_physical_key_pressed(KEY_A))-float(Input.is_physical_key_pressed(KEY_D))
```

```text
$ rg -n -e '\b(func\s+send_input\b|send_input\s*\(|struct\s+send_input\b)' GodotGame/battlefield.gd
```

```text
186:		input_elapsed=0;send_input(aim)
220:func send_input(aim: Vector3):
```

```text
$ rg -n -e '\b(func\s+_unhandled_input\b|_unhandled_input\s*\(|struct\s+_unhandled_input\b)' GodotGame/battlefield.gd
```

```text
244:func _unhandled_input(event):
```

</details>

### USE-3. Give the HUD an independent readability scale

**Location:** [GodotGame/hud.gd:86](/Users/welshofer/Developer/Incursion2/GodotGame/hud.gd:86)

**Do:** Add a persistent HUD scale option (new) in resize and make the pause card scroll or reflow at small windows. Test the minimum window and a large high-DPI display, keeping both floating bars equal-width and left-aligned.

**Why:** HUD scale is currently tied only to display scaling, while font sizes and panel widths are fixed. A readable tactical display should not require zooming the world or changing macOS display settings.

**Effort:** M · **Impact:** M

**Proof:**

```text
	var scale_factor=max(1.0,DisplayServer.screen_get_scale())
	root.scale=Vector2.ONE*scale_factor;root.size=get_viewport().get_visible_rect().size/scale_factor
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'ui_scale|hud_scale|scale_factor|custom_minimum_size.x=410' GodotGame/hud.gd GodotGame/battlefield.gd
```

```text
GodotGame/hud.gd:70:	var card=panel();center.add_child(card);var stack=VBoxContainer.new();stack.custom_minimum_size.x=410;stack.add_theme_constant_override("separation",16);card.add_child(stack)
GodotGame/hud.gd:86:	var scale_factor=max(1.0,DisplayServer.screen_get_scale())
GodotGame/hud.gd:87:	root.scale=Vector2.ONE*scale_factor;root.size=get_viewport().get_visible_rect().size/scale_factor
```

```text
$ rg -n -e '\b(func\s+resize\b|resize\s*\(|struct\s+resize\b)' GodotGame/hud.gd
```

```text
42:	get_viewport().size_changed.connect(resize);resize()
85:func resize():
```

</details>

### USE-4. Explain Game Center progress and sign-in failures

**Location:** [Sources/App/TankArenaLobbyView.swift:194](/Users/welshofer/Developer/Incursion2/Sources/App/TankArenaLobbyView.swift:194)

**Do:** Expand authStatus to present authenticating, failed and unavailable states, with concise status text and an appropriate retry action. Preserve solo access and the existing authenticated identity display.

**Why:** The authentication model records specific errors, but this view reduces every non-authenticated state to the same sign-in button. A failed or still-running sign-in therefore looks unresponsive.

**Effort:** S · **Impact:** M

**Proof:**

```text
                Label("GAME CENTER · SIGN IN", systemImage: "person.crop.circle")
            }.buttonStyle(.plain).help("Sign in to Game Center to invite friends. Solo play is always available.")
        }
    }
}
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'authState|authenticating|failed|unavailable|authStatus' Sources/App/TankArenaLobbyView.swift Sources/App/GameCenterManager.swift
```

```text
Sources/App/TankArenaLobbyView.swift:22:                        authStatus
Sources/App/TankArenaLobbyView.swift:189:    @ViewBuilder private var authStatus: some View {
Sources/App/TankArenaLobbyView.swift:190:        if case .authenticated(let name) = gameCenterManager.authState {
Sources/App/GameCenterManager.swift:10:        case authenticating
Sources/App/GameCenterManager.swift:12:        case failed(String) // error description
Sources/App/GameCenterManager.swift:13:        case unavailable
Sources/App/GameCenterManager.swift:18:                 (.authenticating, .authenticating),
Sources/App/GameCenterManager.swift:19:                 (.unavailable, .unavailable):
Sources/App/GameCenterManager.swift:23:            case let (.failed(a), .failed(b)):
Sources/App/GameCenterManager.swift:31:    private(set) var authState: AuthState = .unknown
Sources/App/GameCenterManager.swift:34:        if case .authenticated = authState { return true }
Sources/App/GameCenterManager.swift:46:            authState = .unavailable
Sources/App/GameCenterManager.swift:50:        guard authState == .unknown || authState == .unavailable || {
Sources/App/GameCenterManager.swift:51:            if case .failed = authState { return true }
Sources/App/GameCenterManager.swift:55:        authState = .authenticating
Sources/App/GameCenterManager.swift:62:                    self.authState = .failed(error.localizedDescription)
Sources/App/GameCenterManager.swift:68:                        self.authState = .failed("Open the game window and try signing in again.")
Sources/App/GameCenterManager.swift:76:                    self.authState = .authenticated(GKLocalPlayer.local.displayName)
Sources/App/GameCenterManager.swift:78:                    self.authState = .unavailable
```

```text
$ rg -n -e 'var authStatus:' Sources/App/TankArenaLobbyView.swift
```

```text
189:    @ViewBuilder private var authStatus: some View {
```

</details>

### USE-5. Allow tactical inspection away from the player's tank

**Location:** [GodotGame/battlefield.gd:191](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:191)

**Do:** Add a temporary tactical inspection mode (new) to update_camera, with pan/zoom and a clear return-to-tank control. Limit inspected information to the existing explored/current fog view and keep aiming in world coordinates.

**Why:** The camera always recenters on the local tank. A 64×64 battle about route choice benefits from being able to examine remembered crossings and cover without driving there again.

**Effort:** M · **Impact:** L

**Proof:**

```text
			target=target.lerp(model.node.position,1-exp(-delta*7)) if delta>0 else model.node.position
	var elevation=deg_to_rad(35)
	camera.size=span
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'free_camera|camera_pan|edge_scroll|inspect_mode|target=target.lerp' GodotGame/battlefield.gd GodotGame/hud.gd
```

```text
GodotGame/battlefield.gd:191:			target=target.lerp(model.node.position,1-exp(-delta*7)) if delta>0 else model.node.position
```

```text
$ rg -n -e '\b(func\s+update_camera\b|update_camera\s*\(|struct\s+update_camera\b)' GodotGame/battlefield.gd
```

```text
91:	update_camera(0)
175:	update_camera(delta)
188:func update_camera(delta: float):
286:	if first:update_camera(0)
```

</details>

## Attractiveness / Sexiness

### ATTR-1. Give each tank class its own authored silhouette

**Location:** [GodotGame/battlefield_models.gd:61](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield_models.gd:61)

**Do:** Replace the shared scaled chassis in tank with three authored model resources (new), each with a distinct hull/turret silhouette and worn armor materials. Preserve turret mount height, player identification and independently animated tracks; compare them at the normal gameplay camera against the splash art.

**Why:** The current classes mainly vary scale while sharing the same construction. Distinct, convincing armor shapes are the largest remaining gap between the selectable fantasy and the battlefield.

**Effort:** L · **Impact:** L

**Proof:**

```text
	var width=0.9 if tank_class=="light" else (1.15 if tank_class=="heavy" else 1.0)
	hull.scale=Vector3(width,1,width);turret.scale=hull.scale
	block(hull,Vector3(0.87,0.23,1.28),Vector3(0,0.27,0),STEEL)
	block(hull,Vector3(0.85,0.24,1.16),Vector3(0,0.44,-0.015),color,3,0.10)
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e '\.glb|PackedScene|class_model|var width=|func tank' GodotGame/battlefield_models.gd GodotGame/scene_assets.gd
```

```text
GodotGame/battlefield_models.gd:56:func tank(player: int, tank_class: String) -> Node3D:
GodotGame/battlefield_models.gd:61:	var width=0.9 if tank_class=="light" else (1.15 if tank_class=="heavy" else 1.0)
```

```text
$ rg -n -e '\b(func\s+tank\b|tank\s*\(|struct\s+tank\b)' GodotGame/battlefield_models.gd
```

```text
56:func tank(player: int, tank_class: String) -> Node3D:
```

</details>

### ATTR-2. Build a terrain material system with roads, soil and shoreline detail

**Location:** [GodotGame/terrain.gdshader:39](/Users/welshofer/Developer/Incursion2/GodotGame/terrain.gdshader:39)

**Do:** Expand fragment with authored road, soil, wet-edge and shoreline blends (new), plus normal/roughness maps (new). Use macro variation and sparse decals (new) to interrupt repetition without changing collision tiles or fog rules.

**Why:** The ground currently blends only concrete and vegetation from the atlas. Your reference art has clear road edges, varied earth and believable transitions, which provide both richness and tactical legibility.

**Effort:** L · **Impact:** L

**Proof:**

```text
        float grass=smoothstep(0.2,0.8,texture(vegetation_mask,blend_uv).r);
        albedo*=mix(surface(world_position.xz/5.5,0),surface(world_position.xz/3.5,1),grass);
    } else if (surface_kind==0 || surface_kind==1) {
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'NORMAL_MAP|normal_map|shore|asphalt|mud|vegetation_mask|surface_atlas' GodotGame/terrain.gdshader GodotGame/scene_assets.gd
```

```text
GodotGame/terrain.gdshader:7:uniform sampler2D surface_atlas : source_color, filter_linear_mipmap, repeat_disable;
GodotGame/terrain.gdshader:8:uniform sampler2D vegetation_mask : filter_linear, repeat_disable;
GodotGame/terrain.gdshader:22:    return texture(surface_atlas,quadrant+vec2(0.004)+fract(uv)*0.492).rgb;
GodotGame/terrain.gdshader:39:        float grass=smoothstep(0.2,0.8,texture(vegetation_mask,blend_uv).r);
GodotGame/scene_assets.gd:9:var surface_atlas=preload("res://assets/battlefield-materials-v1.png")
GodotGame/scene_assets.gd:10:var vegetation_mask: ImageTexture
GodotGame/scene_assets.gd:27:	m.set_shader_parameter("surface_atlas",surface_atlas)
GodotGame/scene_assets.gd:28:	m.set_shader_parameter("vegetation_mask",vegetation_mask)
GodotGame/scene_assets.gd:43:		vegetation.set_pixel(i%64,i/64,Color.WHITE if original_terrain[i] in ["groundC","forest","mud"] else Color.BLACK)
GodotGame/scene_assets.gd:44:	vegetation_mask=ImageTexture.create_from_image(vegetation)
```

```text
$ rg -n -e '\b(func\s+fragment\b|fragment\s*\(|struct\s+fragment\b)' GodotGame/terrain.gdshader
```

```text
31:void fragment() {
```

</details>

### ATTR-3. Bring pillboxes and battlefield structures up to the tank art standard

**Location:** [GodotGame/scene_assets.gd:115](/Users/welshofer/Developer/Incursion2/GodotGame/scene_assets.gd:115)

**Do:** Replace pillbox's cylinder/box construction with an authored fortified emplacement (new), including readable ownership markings and damaged/rebuilding variants (new). Apply the same visual language to bridge ends and supply-yard structures (new assets) after the pillbox is approved in-game.

**Why:** Prominent objectives still use obvious prototype primitives. Detailed stone/concrete structures and coherent wear would close a visible gap to the splash and classic strategy-game references.

**Effort:** L · **Impact:** L

**Proof:**

```text
	var base=cylinder(0.65,0.65,Color(0.42,0.40,0.32));base.position.y=0.32;root.add_child(base)
	var turret=Node3D.new();turret.name="turret";root.add_child(turret)
	var top=cylinder(0.46,0.32,Color(0.25,0.29,0.25));top.position.y=0.73;turret.add_child(top)
	var barrel=box(Vector3(0.13,0.13,0.8),Color(0.18,0.20,0.18));barrel.position=Vector3(0,0.77,-0.65);turret.add_child(barrel)
	return root
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'func pillbox|var base=cylinder|var top=cylinder|var barrel=box|pillbox_model' GodotGame/scene_assets.gd GodotGame/battlefield_models.gd
```

```text
GodotGame/scene_assets.gd:113:func pillbox() -> Node3D:
GodotGame/scene_assets.gd:115:	var base=cylinder(0.65,0.65,Color(0.42,0.40,0.32));base.position.y=0.32;root.add_child(base)
GodotGame/scene_assets.gd:117:	var top=cylinder(0.46,0.32,Color(0.25,0.29,0.25));top.position.y=0.73;turret.add_child(top)
GodotGame/scene_assets.gd:118:	var barrel=box(Vector3(0.13,0.13,0.8),Color(0.18,0.20,0.18));barrel.position=Vector3(0,0.77,-0.65);turret.add_child(barrel)
```

```text
$ rg -n -e '\b(func\s+pillbox\b|pillbox\s*\(|struct\s+pillbox\b)' GodotGame/scene_assets.gd
```

```text
113:func pillbox() -> Node3D:
```

</details>

### ATTR-4. Leave physical evidence of tank movement

**Location:** [GodotGame/battlefield.gd:170](/Users/welshofer/Developer/Incursion2/GodotGame/battlefield.gd:170)

**Do:** Add bounded tread-mark decals and terrain-dependent dust/wake effects (new) in _process, driven by actual hull displacement and track motion. Pool them, age them out and disable the expensive layers under reduced effects.

**Why:** Animated tread links help, but tanks still leave little evidence of their weight on the ground. Restrained tracks and dust would add movement realism without speeding up the tanks.

**Effort:** M · **Impact:** M

**Proof:**

```text
				var shoe=hull.get_node("shoe_%d"%j)
				shoe.position=Vector3(side*0.5,0.22+cos(a)*0.17,sin(a)*0.68);shoe.rotation.x=-a
		for key in objects:
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'track_decal|tread_mark|dust_trail|movement_dust|Decal|model.left' GodotGame/battlefield.gd GodotGame/effects.gd
```

```text
GodotGame/battlefield.gd:165:			model.left+=state.currentSpeed*delta-turn*0.5;model.right+=state.currentSpeed*delta+turn*0.5
GodotGame/battlefield.gd:168:				var travel=model.left if side<0 else model.right
```

```text
$ rg -n -e '\b(func\s+_process\b|_process\s*\(|struct\s+_process\b)' GodotGame/battlefield.gd
```

```text
139:func _process(delta):
```

</details>

### ATTR-5. Replace the generic cue mix with a layered tank sound palette

**Location:** [GodotGame/effects.gd:17](/Users/welshofer/Developer/Incursion2/GodotGame/effects.gd:17)

**Do:** Introduce class-specific firing layers, separate armor/stone impacts, reload/ready cues and richer engine loops (new licensed or original assets). Extend _ready, sound and update_engine to select and mix those layers, retaining distance attenuation, faint hidden-engine cues and independent engine volume.

**Why:** The effects pool currently routes all shots through one cue and all impacts through an explosion cue. Better source sounds and controlled variation would make the slower tank combat feel forceful rather than synthetic.

**Effort:** M · **Impact:** L

**Proof:**

```text
 for cue in ["shot","explosion","pickup"]:clips[cue]=load("res://assets/"+cue+".wav")
 var rumble=load("res://assets/engine.wav").duplicate()
 rumble.loop_mode=AudioStreamWAV.LOOP_FORWARD;rumble.loop_begin=0;rumble.loop_end=int(rumble.get_length()*rumble.mix_rate)
 engine.stream=rumble;add_child(engine)
```

<details>
<summary>Verified — commands and complete stdout</summary>

```text
$ rg -n -e 'reload.*wav|impact.*wav|shot.*wav|engine.*wav|clips|bus' GodotGame/effects.gd GodotGame/battlefield.gd
```

```text
GodotGame/effects.gd:12:var clips: Dictionary={}
GodotGame/effects.gd:17: for cue in ["shot","explosion","pickup"]:clips[cue]=load("res://assets/"+cue+".wav")
GodotGame/effects.gd:18: var rumble=load("res://assets/engine.wav").duplicate()
GodotGame/effects.gd:51: voice.position=at;voice.volume_db=linear_to_db(max(0.0001,volume*0.3));voice.stream=clips[cue];voice.play()
GodotGame/battlefield.gd:397:	result.merge({"listener_distance_from_tank":audio_listener.global_position.distance_to(point(local.position,0.8)),"engine_idle_pitch":test_engine_idle_pitch,"engine_max_pitch":test_engine_max_pitch,"engine_stopped_pitch":fx.engine.pitch_scale,"audio_clips_loaded":fx.clips.size()})
```

```text
$ rg -n -e '\b(func\s+_ready\b|_ready\s*\(|struct\s+_ready\b)' GodotGame/effects.gd
```

```text
16:func _ready():
```

```text
$ rg -n -e '\b(func\s+sound\b|sound\s*\(|struct\s+sound\b)' GodotGame/effects.gd
```

```text
38: sound(at,"explosion")
42: sound(at,"shot")
46: sound(at,"pickup")
48:func sound(at: Vector3, cue: String):
```

```text
$ rg -n -e '\b(func\s+update_engine\b|update_engine\s*\(|struct\s+update_engine\b)' GodotGame/effects.gd
```

```text
53:func update_engine(tank: Dictionary, delta: float, active: bool):
```

</details>

## Dropped during verification

- PERF — “No focus throttling”: already present; the renderer drops its update cap on focus loss and the bridge gates snapshots (Performance check below).
- PERF — “No shot/explosion/audio pooling”: already present; the effects module creates fixed pools of 16 effects and 24 voices.
- PERF — “No mesh/material reuse”: already present; the model and material factories return cached resources. This audit does not claim that explicit instancing is absent or required.
- FUNC — “No mine placement”: already present; the M-key action feeds mine placement.
- FUNC — “No pillbox capture”: already present; destructive capture is implemented and documented in the pause help.
- FUNC — “No rematch”: already present; solo Play Again and online Rematch controls exist.
- FUNC — “Blind shots cannot hit”: already addressed in the pinned implementation; the swept contact path tests tanks/pillboxes and enforces the range limit.
- STAB — “Reload bar never reaches ready”: already fixed; the renderer validation records partial fill and ready-again success.
- STAB — “Force-try crash in the active renderer”: mislocated; the force-try calls found are in the reference RealityKit mesh factory, not the active Godot path.
- REL — “No connection startup deadline”: already present; the bridge has a 30-second startup timeout. REL-4 concerns a later established-session stall.
- REL — “Terrain edits can vanish between broadcasts”: already protected; terrain changes trigger an immediate full broadcast.
- REL — “A stale full snapshot can rewind the client”: already protected at the network boundary by monotonic full-snapshot tick validation.
- REL — “Host disconnect leaves the lobby unaware”: already handled by the disconnection callback and explicit host-disconnected error.
- SEC — “Clients can impersonate another player's input”: already guarded by sender membership/index binding and host-only message checks.
- SEC — “Compressed network input has no byte limit”: already bounded before expansion. SEC-1 concerns allocation during decompression, which is a different limit.
- SEC — “The renderer handshake has no authentication”: already token/version checked. SEC-3 concerns denial of service before a valid renderer wins the connection slot.
- USE — “Class cards have no accessibility labels”: already present, including selected-state traits.
- USE — “Engine volume cannot be set or persisted”: already present in the pause menu and saved configuration.
- USE — “Capture and mine controls have no explanation”: already present in pause help; FUNC-3 proposes experiential training beyond that text.
- ATTR — “Tracks are static”: already animated; ATTR-4 adds ground interaction rather than replacing working tread motion.
- ATTR — “Water is static”: already animated with time-dependent flow and ripples.
- ATTR — “Pickups provide no benefit feedback”: already present; pickup events drive visible benefit notices.

<details>
<summary>Performance: dropped-candidate verification receipt</summary>

```text
$ rg -n -e 'max_fps=60 if|set_active|set_suspended|range\(16\)|in 16:|in 24:|mesh_cache|material_cache|materials.has|meshes.has|driver.focused' GodotGame/battlefield.gd GodotGame/effects.gd GodotGame/battlefield_models.gd GodotGame/scene_assets.gd Sources/Godot/GodotMatchBridge.swift
```

```text
GodotGame/scene_assets.gd:15:	if materials.has(key): return materials[key]
GodotGame/effects.gd:28: for i in 16:
GodotGame/effects.gd:31: for i in 24:
GodotGame/battlefield_models.gd:23:	if meshes.has(key):return meshes[key]
GodotGame/battlefield_models.gd:52:	if not meshes.has(key):
GodotGame/battlefield_models.gd:121:	if meshes.has(key):return meshes[key]
Sources/Godot/GodotMatchBridge.swift:185:            driver.focused = command.focused ?? true; driver.paused = command.paused ?? false
Sources/Godot/GodotMatchBridge.swift:187:            if driver.focused { sendSnapshot(force: true) }
Sources/Godot/GodotMatchBridge.swift:195:        guard authenticated, !sending, !stopped, (driver.focused || forcePending),
GodotGame/battlefield.gd:128:	Engine.max_fps=60 if value else 5
```

</details>

<details>
<summary>Functionality: dropped-candidate verification receipt</summary>

```text
$ rg -n -e 'KEY_M|Destroy a pillbox|PLAY AGAIN|REMATCH|canObserveTank|case .pillbox|circleEntry|maximumShellRangeTiles' GodotGame/battlefield.gd GodotGame/hud.gd Sources/App/TankArenaLobbyView.swift Sources/Game/TankArenaSimulation.swift
```

```text
GodotGame/battlefield.gd:250:		elif event.physical_keycode==KEY_M and not paused:mine_pressed=true
Sources/App/TankArenaLobbyView.swift:165:                    Button("PLAY AGAIN") { lobby.startSoloMatch() }.buttonStyle(ArenaButtonStyle(prominent: true))
Sources/App/TankArenaLobbyView.swift:167:                    Button("REMATCH") { lobby.startMatch() }.buttonStyle(ArenaButtonStyle(prominent: true)).disabled(!lobby.canStartMatch)
GodotGame/hud.gd:81:	stack.add_child(label("Destroy a pillbox to capture it.\nM drops a mine; it arms shortly after placement.\nSolo pauses here. Online matches continue.",13))
Sources/Game/TankArenaSimulation.swift:45:    private var maximumShellRangeTiles: Double { config.physics.maximumShellRangeTiles ?? 22 }
Sources/Game/TankArenaSimulation.swift:1018:        max(1, Int(ceil(maximumShellRangeTiles / max(0.001, velocity.length))) + 2)
Sources/Game/TankArenaSimulation.swift:1055:            guard let t = TankArenaCollision.circleEntry(from: start, to: end, center: center, radius: radius),
Sources/Game/TankArenaSimulation.swift:1077:            let remaining = maximumShellRangeTiles - travelled
Sources/Game/TankArenaSimulation.swift:1095:                            maxRange: maximumShellRangeTiles, physics: config.physics)
Sources/Game/TankArenaSimulation.swift:1106:                case .pillbox(let index):
Sources/Game/TankArenaSimulation.swift:1126:            distance: projectile.distanceTravelled ?? 0, maxRange: maximumShellRangeTiles, physics: config.physics)
```

</details>

<details>
<summary>Stability: dropped-candidate verification receipt</summary>

```text
$ rg -n -e 'try!|reload_bar_(ready_again|partial)' Sources/Renderer GodotGame/validation.json Sources/Godot GodotGame/battlefield.gd
```

```text
GodotGame/validation.json:43:  "reload_bar_partial": true,
GodotGame/validation.json:44:  "reload_bar_ready_again": true,
GodotGame/battlefield.gd:396:	result.merge({"reload_bar_emptied":test_reload_empty,"reload_bar_partial":test_reload_partial,"reload_bar_ready_again":test_reload_ready,"reload_bar_max_error":test_reload_bar_error})
Sources/Renderer/BattlefieldMeshFactory.swift:51:        return try! MeshResource.generate(from: [d])
Sources/Renderer/BattlefieldMeshFactory.swift:69:        return try! MeshResource.generate(from: [d])
```

</details>

<details>
<summary>Reliability: dropped-candidate verification receipt</summary>

```text
$ rg -n -e 'seconds\(30\)|hasTerrainChangesThisTick|tick >= lastHandledSnapshotTick|onPlayerDisconnected|hostPlayerIndex|Host disconnected' Sources/Godot/GodotMatchBridge.swift Sources/Godot/TankArenaMatchDriver.swift Sources/Game/TankArenaNetworkSession.swift Sources/App/TankArenaLobbyState.swift
```

```text
Sources/Godot/TankArenaMatchDriver.swift:79:                if simulation.hasTerrainChangesThisTick || simulation.currentTick.isMultiple(of: 2) {
Sources/Godot/TankArenaMatchDriver.swift:80:                    broadcast(full: simulation.hasTerrainChangesThisTick || simulation.currentTick.isMultiple(of: 30))
Sources/App/TankArenaLobbyState.swift:482:        session.onPlayerDisconnected = { [weak self] gamePlayerID, _ in
Sources/App/TankArenaLobbyState.swift:501:                self.errorMessage = "Host disconnected"
Sources/Game/TankArenaNetworkSession.swift:67:    var onPlayerDisconnected: ((_ gamePlayerID: String, _ playerIndex: Int?) -> Void)?
Sources/Game/TankArenaNetworkSession.swift:258:                self.onPlayerDisconnected?(gamePlayerID, playerIndex)
Sources/Game/TankArenaNetworkSession.swift:334:            guard snapshot.tick >= lastHandledSnapshotTick - Self.maxSnapshotTickDelta else { return }
Sources/Game/TankArenaNetworkSession.swift:335:            if snapshot.tick >= lastHandledSnapshotTick {
Sources/Game/TankArenaNetworkSession.swift:356:            guard snapshot.tick >= lastHandledSnapshotTick, snapshot.tick <= 1_000_000 else { return }
Sources/Godot/GodotMatchBridge.swift:132:            try? await Task.sleep(for: .seconds(30))
```

</details>

<details>
<summary>Security: dropped-candidate verification receipt</summary>

```text
$ rg -n -e 'senderPlayerIndex|senderIsHost|command.token|127.0.0.1|maxCompressedPayloadBytes|maxSerializedMessageBytes' Sources/Game/TankArenaNetworkSession.swift Sources/Game/TankArenaNetworkMessages.swift Sources/Godot/GodotMatchBridge.swift
```

```text
Sources/Godot/GodotMatchBridge.swift:169:            guard command.type == "hello", command.token == token, command.version == 1 else {
Sources/Game/TankArenaNetworkSession.swift:282:        guard let senderPlayerIndex = playerIndexByGamePlayerID[gamePlayerID] else { return }
Sources/Game/TankArenaNetworkSession.swift:283:        guard Self.isValidPlayerIndex(senderPlayerIndex) else { return }
Sources/Game/TankArenaNetworkSession.swift:286:        let senderIsHost = isHostMessage(gamePlayerID)
Sources/Game/TankArenaNetworkSession.swift:293:                from: senderPlayerIndex,
Sources/Game/TankArenaNetworkSession.swift:300:            guard message.playerIndex == senderPlayerIndex else { return }
Sources/Game/TankArenaNetworkSession.swift:316:            guard senderIsHost else { return }
Sources/Game/TankArenaNetworkSession.swift:319:                from: senderPlayerIndex,
Sources/Game/TankArenaNetworkSession.swift:328:            if let lastTick = lastHandledDynamicSnapshotTickByPlayerIndex[senderPlayerIndex] {
Sources/Game/TankArenaNetworkSession.swift:338:            lastHandledDynamicSnapshotTickByPlayerIndex[senderPlayerIndex] = snapshot.tick
Sources/Game/TankArenaNetworkSession.swift:343:            guard senderIsHost else { return }
Sources/Game/TankArenaNetworkSession.swift:346:                from: senderPlayerIndex,
Sources/Game/TankArenaNetworkSession.swift:357:            lastHandledDynamicSnapshotTickByPlayerIndex[senderPlayerIndex] = snapshot.tick
Sources/Game/TankArenaNetworkSession.swift:360:            lastHandledFullSnapshotTickByPlayerIndex[senderPlayerIndex] = snapshot.tick
Sources/Game/TankArenaNetworkSession.swift:365:            guard senderIsHost else { return }
Sources/Game/TankArenaNetworkSession.swift:368:                from: senderPlayerIndex,
Sources/Game/TankArenaNetworkSession.swift:382:            guard !senderIsHost else { return }
Sources/Game/TankArenaNetworkSession.swift:385:                from: senderPlayerIndex,
Sources/Game/TankArenaNetworkSession.swift:397:            guard senderIsHost else { return }
Sources/Game/TankArenaNetworkSession.swift:400:                from: senderPlayerIndex,
Sources/Game/TankArenaNetworkSession.swift:416:            guard senderIsHost else { return }
Sources/Game/TankArenaNetworkSession.swift:419:                from: senderPlayerIndex,
Sources/Game/TankArenaNetworkSession.swift:453:        guard let senderPlayerIndex = playerIndexByGamePlayerID[gamePlayerID] else {
Sources/Game/TankArenaNetworkSession.swift:456:        guard !disconnectedPlayerIndices.contains(senderPlayerIndex) else {
Sources/Game/TankArenaNetworkSession.swift:965:        guard let senderPlayerIndex = playerIndexByGamePlayerID[senderGamePlayerID],
Sources/Game/TankArenaNetworkSession.swift:966:              Self.isValidPlayerIndex(senderPlayerIndex) else {
Sources/Game/TankArenaNetworkSession.swift:1019:        from senderPlayerIndex: Int,
Sources/Game/TankArenaNetworkSession.swift:1023:        guard Self.isValidPlayerIndex(senderPlayerIndex) else {
Sources/Game/TankArenaNetworkSession.swift:1026:        var history = storage[senderPlayerIndex] ?? []
Sources/Game/TankArenaNetworkSession.swift:1032:        storage[senderPlayerIndex] = history
Sources/Game/TankArenaNetworkMessages.swift:70:    private static let maxSerializedMessageBytes = 300_000
Sources/Game/TankArenaNetworkMessages.swift:71:    private static let maxCompressedPayloadBytes = 280_000
Sources/Game/TankArenaNetworkMessages.swift:81:        guard compressed.count <= maxCompressedPayloadBytes else { return nil }
Sources/Game/TankArenaNetworkMessages.swift:93:        guard data.count <= maxSerializedMessageBytes else { return nil }
Sources/Game/TankArenaNetworkMessages.swift:103:        guard compressedPayload.count <= maxCompressedPayloadBytes else { return nil }
```

</details>

<details>
<summary>Usability: dropped-candidate verification receipt</summary>

```text
$ rg -n -e 'accessibilityLabel|accessibilityAddTraits|engine_volume|Destroy a pillbox' Sources/App/TankArenaLobbyView.swift GodotGame/hud.gd
```

```text
Sources/App/TankArenaLobbyView.swift:112:        }.buttonStyle(.plain).accessibilityLabel("\(tankClass.arcadeName), \(tankClass.rawValue) tank, \(tankClass.abilityName) ability")
Sources/App/TankArenaLobbyView.swift:113:            .accessibilityAddTraits(selected ? .isSelected : [])
GodotGame/hud.gd:23:var engine_volume=0.35
GodotGame/hud.gd:40:		engine_volume=settings.get_value("game","engine_volume",0.35)
GodotGame/hud.gd:80:	stack.add_child(label("Engine rumble",14));var engine_slider=HSlider.new();engine_slider.min_value=0;engine_slider.max_value=1;engine_slider.step=0.01;engine_slider.value=engine_volume;stack.add_child(engine_slider);engine_slider.value_changed.connect(func(value): engine_volume=value)
GodotGame/hud.gd:81:	stack.add_child(label("Destroy a pillbox to capture it.\nM drops a mine; it arms shortly after placement.\nSolo pauses here. Online matches continue.",13))
GodotGame/hud.gd:93:	settings.set_value("game","engine_volume",engine_volume);settings.save("user://settings.cfg")
```

</details>

<details>
<summary>Attractiveness / Sexiness: dropped-candidate verification receipt</summary>

```text
$ rg -n -e 'shoe.position|TIME|pickup_notice.text|show_pickup|pickup_event|pickup_notice' GodotGame/battlefield.gd GodotGame/terrain.gdshader GodotGame/hud.gd
```

```text
GodotGame/terrain.gdshader:53:        vec2 flow=world_position.xz*1.5+vec2(TIME*0.045,TIME*0.09);
GodotGame/terrain.gdshader:54:        float ripples=noise(flow)*0.65+noise(flow*3.1+vec2(0.0,TIME*0.1))*0.35;
GodotGame/terrain.gdshader:55:        float glint=pow(max(0.0,sin(world_position.z*15.0+noise(flow)*9.0+TIME)),18.0)*0.018;
GodotGame/battlefield.gd:49:var pickup_events_seen: Dictionary={}
GodotGame/battlefield.gd:171:				shoe.position=Vector3(side*0.5,0.22+cos(a)*0.17,sin(a)*0.68);shoe.rotation.x=-a
GodotGame/battlefield.gd:302:			if pickup_events_seen.get(pickup_id,-1)<collected_tick:
GodotGame/battlefield.gd:303:				pickup_events_seen[pickup_id]=collected_tick
GodotGame/battlefield.gd:305:					hud.show_pickup(pickup.type,event)
GodotGame/hud.gd:16:var pickup_notice: Label
GodotGame/hud.gd:17:var pickup_notice_until=0
GodotGame/hud.gd:48:	pickup_notice=label("",16);root.add_child(pickup_notice)
GodotGame/hud.gd:49:	pickup_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
GodotGame/hud.gd:50:	pickup_notice.offset_left=-260;pickup_notice.offset_right=260;pickup_notice.offset_top=118
GodotGame/hud.gd:51:	pickup_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;pickup_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
GodotGame/hud.gd:52:	pickup_notice.add_theme_color_override("font_outline_color",Color.BLACK);pickup_notice.add_theme_constant_override("outline_size",5)
GodotGame/hud.gd:53:	pickup_notice.modulate=Color(1,0.86,0.52)
GodotGame/hud.gd:136:func show_pickup(kind: String, event: Dictionary):
GodotGame/hud.gd:145:	if pickup_notice_until>Time.get_ticks_msec() and pickup_notice.text.count("\n")<2:pickup_notice.text+="\n"+message
GodotGame/hud.gd:146:	else:pickup_notice.text=message
GodotGame/hud.gd:147:	pickup_notice_until=Time.get_ticks_msec()+4000
GodotGame/hud.gd:150:	if pickup_notice!=null:pickup_notice.visible=Time.get_ticks_msec()<pickup_notice_until
```

</details>

## Deferred

- Teams and alternative victory objectives — consider after the basic friends-match acceptance and map-selection work; avoid multiplying multiplayer modes before validating the existing loop.
- Larger-than-64×64 battlefields — the renderer and fixture path currently assume 4096 cells; establish selectable maps and playable performance budgets first.
- Full checkpoint/rollback restoration — the active driver does not currently depend on a general replay restore path; revisit when saved solo sessions or reconnection require it.
- Broader legacy editor and reference-renderer cleanup — only compiler issues blocking the current app build enter REL-1; feature work there has lower priority than the active battlefield.
- Full localization, controller and screen-reader interaction audits — valuable follow-ups, but not completed here and not presented as verified defects.
- A further engine migration — defer until PERF-1 demonstrates an actual limit in the current playable Godot scene.

## First move

**REL-1 — Make a fresh checkout build and test in CI.** Pin the supported Xcode/SDK, fix the recorded isolation failures and install the verified Godot runtime so this exact game builds and tests from a clean checkout. It is the smallest concrete release foundation that unblocks signed friend builds, two-Mac acceptance and reproducible art/performance comparisons. Completion means a green remote build with successful asset import and the existing test suite; authored tank models are the next major visual investment once this gate is dependable.
