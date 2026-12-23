#!/bin/bash
# Archive locally by default. Upload only on an explicit second invocation.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
action="${1:-archive}"
if [[ ! "$action" =~ ^(archive|export|upload)$ || $# -gt 2 || ( "$action" != archive && -z "${2:-}" ) ]]; then
    echo "Usage: bash Scripts/testflight.sh archive [output-directory] | {export|upload} archive-directory" >&2
    exit 2
fi
dir="${2:-DerivedData/TestFlight/$(date +%Y%m%d-%H%M%S)}"
if [[ "$action" == archive ]]; then
    mkdir -p "$(dirname "$dir")"
    mkdir "$dir" || { echo "Choose a new archive directory." >&2; exit 1; }
fi
dir="$(cd "$dir" && pwd)"
archive="$dir/Incursion2.xcarchive"
app="$archive/Products/Applications/Incursion2.app"
if [[ "$action" == archive ]]; then
    xcodegen generate
    godot="${GODOT_EXECUTABLE:-$root/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot}"
    [[ -x "$godot" ]] || bash Scripts/install-godot.sh
    [[ "$("$godot" --version)" == 4.7.2.stable* ]] || { echo "Godot 4.7.2 required." >&2; exit 1; }
    bash Scripts/install-godot-templates.sh
    python3 -B - "$dir/TestFlight.plist" <<'PYTHON'
import plistlib, sys
from pathlib import Path
sys.path.insert(0, "Scripts")
from release_metadata import apply_distribution_metadata
info = plistlib.loads(Path("Sources/App/Info.plist").read_bytes())
Path(sys.argv[1]).write_bytes(plistlib.dumps(apply_distribution_metadata(info, "testflight")))
PYTHON
    xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Release \
        -destination 'generic/platform=macOS' -derivedDataPath "$dir/Build" \
        -archivePath "$archive" -allowProvisioningUpdates \
        CODE_SIGN_ENTITLEMENTS=Distribution/GameCenter.entitlements ENABLE_HARDENED_RUNTIME=YES \
        INFOPLIST_FILE="$dir/TestFlight.plist" INCURSION_TESTFLIGHT=YES \
        GODOT_EXECUTABLE="$godot" archive 2>&1 | tee "$dir/archive.log"
fi
[[ "$(plutil -extract ApplicationProperties.ApplicationPath raw "$archive/Info.plist")" == Applications/Incursion2.app ]]
codesign --verify --deep --strict "$app"
python3 -B - "$app" <<'PYTHON'
import plistlib, subprocess, sys
from pathlib import Path
sys.path.insert(0, "Scripts")
from content_manifest import validate_content
from release_metadata import project_versions, validate_versions
app = Path(sys.argv[1])
root = Path.cwd()
validate_content(root, app)
version = validate_versions(app, project_versions(root))
contents = app / "Contents"
info = plistlib.loads((contents / "Info.plist").read_bytes())
if (info.get("CFBundleIdentifier") != "com.welshofer.incursion2" or
    info.get("IncursionDistributionChannel") != "testflight" or
    info.get("IncursionGameCenterEnabled") is not True):
    raise SystemExit("Incorrect TestFlight identity or channel")
resources = contents / "Resources"
for item in ("AppIcon.icns", "crossing.png", "IncursionBattlefield.pck", "Crossing.pck",
             "GodotGame/layout.json", "GodotGame/fields.json", "GodotLicenses/GODOT_LICENSE.txt"):
    if not (resources / item).stat().st_size:
        raise SystemExit(f"Empty asset: {item}")
if (resources / "GodotRuntime").exists() or (resources / "GodotGame/project.godot").exists():
    raise SystemExit("Refusing to distribute an editor build")
def entitlements(path):
    command = ["codesign", "-d", "--entitlements", "-", "--xml", str(path)]
    return plistlib.loads(subprocess.check_output(command))
parent = entitlements(app)
helper = entitlements(contents / "MacOS/IncursionBattlefield")
for key in ("com.apple.security.app-sandbox", "com.apple.security.network.client",
            "com.apple.security.network.server", "com.apple.developer.game-center"):
    if parent.get(key) is not True:
        raise SystemExit(f"Missing {key}")
if helper != {"com.apple.security.app-sandbox": True, "com.apple.security.inherit": True}:
    raise SystemExit("Unexpected renderer sandbox entitlements")
print("Verified Incursion 2", version["CFBundleShortVersionString"], "build", version["CFBundleVersion"])
PYTHON
if [[ "$action" == archive ]]; then
    echo "Archive ready: $archive"
    exit 0
fi
python3 -B - "$dir/$action.plist" "$action" <<'PYTHON'
import plistlib, sys
from pathlib import Path
options = dict(method="app-store-connect", destination=sys.argv[2], teamID="QGNJVQUKK7",
               signingStyle="automatic", manageAppVersionAndBuildNumber=False, uploadSymbols=True)
Path(sys.argv[1]).write_bytes(plistlib.dumps(options))
PYTHON
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$dir/$action" \
    -exportOptionsPlist "$dir/$action.plist" -allowProvisioningUpdates 2>&1 | tee "$dir/$action.log"
