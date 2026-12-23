#!/bin/bash
# Run after build.sh on a Mac with a signed-in graphical session.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cache="$root/DerivedData/BridgeStudy"
exe="$cache/Native/Build/Products/Release/The Crossing.app/Contents/MacOS/The Crossing"
export CROSSING_DIAGNOSTICS=1
export CROSSING_CAPTURE_DIR="$cache/Run-$(date +%Y%m%d-%H%M%S)"
export CFFIXED_USER_HOME="$cache/home" HOME="$cache/home"
mkdir -p "$CROSSING_CAPTURE_DIR" "$HOME"
python3 - "$exe" <<'PY'
import json, os, subprocess, sys
from pathlib import Path
out = Path(os.environ['CROSSING_CAPTURE_DIR'])
print(f"Testing The Crossing in {out}",flush=True)
proc = subprocess.Popen([sys.argv[1]], start_new_session=True)
try:
    proc.wait(timeout=126)
except subprocess.TimeoutExpired:
    import signal
    os.killpg(proc.pid,signal.SIGTERM)
    raise
assert proc.returncode == 0, proc.returncode
report = json.loads((out/'result.json').read_text())
print(json.dumps(report,indent=2))
assert report['ok'] and report['duel'] and report['reset']
assert report['marker']
if 'CROSSING_PATROL' in os.environ:
    assert report['patrol_distance'] > 15 and report['sighted_gold']
assert report['all_routes'] and report['paused_map'] and report['rounds'] >= 13
assert report['hit'] > 0 and report['heavy_hit'] > 0
assert 220 <= report['medium_start_ticks'] <= 225
assert 295 <= report['heavy_start_ticks'] <= 300
assert abs(report['stopped_x']) < 2 and report['heading_after_steer'] > -1.25
assert all((out/f'{frame}.png').is_file() for frame in
           ['range','crossing','traverse','shot','impact','reload','on-bridge','controls','juggernaut','duel',
            'river-map','bearing-map','bearing','river-mill','river-orchard','canyon-center','canyon-map','canyon-mine',
            'canyon-works','canyon-skirmish','original'])
log = Path.home()/'Library/Application Support/Incursion2/BridgeStudy/Logs/renderer.log'
if log.exists():
    text = log.read_text()
    (out/'renderer.log').write_text(text)
    assert 'ERROR:' not in text, text[-2000:]
PY
