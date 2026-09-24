#!/bin/bash
# Shared local/CI verification. Asset import happens in the native bundle build.
set -euo pipefail
incursion_root="$(cd "$(dirname "$0")/.." && pwd)"
incursion_derived="$incursion_root/DerivedData/Verification"
incursion_logs="$incursion_root/Benchmarks/.logs/verify"

usage() {
    echo "Usage: bash Scripts/verify.sh [--derived-data DIRECTORY] [--logs DIRECTORY]"
    echo "Paths are relative to the invoking directory. Logs use a new run directory."
    echo "GODOT_EXECUTABLE overrides the repository's pinned Godot 4.7.2 runtime."
}
fail() { echo "error: $*" >&2; exit 1; }
while [[ $# -gt 0 ]]; do
    case "$1" in
        --derived-data|--logs)
            [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || fail "$1 requires a directory"
            if [[ "$1" == --derived-data ]]; then incursion_derived="$2"; else incursion_logs="$2"; fi
            shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; fail "Unknown argument: $1" ;;
    esac
done

# Resolve paths before changing directory, including a caller's runtime override.
incursion_godot="${GODOT_EXECUTABLE:-$incursion_root/Benchmarks/.tools/Godot.app/Contents/MacOS/Godot}"
[[ -x "$incursion_godot" ]] || fail "Godot runtime missing: $incursion_godot. Run bash Scripts/install-godot.sh or set GODOT_EXECUTABLE."
incursion_godot="$(cd "$(dirname "$incursion_godot")" && pwd)/$(basename "$incursion_godot")"
for incursion_tool in xcodegen xcodebuild python3; do
    command -v "$incursion_tool" >/dev/null || fail "Required tool missing: $incursion_tool"
done
incursion_version="$("$incursion_godot" --version)"
[[ "$incursion_version" == 4.7.2.stable* ]] || fail "Expected Godot 4.7.2.stable; found $incursion_version"
mkdir -p "$incursion_derived" "$incursion_logs"
incursion_derived="$(cd "$incursion_derived" && pwd)"
incursion_logs="$(cd "$incursion_logs" && pwd)"
incursion_run="$(mktemp -d "$incursion_logs/run.XXXXXX")"
export GODOT_EXECUTABLE="$incursion_godot"
export PYTHONDONTWRITEBYTECODE=1
cd "$incursion_root"
printf 'status\tstage\tlog\n' > "$incursion_run/results.tsv"
printf 'Godot: %s\nDerivedData: %s\nLogs: %s\n' "$incursion_version" "$incursion_derived" "$incursion_run"

run_step() {
    local name="$1" check_godot="$2" status=0
    shift 2
    local log="$incursion_run/$name.log"
    echo "Running $name"
    "$@" > "$log" 2>&1 || status=$?
    if [[ "$check_godot" == yes ]] && /usr/bin/grep -Eq 'SCRIPT ERROR|Parse Error|ERROR:' "$log"; then
        [[ "$status" -ne 0 ]] || status=1
    fi
    if [[ "$status" -ne 0 ]]; then
        printf 'FAIL\t%s\t%s\n' "$name" "$log" >> "$incursion_run/results.tsv"
        tail -n 80 "$log" >&2
        fail "$name failed (status $status). Full log: $log; executed stages: $incursion_run/results.tsv"
    fi
    printf 'PASS\t%s\t%s\n' "$name" "$log" >> "$incursion_run/results.tsv"
    echo "Passed $name"
}

shopt -s nullglob
incursion_suites=(GodotGame/tests/*_tests.gd)
[[ ${#incursion_suites[@]} -gt 0 ]] || fail "No Godot regression suites found"
printf '%s\n' "${incursion_suites[@]}" > "$incursion_run/godot-discovered.txt"
: > "$incursion_run/godot-executed.txt"
incursion_xcode=(-project Incursion2.xcodeproj -scheme Incursion2 -configuration Debug
    -sdk macosx -derivedDataPath "$incursion_derived" -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO)

run_step generate no xcodegen generate
run_step build no xcodebuild "${incursion_xcode[@]}" build
for incursion_suite in "${incursion_suites[@]}"; do
    printf '%s\n' "$incursion_suite" >> "$incursion_run/godot-executed.txt"
    run_step "godot-$(basename "$incursion_suite" .gd)" yes \
        "$incursion_godot" --headless --path "$incursion_root/GodotGame" --script "${incursion_suite#GodotGame/}"
done
cmp "$incursion_run/godot-discovered.txt" "$incursion_run/godot-executed.txt" || fail "Godot suite coverage mismatch"
run_step python-packaging no python3 -B -m unittest discover -s Scripts/tests -p 'test_*.py' -v
run_step python-benchmarks no python3 -B -m unittest discover -s Benchmarks/scripts -p 'test_*.py' -v
run_step native-tests no xcodebuild "${incursion_xcode[@]}" test
echo "Verification passed: ${#incursion_suites[@]} Godot suites, both Python test collections and native tests."
echo "Executed stages and logs: $incursion_run/results.tsv"
