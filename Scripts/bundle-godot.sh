#!/bin/bash
set -euo pipefail
: "${SRCROOT:?Xcode must provide SRCROOT}"
: "${TARGET_BUILD_DIR:?Xcode must provide TARGET_BUILD_DIR}"
: "${UNLOCALIZED_RESOURCES_FOLDER_PATH:?Xcode must provide the resource path}"
incursion_godot="${GODOT_EXECUTABLE:-$SRCROOT/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$incursion_godot" ]]; then
    echo "error: Godot 4.7.2 is missing. See GodotGame/README.md or set GODOT_EXECUTABLE."
    exit 1
fi
incursion_log="$TARGET_BUILD_DIR/godot-import.log"
"$incursion_godot" --headless --editor --path "$SRCROOT/GodotGame" --import > "$incursion_log" 2>&1
if /usr/bin/grep -Eq 'SCRIPT ERROR|Parse Error|ERROR:' "$incursion_log"; then
    cat "$incursion_log"
    exit 1
fi
incursion_resources="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
mkdir -p "$incursion_resources/GodotGame/.godot" "$incursion_resources/GodotRuntime/Godot.app/Contents/MacOS"
rsync -a --delete --exclude='.godot' --exclude='.gitignore' "$SRCROOT/GodotGame/" "$incursion_resources/GodotGame/"
rsync -a --delete "$SRCROOT/GodotGame/.godot/imported/" "$incursion_resources/GodotGame/.godot/imported/"
for incursion_cache in uid_cache.bin global_script_class_cache.cfg; do
    if [[ -f "$SRCROOT/GodotGame/.godot/$incursion_cache" ]]; then
        cp "$SRCROOT/GodotGame/.godot/$incursion_cache" "$incursion_resources/GodotGame/.godot/"
    fi
done
python3 "$SRCROOT/Scripts/build-content-manifest.py" "$incursion_resources/content-manifest.json"
cp "$incursion_godot" "$incursion_resources/GodotRuntime/Godot.app/Contents/MacOS/Godot"
cat > "$incursion_resources/GodotRuntime/Godot.app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Godot</string>
<key>CFBundleIdentifier</key><string>com.welshofer.incursion2.battlefield</string>
<key>CFBundleName</key><string>Incursion 2 Battlefield</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

# The helper has Incursion's bundle identity; re-sign its changed Info.plist for local execution.
/usr/bin/codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$incursion_resources/GodotRuntime/Godot.app"
