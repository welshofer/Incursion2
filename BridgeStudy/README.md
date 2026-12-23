# The Crossing

The main [Incursion 2 app](../README.md) now starts on this bridge. Its full
matches use these models and shaders with three vehicles, capturable turrets,
power-ups and mines. In that app **M** drops a mine, **Tab** opens the field
map and **T** changes tanks during Free Drive.

The instructions below cover the original two-vehicle study. Its controls and
isolated simulation remain available for comparing the artwork.

The standalone Apple silicon demo starts on the middle bridge in River Valley, facing a stationary Juggernaut. On macOS 15 or later, double-click **Play The Crossing.command** or the built **The Crossing.app**. It includes Godot. Blender is only needed to edit the models.

## Battlefields

| Key | Battlefield | North | Center | South |
| --- | --- | --- | --- | --- |
| 1 | River Valley, 64 × 64 | Mill Bridge, timber trestle | Old Crossing, riveted steel | Orchard Road, stone causeway |
| 2 | Canyon Pass, 64 × 64 | North Works, quarry rails | Red Cut, water tower | Miner’s Gate, mine headframe |
| 3 | The Crossing, 28 × 22 | | Original bridge range | |

**M** pauses the round and opens the field map. The chart faces north. The white outline shows what the camera frames, the arrow points along the hull, and the thin white line points down the barrel. The chart shows terrain, remembered changes to cover and currently visible tanks. It never tracks an opponent through the fog.

Click the map to place a personal marker, then press **M** to resume and follow the gold bearing. Right-click the open map or click the same point again to clear it. Markers also clear on arrival or restart. The map buttons on the right start a fresh round. You can select a route with the arrow keys and Enter. Changing the map or route preserves your tank class and mode.

## First drive

Move the mouse onto the red tank. The ring shows your request and the gold dot shows where the barrel points at that distance. Wait for the dot to enter the ring, then click once. Advance onto the bridge while the cannon reloads. The small chevron in front of the hull shows the direction of travel. Press **Tab** to try the same shot from the east bank. Press **B** when you want a fight. The large maps have three computer opponents. The small bridge has one. All fight for themselves.

| Input | Action |
| --- | --- |
| W / S or up / down | Drive or reverse |
| A / D or left / right | Steer the hull |
| Mouse or Q / E | Train the turret |
| Click or Space | Fire one round along the current gun direction |
| Tab | Restart as the other tank |
| B | Switch between the practice range and skirmish or duel |
| 1 / 2 / 3 | Restart on River Valley, Canyon Pass or The Crossing |
| M | Open the field map or resume |
| N | Restart at the next route on a large map |
| R | Reset the current encounter |
| Wheel or + / − | Zoom |
| 0 | Restore the opening zoom |
| F | Toggle the instruments for a clean view |
| H / P | Show controls or pause |
| Esc | Resume when paused, otherwise quit |

The Vanguard reloads in **7.5 s** and the Juggernaut in **10 s**. Both use Incursion 2's acceleration, turn rate, turret traverse, armor and projectile rules. The range removes initial spawn protection so the first shot counts. Skirmish and Duel use the normal short-match victory rules and spawn protection. The 28 × 22 range occupies the center of the same 64 × 64 simulation. There are no pickups, pillboxes, mines, special ability controls or Game Center sessions in this demo.

## Build and verify

Run these from the Incursion 2 repository root with Xcode, XcodeGen, Python 3 and the pinned Godot 4.7.2 runtime available. Run `bash Scripts/install-godot.sh` once if the runtime is missing, or point `GODOT_EXECUTABLE` at a local binary.

```bash
bash BridgeStudy/build.sh
open "DerivedData/BridgeStudy/Native/Build/Products/Release/The Crossing.app"
```

The build generates a separate Incursion2 Xcode project and Release app under `DerivedData/BridgeStudy`, signs it for local use and runs the Swift checks. Run the build again after changing art or code. The launcher builds on demand if the app is missing.

```bash
bash BridgeStudy/test-play.sh
```

Use a graphical Mac session. The test launches the bundled runtime, drives, fires from both banks, uses the tactical map by mouse and keyboard, visits all six starts, runs skirmish, returns to the old bridge and switches back. It exits automatically. Add `CROSSING_PATROL=1` to the environment to drive from the center to the mill without restarting and verify that the visible roster changes along the way. Screenshots and a JSON result go into the printed run directory. To capture game video with its own audio, run the test with `CROSSING_RECORD=1`, then use `python3 BridgeStudy/Tests/movie.py "<run directory>" "<output file>.mp4"` with FFmpeg installed. Allow a few GB for intermediate frames.

## Editable models

Open `Models/The Crossing.blend` in Blender 4.5 and press F12 for the Cycles view. The terrain texture is packed. The shipped glTFs are `vanguard.glb`, `juggernaut.glb` and `crossing.glb`. The Blender scene contains the physical set. Godot adds moving water, foliage cutaways, fog of war, lighting, sound, effects and instruments.

