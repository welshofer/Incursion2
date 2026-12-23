#!/bin/bash
set -euo pipefail
incursion_root="$(cd "$(dirname "$0")/.." && pwd)"
incursion_godot="${GODOT_EXECUTABLE:-$incursion_root/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot}"
"$incursion_godot" --headless --editor --path "$incursion_root/GodotGame" --import
"$incursion_godot" --headless --path "$incursion_root/GodotGame" --script "$incursion_root/GodotGame/tools/author_models.gd"
# The playable tanks come from the field kit. Render the lobby from the same GLBs.
"$incursion_root/Benchmarks/.tools/bridge-art/env/bin/python" "$incursion_root/BridgeStudy/Art/portraits.py"
