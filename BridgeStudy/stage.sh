#!/bin/bash
# Keep all imports, generated metadata and disposable Xcode input under DerivedData.
set -euo pipefail
study="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$study/.." && pwd)"
stage="${CROSSING_STAGE:-$root/DerivedData/BridgeStudy/Stage}"
game="$stage/GodotGame"
mkdir -p "$game/maps" "$game/assets/audio" "$game/models" "$stage/Sources" "$stage/Scripts"
if [[ "${1:-}" == "--pack" ]]; then
    # The Mac game owns the session, controls and audio. Its art pack has
    # only shared scripts and assets, with no standalone simulator or probe.
    cp -p "$study/Godot/"{valley,fields,sights,match_sights,chart}.gd "$game/"
    rsync -a "$study/Godot/"{charts,shaders} "$game/"
    sed '/^run\/main_scene=/d' "$study/Godot/project.godot" > "$game/project.godot"
else
    rsync -a "$study/Godot/" "$game/"
fi
cp -p "$study/Art/layout.json" "$study/Art/fields.json" "$game/"
cp -p "$root/GodotGame/maps/canyon_pass.json" "$game/maps/"
cp -p "$root/GodotGame/export_presets.cfg" "$game/"
if [[ "${1:-}" != "--pack" ]]; then cp -p "$study/Tests/Study.gd" "$game/study.gd"; fi
cp -p "$study/Models/"*.glb "$game/models/"
# Keep each aerial lazy. Store the RGB pixels in the pack so returning to
# a field does not decompress a 1024 × 1024 image on the game thread.
for chart in river canyon; do
    if [[ ! -f "$game/charts/$chart.png.import" ]]; then
        printf '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=3\nmipmaps/generate=false\n' > "$game/charts/$chart.png.import"
    fi
done
for texture in terrain-albedo-v2 terrain-normal-v2 armor-surface-atlas-v1; do
    cp -p "$root/GodotGame/assets/$texture.png"{,.import} "$game/assets/"
done
cp -p "$root/GodotGame/assets/audio/"*.wav* "$game/assets/audio/"
if [[ "${1:-}" = "--art" || "${1:-}" = "--pack" ]]; then exit 0; fi
python3 "$study/Host/stage.py"