Open `Models/Field Kit.blend` for the large maps. Each assembly is a direct child of **Landscape**, laid out as an editable reference sheet. Keep the root names and local origin of each assembly. The host reads the Incursion 2 layouts, adapts the approaches, and places the solid footprints in `../Sources/Game/Crossing.swift`. The route positions and landmark anchors live in `Art/fields.json`. Godot builds the landscape from the resulting grid using `Models/field-kit.glb`. Move prop geometry in Edit Mode and preserve the **Pigment** layer.

Keep each vehicle's **Hull**, **Turret** and **Recoil** pivots, named materials and **Pigment** vertex colors intact. One Blender unit represents one tile. Blender +Y is north. The host and the art generator read `Art/layout.json`. Changes to cover position, river width or drivability must also be reflected in that layout and checked against Swift collision.

After saving edits, use Blender's scripting runtime to export from disk. The script resets the vehicle poses in memory for export and leaves the saved Blend intact.

```bash
blender --background --factory-startup --python-exit-code 1 --python BridgeStudy/Art/export_edits.py
CROSSING_BLEND="$PWD/BridgeStudy/Models/Field Kit.blend" \
  blender --background --factory-startup --python-exit-code 1 --python BridgeStudy/Art/export_edits.py
bash BridgeStudy/build.sh
```

The original authoring scripts can also recreate the whole scene. Use a separate output folder to preserve hand edits.

```bash
CROSSING_MODELS="$PWD/DerivedData/BridgeStudy/RebuiltModels" \
  blender --background --factory-startup --python-exit-code 1 --python BridgeStudy/Art/author.py -- --render
CROSSING_MODELS="$PWD/DerivedData/BridgeStudy/RebuiltModels" \
  blender --background --factory-startup --python-exit-code 1 --python BridgeStudy/Art/field_kit.py
```

When terrain, routes or scenery change, run `bash BridgeStudy/refresh-charts.sh` in a graphical session. It builds the isolated host, writes the authoritative grid fixtures, renders a north-up view of each battlefield without vehicles or destructible cover, then bundles the charts. The app adds remembered cover and visible tanks live.

The main game's Scout, mine, rotating turret and supply case are in
`Models/Field Equipment.blend`. To regenerate those four exports from the
original authoring code in a separate directory, use the same output variable.

```bash
CROSSING_MODELS="$PWD/DerivedData/BridgeStudy/RebuiltModels" \
  blender --background --factory-startup --python-exit-code 1 --python BridgeStudy/Art/combat.py
```

After installing revised vehicle GLBs in `BridgeStudy/Models`, refresh the
[main game's lobby portraits](../GodotGame/README.md#new-player-features-and-authored-content).
The icon source is `BridgeStudy/Art/icon.py`.

The scripts also run under the official Blender Python module. The local environment used here has Python 3.11, `bpy==4.5.3` and `numpy==1.26.4`. Its interpreter is `Benchmarks/.tools/bridge-art/env/bin/python`. It can run the authoring scripts directly. `CROSSING_BLEND` selects an alternate saved source, and `CROSSING_MODELS` selects the output directory.

## Boundaries

- The main app packages the scene as `Crossing.pck`. The standalone build uses `Host/stage.py` to stage its own entry point, log directory and bundle identifiers. Both builds share the same Swift deployment code. Only a local Crossing session accepts a change of deployment.
- `TankArenaMatchDriver` advances the simulation at 30 Hz. `GodotMatchBridge` sends the restricted player snapshot and visibility mask. The renderer interpolates visible poses. It does not decide collisions, damage or visibility.
- In the study, cover has 22 health and a shell's wall damage radius is 0.76 tiles. The shell stops at the tile boundary and wall damage is measured from the tile center. The stock 0.40 radius falls short on a direct edge hit. A square hit from the heavy breaks a bale on the second shot. These overrides live in `../Sources/Game/Crossing.swift`.
- The environment, vehicles and shaders were created for this study. The terrain and armor atlases and synthesized audio are existing Incursion 2 assets. The reference image is not used in the runtime.
- The standalone app is ad hoc signed. The Crossing is solo in both builds. Game Center multiplayer runs through **Play With Friends** in the signed Incursion 2 app.

## Match equipment and lobby artwork

The editable **Field Equipment.blend** contains the Scout, turret, destroyed
emplacement, mine and supply case with six relief badges. The transforms in
the Blender sheet spread parts apart for editing. Run the following scripts
with Blender 4.5's Python from the repository root to regenerate the original
models, render the three lobby portraits from their GLBs, or photograph the
Vanguard on the bridge for the app icon.

```sh
Benchmarks/.tools/bridge-art/env/bin/python BridgeStudy/Art/combat.py
Benchmarks/.tools/bridge-art/env/bin/python BridgeStudy/Art/portraits.py
Benchmarks/.tools/bridge-art/env/bin/python BridgeStudy/Art/icon.py
```
