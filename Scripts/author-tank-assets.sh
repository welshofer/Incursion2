#!/bin/bash
set -euo pipefail
incursion_root="$(cd "$(dirname "$0")/.." && pwd)"
incursion_godot="${GODOT_EXECUTABLE:-$incursion_root/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot}"
"$incursion_godot" --headless --editor --path "$incursion_root/GodotGame" --import
"$incursion_godot" --headless --path "$incursion_root/GodotGame" --script "$incursion_root/GodotGame/tools/author_models.gd"
# Preview export needs a real Metal render context, unlike the geometry bake.
"$incursion_godot" --path "$incursion_root/GodotGame" --rendering-driver metal --script "$incursion_root/GodotGame/tools/author_tank_previews.gd"
