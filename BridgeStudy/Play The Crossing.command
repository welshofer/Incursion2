#!/bin/bash
set -euo pipefail
study="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$study/.." && pwd)"
app="$root/DerivedData/BridgeStudy/Native/Build/Products/Release/The Crossing.app"
if [[ ! -x "$app/Contents/MacOS/The Crossing" ]]; then
    export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
    bash "$study/build.sh"
fi
exec /usr/bin/open "$app"
