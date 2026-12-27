# The Crossing • plan for Builds 8–11

**Proposed 26 December 2026 · baseline 0.1.0 (7) · merge `66d30aa`**

The aim is a match where every reload gives you a decision. Imagine a
Vanguard with 12 seconds left to secure Old Crossing. A Juggernaut just
fired. You have one mine and 7.5 seconds to reload. You can back behind
a wall, mine the approach, or leave the ring for an ammo case. All three
moves should be legible, risky and capable of winning the fight.

| Target | What players should notice | Evidence to collect |
|---|---|---|
| [8 · Opponents and armor](#build-8--restore-the-fight-and-reward-a-flank) | Bots recover, flank and use equipment. A shot near the engine hurts more. | Repeatable battles, measured hits, responsive controls and stable frames |
| [9 · Hold the Crossing](#build-9--hold-the-crossing) | A clear reason to fight for the bridge and immediately swap sides | One solo and one signed two-Mac version of the same duel |
| [10 · Battlefield and replay](#build-10--let-the-battlefield-tell-the-story) | Battles leave scars. Players can see how the deciding move happened. | Readable effects, bounded resource use and a replay that respects fog |
| [11 · Modes, maps and identity](#build-11--more-ways-to-play) | Territory, Last Tank Standing, new fields and personalized armor | Fair starts and repeat play across the expanded roster of maps and modes |

These are work milestones. A follow-up TestFlight upload takes the next
available build number. Track what actually shipped in
[implementation status](../implementation-status.md). All new tuning below
is a playtest proposal. Preserve the current game as the comparison.

## Keep the character of the game

- Keep the **Scout at 5 s, Vanguard at 7.5 s and Juggernaut at 10 s** between
  normal shots. Preserve weighted handling, turret traverse, existing ammo
  bonuses, immediate rejection of early taps and deliberate held fire.
- Keep the SwiftUI lobby, Godot Forward+ on Metal and Swift's authoritative
  30 Hz simulation. Swift decides collision, damage, fog, scores and Game
  Center outcomes. Godot presents them. Use the active
  [battlefield pipeline](../GodotGame/README.md) for every mode.
- Keep the bridge opening, Free Drive, training, **B** skirmishes, short and
  strategic kill matches, mines, six supply types and capturable guns.
  Keep opponents separated beyond 22-tile shell range and outside gun range
  at deployment. Check swapped starts, headings, heavy hulls and safe respawns.
- Use the [combat baseline](../Benchmarks/Results/Build7Combat.md) and
  [timing measurements](../Benchmarks/Results/Build7.md) for comparisons.
  Bot runs diagnose behavior. People decide whether the result is fun.

## Build 8 · Restore the fight and reward a flank

[Build 8 results](../Benchmarks/Results/Build8.md) record the implemented
rules and evidence. The text below preserves the original proposal. The
automated comparison uses both armor rules with the same starts. Human
judgment of corner hits, two-Mac play and rematch choices is still open.

### 8.1 · Reproduce the problem before tuning it

- [x] Turn the isolated probes into repeatable test and benchmark fixtures.
  Start with River Valley, seed 1, swapped starts, Scout in slot 3. At
  15 HP it tries to escape through the east edge for nearly the entire match.
  Add a second fixture for a blocked patrol, plus an intentional ambush.
- [x] Replay the [48 original matchups](../Benchmarks/Results/Build7BotRounds.csv)
  on the baseline and candidate. Report quiet time, first sighting, longest
  failed movement request, time in contact, gun deaths, uses of each tool,
  defenses, contests, draws and scoreless rounds by map and starting side.
  Keep the original definition of quiet time. Review paths for purposeless
  circling or firing that could make a bad bot look active.
- [x] Capture a matched performance sample with the old workload and add a
  second workload with four busy tanks. Keep both for later comparisons.

### 8.2 · Make movement and retreat reliable

Work in [bot decisions](../Sources/Game/TankArenaBotAI.swift),
[pathfinding](../Sources/Game/TankArenaPathfinding.swift) and
[simulation](../Sources/Game/TankArenaSimulation.swift).

- [x] Measure progress toward the next waypoint from actual positions. Allow
  for acceleration, hull turns and deliberate stops. When movement is blocked,
  brake, reverse or turn, then pick a reachable alternative with hull clearance.
  Reject off-map destinations and failed straight-line routes. Bound search
  work per tick and stagger retries.
- [x] End repeated retreat. Remember the last observed repair, seek cover
  out of the line of fire, or set a short ambush when repair is unavailable.
  Reassess when safe, even below the old health threshold. Retire stale
  threats and skip inaccessible patrol points. Distribute opening routes
  across the three crossings to avoid crowding one waypoint.
- [x] In the Scout test, require the bot to recover or choose a valid position.
  Test walls, corners, narrow bridges, other tanks blocking a lane, a destroyed
  barricade, no visible repairs and all hull sizes. A bot must never teleport.

### 8.3 · Give each opponent a recognizable tactic

| Class | What it should do during a reload | What a player can exploit |
|---|---|---|
| Scout | Break sight with smoke, take a side road, then look for rear armor | Watch the exit or mine the shortcut |
| Vanguard | Use radar after losing contact, hunt a visibly wounded rival, cover a retreat | Bait the scan, wait for it to expire or change approach |
| Juggernaut | Present its nose, reverse into cover and call artillery on a defender | Draw the shot, heed the blast warning and flank during its 10 s reload |

- [x] Keep bot reaction delays. Give bots the same visibility, inventory,
  cooldowns and ability checks as humans. Remember sightings without tracking
  hidden motion or health. Ensure that placing an unseen mine cannot change
  a bot's route choice. Verify radar, smoke and gun sight rules against their cues.
- [x] Mine a pursued route only with room to escape. Evaluate all six
  pickups against actual need and travel risk. Check ammo during reload,
  healing when hurt and avoiding self-detonation. Include scenarios where
  keeping a charge or passing a case is the right move.
- [x] Fight for guns from cover. The current bot defense wait is **3 s**,
  shorter than the **5 s** rebuild. Plan through the rebuild, move within
  five tiles, accumulate **30 s** of defense, contest a visible rival or abandon
  a losing position. Deathmatch still rewards kills and lists defenses
  separately. Reconsider gun tuning only after rerunning the comparison.

### 8.4 · Make the impact point count

[Build 7 already rewards directional hits](../Benchmarks/Results/Build7Combat.md#direct-hits).
The current front, side and rear multipliers are **0.75× / 1.00× / 1.25×**.
A close Vanguard deals **24 / 32 / 40 HP**. Against another full-health
Vanguard that means [five, four or three hits](../Benchmarks/Results/Build7Combat.md#how-much-is-a-flank-worth).
Getting behind the target saves two reloads. The missing distinction is
where a shot lands along the same side.

- [x] Preserve the 864-shot matrix and three offset shots as regression
  fixtures. In a test variant, project the first shell contact relative to
  the target center onto the target's forward hull axis at impact. Divide by
  the collision radius and clamp to −1 at the rear and +1 at the nose.
  Interpolate from side armor at zero to the configured end multiplier.
  Use the existing collision volume, independent of turret orientation.
- [x] Apply **one** armor multiplier after existing boost and distance
  calculations. Keep current rounding, shield behavior, shell range and
  solid cover. Use the same rule for direct hits from tanks and guns.
  Keep mine, artillery, blast pickup and structure damage separate.
- [x] Compare the two rules on identical shots. With today's 0.68-tile hit
  radius, a close Vanguard broadside at +0.60 / 0 / −0.60 tile should change
  from **32 / 32 / 32** to approximately **25 / 32 / 39**. Centered nose and
  rear shots should still give 24 and 40. Preserve the five-, four- and
  three-hit results on centered shots. Check glancing hits, mirrored
  sides, rotating hulls, reversed travel, moving targets, falloff, boosts,
  protection and lethal hits. Verify both peers agree with the host.
- [ ] Play both versions with the same tanks and swapped starts. Prefer the
  continuous rule if players can deliberately protect the nose and exploit
  the rear. If the circular contact feels misleading at corners, retain the
  proven sectors while testing a hull-shaped contact model separately.

### 8.5 · Explain every shot

- [x] Extend the existing barrel dot and reload arc. End the projected line
  at the first **currently visible** solid obstruction and mark it with a
  distinct shape. Leave unknown space uncertain and preserve blind fire.
- [x] Make armor strikes, masonry, protected hits and blocked shots sound
  and look different. Give the victim a brief hull-relative hit mark. For a
  confirmed, visible target show the shooter a short front, side or rear cue
  derived from the same impact coordinate that determined damage.
  Do not leak hidden enemies, mine positions or unseen damage by sound,
  HUD, replay or network metadata.
- [x] Today's damage event lasts one tick and goes to the victim. Give each
  permitted cue a short-lived host event ID. Repeat across snapshots,
  deduplicate, expire on life or match change, and test loss, reordering,
  occlusion and multiple impacts in one tick. Never classify an area blast
  as a side strike from its legacy label.
- [x] Layer breech, shell loading, ready click, class-specific recoil, heavy
  report and ground response onto existing sounds and effects. Time them
  from authoritative reload progress, including an ammo pickup. Keep a quiet
  option, reduced motion and a clear visual equivalent. Add a short training
  lane for blocked shots and front-versus-rear hits.

### 8.6 · Remove hitches under load

- [ ] Profile the busy match separately from deployment. For a missed frame,
  line up Swift sends, Godot reads, CPU work, Metal work and presentation.
  Correct the stage that actually blocked, then repeat the same scene.
- [x] On small-bridge entry, time scene creation and material setup separately.
  Compare reuse of prepared resources with splitting expensive setup across
  the deployment screen. Count retained memory as well as saved milliseconds.
  The earlier threaded loading experiment was slower. Keep the faster
  current path as the comparison.
- [ ] Compare allocations before warmup, after settling and after repeated
  switches. Cap any growing cache, release stale scene references and pool
  transient effects where the measurements justify it. Recheck full-screen
  performance with normal and reduced effects.

Three normal match pairs and two sets of 40 deployments are recorded in
[the measurement report](../Benchmarks/Results/Build8.md#release-measurements).
Two late render delays still lack a cause. The four-tank simulation ran
through the entire test window. The separate graphics runs changed size
and were excluded. Foreground and fullscreen measurements remain open.

**Build 8 exit.** Target under **10%** quiet bot time from 55.2% over the
same 48 rounds. Remove repeated edge failures, demonstrate every class tactic
in a controlled encounter and check that opponents still allow a deliberate
opening. Review the 21 draws and eight scoreless games against the new
results. Do not shorten reloads to reach the kill limit. Pass the performance
and multiplayer checks below.

## Build 9 · Hold the Crossing

Build one short duel first. Use the existing River Valley **Old Crossing**
approaches for a local opponent and an online friend. Preserve the standard
River Valley layout for existing modes.

1. **Choose the fight.** Offer one human versus one bot or exactly two humans.
   Add the mode and allowed seats to the lobby, matchmaking, host/client slot
   filling, compatibility check, ready state, map fingerprint and match start.
   The current four-slot fallback must not add two extra bots. A rules change
   resets readiness. Show the mode and objective before deployment.
2. **Build a contested approach.** Place one marked neutral gun off the
   bridge deck with equally usable firing positions, a screened flank,
   a mineable route and an ammo case just outside the ring. Keep the road
   traversable for a Juggernaut. Check travel time, initial sight lines and
   gun fire from both spawns. The objective marker is public. Hidden tanks,
   unseen gun health and private hold progress stay hidden.
3. **Win the crossing.** Last damaging shot captures the gun. Allow five
   seconds to rebuild. Award victory at 900 holding ticks within five tiles.
   Pause on death, departure or a visible challenger in the ring. Resume
   on return, reset on takeover. Resolve combat before the final tick.
   Kills create breathing room and never end this mode. Start with a
   five-minute cap and a draw if nobody secures it. Test whether players
   disengage at the end before considering overtime.
4. **Teach the decision.** Show one objective sentence, a field-map marker,
   a readable boundary, rebuild progress and a clear reason for a paused
   timer. Give the attacker a route back into the fight. Make the end card
   explain the winning hold. Offer a one-action rematch with swapped starts.
5. **Keep both Macs in agreement.** Carry the authoritative objective,
   results and end reason through full and dynamic snapshots, validation,
   state resynchronization and reliable final delivery. Check late packets
   from a previous round, a takeover on tick 899, smoke and radar contests,
   and a disconnect during the winning hold.

**Build 9 exit.** Finish solo and online rounds from both banks. Verify a
capture, defense, denial, successful recapture, timeout and two rematches.
Ask both players to identify why the timer stopped. Compare the rematch
choice with a regular kill match before expanding the mode.

## Build 10 · Let the battlefield tell the story

| Order | Work | Acceptance |
|---|---|---|
| 10.1 · Vehicles | Add hot exhaust, barrel smoke, damage-dependent smoke, burning wrecks, scorch marks and persistent tread scars. Keep wrecks cosmetic initially. | A player can distinguish a wreck from a live tank. Wrecks never silently block movement, shells, vision or respawns. |
| 10.2 · Destruction | Author upright, broken and fallen trees plus intact, damaged and breached building sections in Blender. Start with one tree line and one farm wall. Bind them to Swift terrain changes. | A fallen tree changes concealment and a breach changes collision only when the host says so. Update navigation, minimap, remembered terrain and resync together. Test both hull extremes. |
| 10.3 · Atmosphere | Add foliage response, dirt, sparks and localized blast motion. Make dawn, dusk and rain presets using the same aim geometry. Give each a reduced-effects setting. | Tanks, shots, mines visible to their owner, supply cases and objective rings remain readable across zoom levels. Cosmetics confer no visibility advantage. |
| 10.4 · Cinematic replay | Record a bounded rolling buffer of the local player's permitted states and events. After the match, reconstruct the decisive sequence with a wider establishing shot, impact close-up, slow motion, and a skip or rematch action. | The replay cannot expose unrevealed mines or tanks, change the result, delay rematch or grow without bound. Check immediate exit, missing history, mirrored starts, terrain changes and repeated playback. |

Design the replay event format alongside 8.5 and add the winning hold in
Build 9. Use the normal 3D assets and camera for playback. Pool effects,
limit simultaneous debris, lights and decals, and retire the oldest scars
first. Keep large map destruction away from required routes until verified.
Retest after every layer so an expensive effect can be isolated.

**Build 10 exit.** Compare captured scenes at the same camera and resolution
in normal and reduced effects. Test visibility and collision before and
after destruction, then run the worst simultaneous blast, weather and
replay sequence through the performance checks.

## Build 11 · More ways to play

Use the mode selection and result handling proven in Build 9. Add one mode
at a time on existing maps before changing the terrain.

- [ ] **Territory.** Two to four tanks contest the four guns. As an initial
  rule, each rebuilt, owned gun earns one point every five seconds. Stop
  accrual while rebuilding. Resolve simultaneous awards together. First to
  60 or highest after eight minutes wins. A top tie is a draw. Display public
  totals and keep unseen individual gun changes private. Bots choose whether
  to hold, recapture or cut off the leader. Check early leads, comeback
  routes, simultaneous thresholds and score agreement.
- [ ] **Last Tank Standing.** Start with two lives per tank and scarce
  repairs. Elimination ends respawning, clears that tank's mines and returns
  its guns to neutral. The last remaining contender wins. Simultaneous final
  losses draw. At an eight-minute cap, compare lives remaining, then draw
  on a tie. Keep eliminated views limited to information already allowed.
  Test mutual destruction, pending projectiles, camping, disconnects and
  bot replacement without granting an extra life.
- [ ] **Additional maps.** Prototype a rail yard with breakable sight lines
  and a coastal depot with exposed causeways. These are suggested themes.
  Start with simple geometry, test three distinct routes, cover spacing,
  heavy-hull clearance, objective access, supply fairness and opposing starts.
  Finish the art on layouts that play well. Publish supported modes for each
  field and validate every map/rules combination before enabling it.
- [ ] **Liveries, insignia and victory markings.** Offer curated cosmetic
  choices with local persistence, a lobby preview and validated identifiers
  on the wire. Preserve player color, class silhouette, hit volume
  and contrast under every preset. Fall back to a standard finish if a
  choice is unavailable. Cosmetic progress never changes combat strength.

**Build 11 exit.** Complete every supported mode on its enabled maps in solo
and multiplayer. Exercise two-, three- and four-seat matches where available.
Compare results, sides, fog, disconnections and rematches. Decide which
rules to keep from observed repeat play and feedback on fairness.

## Performance, multiplayer and human testing

Run these checks alongside the feature work, beginning in Build 8. Use
the [benchmark procedure](../Benchmarks/LongMatchMatrix.md) with Build 7's
**24-tile** camera for direct comparisons. Separate simulation cadence,
snapshot delivery, submitted frames, displayed frames and network replies.

| Test | Procedure and initial target |
|---|---|
| Match pacing | On the reference Mac, run three alternating baseline/candidate pairs per workload, each with 30 s warmup and 10 min measured. Keep 30 simulation ticks/s and 15 fresh local states/s under ordinary load. Track extra action replies separately. At 1080p aim for 60 displayed frames/s, p99 frame intervals under 25 ms and no unexplained in-match pauses over 100 ms. |
| Late pause | The one 176 ms interval coincided with a 204 ms decode gap while Swift sent on time. Trace the full match, especially minute ten, across the bridge, Godot main thread, resource work, Metal and compositor. Capture a rolling trace around hitches. Record an unresolved cause if it cannot be reproduced. |
| Field switches | Repeat 40 deployments between River Valley, Canyon Pass and the small bridge. All 11 previous long frames were on small-bridge entry. Time loading, scene creation, material assignment and first draw separately. Aim for no switch frame over 50 ms and preserve a request-to-draw p95 at or below 75 ms. |
| Memory and energy | Measure Godot and Swift separately across ten-minute battles, a full strategic match, 40 switches and repeated replays. Compare resident and physical memory, textures, buffers, node counts and energy. The reference Godot footprint leveled near 1,200 MiB in battle and 1,400 MiB during switches. Investigate early growth, sustained growth after warmup or a matched median increase over 5%. Confirm on a base Apple Silicon Mac and in native fullscreen. |
| Inputs and latency | Repeat the 444 local taps and three pairs of steering sequences. Preserve roughly 16 ms median first submitted turn frame on the reference setup. Require a single outcome per tap. Run fire, ability and mine tests at 0/60/120 ms RTT with 0/1/5% loss, forced drops, reordering and blackout. Reject stale actions. Record p50/p95 reply latency, snapshot age and visible corrections separately for host and guest. |
| Live reliability | Use the [two-Mac checklist](../Distribution/README.md#two-mac-acceptance-record) on matching signed builds with distinct Game Center accounts. Alternate hosting. Test invites, mismatch blocking, match end, side swap, host loss, client-to-bot handoff, sleep/wake, window focus, Dock and second display. Require matching results, no hidden information leaks, duplicate actions or stuck controls. |

**Human test.** Start with one experienced and one new player. Rotate
classes, hosts, starting sides and the order of the existing and proposed
rules. Let each player find a battle, take a gun, use a mine and supply,
and explain a hit without coaching. Record first contact, confusing deaths,
time spent looking for opponents and voluntary rematches. Ask “What would
you try next round?” Collect the answer before suggesting changes. Report
the sample size and keep observations separate from automated results.

## Where the changes belong

| Area | Starting points and responsibilities |
|---|---|
| Rules, damage and objectives | [Simulation](../Sources/Game/TankArenaSimulation.swift), [armor math](../Sources/Game/TankArenaCombat.swift), [tuning](../Sources/Game/TankArenaConfig.swift) and [snapshot types](../Sources/Game/TankArenaTypes.swift). Compute the outcome once on the host, then filter it for each player. |
| Modes and multiplayer | [Lobby](../Sources/App/TankArenaLobbyState.swift), [map and rules compatibility](../Sources/Game/TankArenaMapSelection.swift), [messages](../Sources/Game/TankArenaNetworkMessages.swift), [session](../Sources/Game/TankArenaNetworkSession.swift) and [match driver](../Sources/Godot/TankArenaMatchDriver.swift). Update validation, readiness and results with every wire change. |
| Hit feedback and playback | [Bridge](../Sources/Godot/GodotMatchBridge.swift), [live battlefield](../GodotGame/battlefield.gd), [match instruments](../BridgeStudy/Godot/match_sights.gd) and [effects](../GodotGame/effects.gd). Use only information available to that player at the time of the event. |
| Layout and art | [Swift layout](../Sources/Game/Crossing.swift), [field definitions](../BridgeStudy/Art/fields.json), [Blender sources](../BridgeStudy/Art), [field builder](../BridgeStudy/Godot/fields.gd) and [scene loading](../BridgeStudy/Godot/valley.gd). Compare the exported geometry with authoritative terrain at every scale. |
| Regression coverage | [Swift tests](../Tests), [Godot tests](../GodotGame/tests), [playable measurement runner](../Benchmarks/scripts/run_playable.py) and [content fingerprints](../Scripts/content_manifest.py). Keep experiments and their logs outside the release bundle. |

## Delivery order and release checks

1. **First change.** Commit reproducible baseline scenarios and assertions
   before behavior changes. Then isolate movement recovery, class tactics,
   armor comparison, feedback and measured performance fixes into separately
   reviewable changes. Compare each against the baseline. Bring the preferred
   armor rule and the HUD into the same candidate.
2. **Build and verify.** Generate with `xcodegen generate` and use the
   `Incursion2` scheme with dedicated DerivedData. Run
   `bash Scripts/verify.sh --derived-data DerivedData/Verification`.
   Add targeted Swift, Godot and packet tests with each feature. Preserve
   compatibility checks for maps, roster, rules, new event types and content.
   Verify active Godot scenes and Blender exports together.
3. **Prove the package.** After a reviewed merge and green CI, archive a
   clean export of the merged tree. Check the version, bundle identifier
   `com.welshofer.incursion2`, Game Center entitlement, signed helper,
   both Godot packs and content/rules fingerprints. Launch the packaged
   build into The Crossing and check one scored match. Follow the
   [TestFlight procedure](../Distribution/README.md#sign-for-testflight).
4. **Verify delivery.** Check the exact version in **Mac Playtest** and
   **Friends Playtest**. Record upload, external review, availability and
   actual installation separately. Verify the installed build on both Macs
   before accepting multiplayer results. Preserve a working fallback while
   review is pending. Record measured results, known issues and outstanding
   device checks before moving to the next milestone.
