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
run_godot_stage() {
    local log_path="$DERIVED_FILE_DIR/$1.log"
    shift
    if ! "$incursion_godot" --headless "$@" > "$log_path" 2>&1 ||
       /usr/bin/grep -Eq 'SCRIPT ERROR|Parse Error|ERROR:' "$log_path"; then
        cat "$log_path"
        exit 1
    fi
}
run_godot_stage godot-import --editor --path "$SRCROOT/GodotGame" --import
incursion_resources="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
mkdir -p "$incursion_resources/GodotGame"

# The standalone Crossing host already stages its own complete Godot project.
if [[ -d "$SRCROOT/BridgeStudy" ]]; then
    # A renamed script can leave a .gd.remap in an incremental pack and
    # override the match at load time. Export only from a fresh staging tree.
    crossing_stage="$(mktemp -d "$DERIVED_FILE_DIR/IncursionCrossing.XXXXXX")"
    trap 'rm -rf -- "$crossing_stage"' EXIT
    CROSSING_STAGE="$crossing_stage" bash "$SRCROOT/BridgeStudy/stage.sh" --pack
    run_godot_stage crossing-import --editor --path "$crossing_stage/GodotGame" --import
    run_godot_stage crossing-pack --path "$crossing_stage/GodotGame" --export-pack "macOS Runtime" "$incursion_resources/Crossing.pck"
fi
python3 "$SRCROOT/Scripts/build-content-manifest.py" "$incursion_resources/content-manifest.json"

if [[ "${INCURSION_TESTFLIGHT:-NO}" == YES ]]; then
    # Both native executables live in Contents/MacOS. The signed, sandbox-inheriting
    # template opens its namesake PCK and mounts the shared field art from Contents/Resources.
    incursion_helper="$TARGET_BUILD_DIR/$EXECUTABLE_FOLDER_PATH/IncursionBattlefield"
    : "${EXPANDED_CODE_SIGN_IDENTITY:?TestFlight archives need a signing identity}"
    run_godot_stage battlefield-pack --path "$SRCROOT/GodotGame" --export-pack "macOS Runtime" "$incursion_resources/IncursionBattlefield.pck"
    cp -R "$SRCROOT/GodotGame/maps" "$incursion_resources/GodotGame/"
    cp "$SRCROOT/BridgeStudy/Art/"{layout,fields}.json "$incursion_resources/GodotGame/"
    mkdir -p "$incursion_resources/GodotLicenses"
    cp "$SRCROOT/GodotGame/licenses/"*.txt "$incursion_resources/GodotLicenses/"
    cp "$SRCROOT/Benchmarks/.tools/macos_template.app/Contents/MacOS/godot_macos_release.universal" "$incursion_helper"
    /usr/bin/codesign --force --options runtime --sign "$EXPANDED_CODE_SIGN_IDENTITY" \
        --identifier "$PRODUCT_BUNDLE_IDENTIFIER.battlefield" \
        --entitlements "$SRCROOT/Distribution/Helper.entitlements" "$incursion_helper"
    exit 0
fi

mkdir -p "$incursion_resources/GodotGame/.godot" "$incursion_resources/GodotRuntime/Godot.app/Contents/MacOS"
rsync -a --delete --exclude='.godot' --exclude='.gitignore' "$SRCROOT/GodotGame/" "$incursion_resources/GodotGame/"
if [[ -d "$SRCROOT/BridgeStudy" ]]; then
    cp "$SRCROOT/BridgeStudy/Art/"{layout,fields}.json "$incursion_resources/GodotGame/"
fi
rsync -a --delete "$SRCROOT/GodotGame/.godot/imported/" "$incursion_resources/GodotGame/.godot/imported/"
for incursion_cache in uid_cache.bin global_script_class_cache.cfg; do
    if [[ -f "$SRCROOT/GodotGame/.godot/$incursion_cache" ]]; then
        cp "$SRCROOT/GodotGame/.godot/$incursion_cache" "$incursion_resources/GodotGame/.godot/"
    fi
done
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
