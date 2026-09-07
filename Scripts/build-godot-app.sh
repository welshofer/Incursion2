#!/bin/bash
set -euo pipefail
incursion_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$incursion_root"
xcodegen generate
xcodebuild -project Incursion2.xcodeproj -scheme Incursion2 -configuration Release \
    -derivedDataPath "$incursion_root/DerivedData" -destination 'platform=macOS' \
    CODE_SIGNING_ALLOWED=NO build
