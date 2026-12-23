#!/bin/bash
# Refresh the terrain-only charts after changing Swift terrain or Blender scenery.
# Use a graphical Mac session. The final build bundles the resulting PNGs.
set -euo pipefail
study="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$study/.." && pwd)"
cache="$root/DerivedData/BridgeStudy"
export GODOT_EXECUTABLE="${GODOT_EXECUTABLE:-$root/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot}"
export CROSSING_FIXTURES="$cache/Fixtures"
unset CROSSING_AT CROSSING_SIGHT
mkdir -p "$CROSSING_FIXTURES" "$study/Godot/charts"
bash "$study/build.sh"
for field in river canyon; do
    export CROSSING_ANGLE="$field-1-atlas"
    export CROSSING_STILL="$CROSSING_FIXTURES/$field-$$.png"
    "$GODOT_EXECUTABLE" --path "$cache/Stage/GodotGame" --rendering-method forward_plus \
        --rendering-driver metal --audio-driver Dummy --resolution 1024x1024 \
        --quit-after 150 --script res://study.gd
    test -s "$CROSSING_STILL"
    mv "$CROSSING_STILL" "$study/Godot/charts/$field.png"
done
bash "$study/build.sh"
