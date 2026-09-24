# Incursion revival — September 6, 2026

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

The current native macOS app opens into River Valley, a 64 × 64 battlefield with four tanks, three crossings, ruined compounds, farm fields, woodland, destructible cover, and immovable obstacles. Matches end at ten kills or twelve minutes. Most kills wins at the time limit; equal leading kill counts are a draw. Solo play fills the other three slots with bots.

## Art and feedback

All active battlefield sprites and the title image are new. High-resolution sheets live in `Resources/Sprites/TankArena/Revival`; no old tank, terrain, pickup or explosion sprites are used by the arena renderer. The ground spans six simulation tiles before repeating, so physical cells do not become visible paving squares. Continuous masonry and narrow stone canal banks replace the isolated block walls.

Hull and turret sprites retain their proportions and have separate measured mount points. Exposed tread shoes animate on each side, including reverse and counter-rotation while pivoting. Color plus numbered labels identify players. Original synthesized cannon, impact, explosion, pickup, reload and mine effects use distance attenuation and stereo pan. Camera shake and extra smoke can be reduced, and volume can be changed in the pause menu.

## Current handling and gun tuning

The user's supplied MBT comparisons guided the relative weight and firing cadence. These are gameplay class settings, not claims to reproduce a particular real vehicle. Tile distances are game units, with no fixed conversion to meters.

| Setting | Light / Scout | Medium / Vanguard | Heavy / Juggernaut |
|---|---:|---:|---:|
| Top speed, tiles/second | 2.15 | 1.65 | 1.25 |
| Acceleration, tiles/second² | 0.40 | 0.28 | 0.20 |
| Time to top speed on ordinary ground | 5.4 s | 5.9 s | 6.3 s |
| Stationary hull pivot | 8 s | 10 s | 12 s |
| Turret traverse | 45°/s | 36°/s | 28°/s |
| Main-gun reload | 5 s | 7.5 s | 10 s |
| Ability | Smoke | Radar | Artillery |

Reverse is 62% of forward speed. Release brakes the tank without reversing its direction. Rounded collision contacts slide along walls and around corners. Bots drive and traverse their turrets through the same limits. Mouse and keyboard aiming use the same turret speed.

## Terrain

| Terrain | Tank movement | Shells | Sight |
|---|---|---|---|
| Crate barricade | Blocked | Stopped; cover is destructible | Clear over low cover |
| Foliage | Allowed, slower | Pass through | Conceals beyond close range |
| Masonry | Blocked | Stopped; interior cover is destructible | Blocked |
| Granite | Blocked | Stopped; indestructible | Blocked |
| Canal | Blocked | Pass across water | Clear |
| Bridge | Allowed | Pass | Clear |

Planting beside masonry combines concealment with hard cover. Local foliage fades to keep the player's own tank readable. Radar reveals through concealment; smoke hides sight lines. The minimap distinguishes foliage, water and hard obstacles.

## Fog of war

Unexplored ground is black. Previously observed terrain is dimmed, with its last-seen state preserved until it is scouted again. Current visual range is ten tiles, with masonry, granite, foliage and smoke obstructing sight. The minimap follows the same discovery rules. Nearby foliage remains readable while concealing tanks deeper inside it.

Enemies, pickups, shells and effects require current sight. Discovered pillboxes retain a static last-seen marker without reporting unseen ownership changes. Hollow orange minimap contacts are last-known positions that expire after five seconds; observing an empty former position clears its contact. Radar temporarily reveals its fifteen-tile circle, including through obstacles and smoke, then normal visibility resumes. Discovery persists through a tank's death and resets for a new match.

Hosts send each player only observed enemy tank states, with public standings carried separately. Bots use the same sight and smoke checks to acquire targets. Terrain layouts are still present in full network snapshots; the renderer preserves last-observed terrain changes. This is gameplay fog of war, not protection against a modified client inspecting map data.

## Controls

W/S drives forward/reverse; A/D turns the hull; the mouse aims; click or Space fires; E activates the class ability; M drops a mine; Tab toggles the minimap; Esc opens settings. Disable mouse aim for arrow-key turret control. Solo pauses in settings; online matches continue with local input released. The HUD shows armor, the main gun's progress and reload countdown, ability cooldown, mines, score and remaining time.

Your tank also shows a gold reload bar directly beneath its health bar, with a countdown while reloading and READY when the gun can fire.

Capture a neutral or enemy pillbox by shooting it until its health reaches zero. The player whose shot finishes it takes ownership. After five seconds it returns at full health and automatically targets opponents; another player can capture it the same way.

Press M to place a mine behind your tank. Each life starts with three mines, with a one-second cooldown between drops. Mines arm after about a third of a second and can damage their owner as well as opponents. If the space behind the tank is blocked, placement falls back to the tank's position.

## Networking and friends

The Play With Friends button uses Apple's native Game Center matchmaking dialog and accepted-invitation listener. Connected groups can rematch without rebuilding the Game Center match. The app now presents the authentication controller when Game Center requests it. See [Apple's matchmaking flow](https://developer.apple.com/documentation/gamekit/gkmatchmakerviewcontroller).

Clients interpolate authoritative snapshots rather than rewinding partial state. Reliable full snapshots recover terrain and interrupted streams. Match identifiers reject late packets from a previous round. Full simulation diagnostics use a stable little-endian FNV-1a checksum. Player views omit authoritative RNG and checksum state. Protocol version 4 and matchmaking group 3 require the updated battlefield build on every Mac.

**Online play has not been verified between two Macs.** Local validation uses an unsigned build; Game Center requires a configured, provisioned app and authenticated accounts. The Game Center entitlement is present, but this work does not configure App Store Connect or produce a signed/notarized distribution. Host migration is not implemented. Client controls currently include interpolation/network delay; prediction is deliberately absent until complete rollback state is supported.

## Build and validation

```sh
xcodegen generate
xcodebuild -project Incursion.xcodeproj -scheme Incursion -configuration Debug \
  -derivedDataPath /tmp/incursion-revival-derived -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO test
```

The local app is `/tmp/incursion-revival-derived/Build/Products/Debug/Incursion.app`.

The Debug build and all 27 tests passed on macOS with Xcode 26.6. A separate running preview confirmed the 64 × 64 River Valley map, black unexplored terrain, the fogged minimap, temporary radar reveal, and dimmed terrain after radar expires. Regression checks cover 64 × 64 map connectivity with hull clearance, impassable patrol destinations, restricted player/network views, smoke and radar visibility, foliage concealment, last-seen terrain and pillbox memory, and the fog mask.

Regression coverage includes map connectivity, hull corner sliding, reverse braking, turret/acceleration limits by class, complete main-gun reload cycles, distinct cover and concealment rules, shells crossing water while tanks cannot, tread direction during travel and pivots, snapshot interpolation, rematch packet identifiers, material atlas bounds, match completion/restart, existing fog regressions and long simulation invariants.

Historical Canal Crossing pacing: with slow-gun tuning and its denser map, three seeded all-bot matches completed the four-minute clock, with first kills around 17 seconds and 9–10 total player kills per round. Those results apply to the old 32 × 24 map; River Valley needs human pacing tests. The first rapid-fire prototype's two-minute results no longer describe the current tuning.

Older documents in this folder describe the previous prototype. The previous Canal Crossing map, legacy map editor, original sprite packs and procedural map generator remain in the repository, but the current app opens directly into the rebuilt tank game.
