#!/bin/bash
# Keep all imports, generated metadata and disposable Xcode input under DerivedData.
set -euo pipefail
study="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$study/.." && pwd)"
stage="$root/DerivedData/BridgeStudy/Stage"
game="$stage/GodotGame"
mkdir -p "$game/maps" "$game/assets/audio" "$game/models" "$stage/Sources" "$stage/Scripts"
rsync -a "$study/Godot/" "$game/"
cp -p "$study/Art/layout.json" "$study/Art/fields.json" "$game/"
cp -p "$root/GodotGame/maps/canyon_pass.json" "$game/maps/"
cp -p "$study/Tests/Study.gd" "$game/study.gd"
cp -p "$study/Models/"*.glb "$game/models/"
for texture in terrain-albedo-v2 terrain-normal-v2 armor-surface-atlas-v1; do
    cp -p "$root/GodotGame/assets/$texture.png"{,.import} "$game/assets/"
done
cp -p "$root/GodotGame/assets/audio/"*.wav* "$game/assets/audio/"
if [[ "${1:-}" = "--art" ]]; then exit 0; fi
python3 "$study/Host/stage.py"
