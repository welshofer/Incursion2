#!/bin/bash
# Official archive pinned by SHA-256 from the Godot release asset metadata.
set -euo pipefail
incursion_root="$(cd "$(dirname "$0")/.." && pwd)"
incursion_tools="$incursion_root/Benchmarks/.tools"
incursion_version=4.7.2
incursion_digest=c58a24e31d720be9d62f60cb5627c4e695fb72f21b0cfe1bc9ccaa9a3b3ba63e
mkdir -p "$incursion_tools"
incursion_temp="$(mktemp -d "$incursion_tools/install.XXXXXX")"
trap 'rm -rf "$incursion_temp"' EXIT
curl --fail --location --retry 3 --output "$incursion_temp/godot.zip" \
  "https://github.com/godotengine/godot-builds/releases/download/${incursion_version}-stable/Godot_v${incursion_version}-stable_macos.universal.zip"
printf '%s  %s\n' "$incursion_digest" "$incursion_temp/godot.zip" | shasum -a 256 -c -
ditto -x -k "$incursion_temp/godot.zip" "$incursion_temp"
"$incursion_temp/Godot.app/Contents/MacOS/Godot" --version | /usr/bin/grep -q '^4\.7\.2\.stable'
rsync -a --delete "$incursion_temp/Godot.app/" "$incursion_tools/Godot.app/"
