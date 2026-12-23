#!/bin/bash
set -euo pipefail
study="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$study/.." && pwd)"
output="$root/DerivedData/BridgeStudy"
export GODOT_EXECUTABLE="${GODOT_EXECUTABLE:-$root/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$GODOT_EXECUTABLE" ]]; then
    echo "Run bash Scripts/install-godot.sh at the Incursion 2 root first." >&2
    exit 1
fi
bash "$study/stage.sh"
cd "$output/Stage"
xcodegen generate
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Release \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath "$output/Native" \
    -quiet build GODOT_EXECUTABLE="$GODOT_EXECUTABLE"
app="$output/Native/Build/Products/Release/The Crossing.app"
test -x "$app/Contents/MacOS/The Crossing"
# A content-only rebuild can refresh Godot's resources without relinking the host.
# Sign the new local bundle after the helper has been signed by bundle-godot.sh.
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/The Crossing" --self-check
printf 'Ready to play\n%s\n' "$app"
