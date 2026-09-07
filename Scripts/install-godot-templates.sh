#!/bin/bash
set -euo pipefail
incursion_root="$(cd "$(dirname "$0")/.." && pwd)"
incursion_tools="$incursion_root/Benchmarks/.tools"
incursion_template="$incursion_tools/macos_template.app/Contents/MacOS/godot_macos_release.universal"
if [[ -x "$incursion_template" ]]; then
  incursion_version="$("$incursion_template" --version)"
  [[ "$incursion_version" == 4.7.2.stable* ]] || { echo 'Unexpected export-template version; reinstall the pinned template.' >&2; exit 1; }
  echo "$incursion_version"
  exit 0
fi
mkdir -p "$incursion_tools"
incursion_archive="$incursion_tools/Godot_v4.7.2-stable_export_templates.tpz"
curl --fail --location --retry 3 --output "$incursion_archive" 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz'
incursion_expected='f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011'
[[ "$(shasum -a 256 "$incursion_archive" | cut -d ' ' -f 1)" == "$incursion_expected" ]] || { echo 'Export-template checksum mismatch.' >&2; exit 1; }
unzip -p "$incursion_archive" templates/macos.zip > "$incursion_tools/macos-template.zip"
ditto -x -k "$incursion_tools/macos-template.zip" "$incursion_tools"
chmod +x "$incursion_template"
"$incursion_template" --version
