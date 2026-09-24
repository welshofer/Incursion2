"""Disposable orchestration checks; no Xcode/Godot processes or project edits."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]


class VerifyRunnerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='verify-fixture-', dir=Path(__file__).parent)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for directory in ['Scripts', 'bin', 'GodotGame/tests', 'caller']:
            (self.root / directory).mkdir(parents=True)
        shutil.copy2(ROOT / 'Scripts/verify.sh', self.root / 'Scripts/verify.sh')
        for name in ['alpha_tests.gd', 'zulu_tests.gd', 'visual_capture.gd']:
            (self.root / 'GodotGame/tests' / name).touch()
        stub = '''#!/bin/bash
set -eu
name="$(basename "$0")"
printf '%s %s\\n' "$name" "$*" >> "$FIXTURE_ROOT/calls"
if [[ "$name" == godot && "${1:-}" == --version ]]; then
 echo "${FAKE_VERSION:-4.7.2.stable.official.fixture}"; exit 0
fi
if [[ "$name" == xcodebuild && "${!#}" == build ]]; then touch "$FIXTURE_ROOT/imported"; fi
if [[ "$name" == godot ]]; then
 [[ -f "$FIXTURE_ROOT/imported" ]] || exit 7
 case "${FAULT:-}" in
  exit) echo "fixture failed assertion"; exit 9 ;;
  parse) echo "SCRIPT ERROR: Parse Error: fixture"; exit 0 ;;
 esac
fi
if [[ "${FAULT:-}" == python && "$name" == python3 ]]; then echo 'fixture packaging failure'; exit 3; fi
if [[ "${FAULT:-}" == native && "$name" == xcodebuild && "${!#}" == test ]]; then echo 'fixture native failure'; exit 4; fi
'''
        for name in ['xcodegen', 'xcodebuild', 'python3', 'godot']:
            p = self.root / 'bin' / name
            p.write_text(stub)
            p.chmod(0o755)
        self.env = dict(os.environ, PATH=str(self.root / 'bin') + ':' + os.environ['PATH'],
                        GODOT_EXECUTABLE='../bin/godot', FIXTURE_ROOT=str(self.root))

    def run_runner(self, **environment):
        return subprocess.run(['bash', str(self.root / 'Scripts/verify.sh'),
                               '--derived-data', 'dedicated data', '--logs', 'logs'],
                              cwd=self.root / 'caller', env=dict(self.env, **environment),
                              text=True, capture_output=True, timeout=15)

    def assert_failure(self, expected, **environment):
        result = self.run_runner(**environment)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(expected, result.stderr)
        self.assertNotIn('Verification passed:', result.stdout)
        return result

    def test_success_runs_complete_collections_and_excludes_capture(self):
        result = self.run_runner()
        self.assertEqual(result.returncode, 0, result.stderr)
        run = next((self.root / 'caller/logs').glob('run.*'))
        self.assertEqual((run / 'godot-discovered.txt').read_text(), (run / 'godot-executed.txt').read_text())
        self.assertEqual(len((run / 'godot-executed.txt').read_text().splitlines()), 2)
        calls = (self.root / 'calls').read_text()
        self.assertNotIn('visual_capture', calls)
        self.assertIn('unittest discover -s Scripts/tests', calls)
        self.assertIn('unittest discover -s Benchmarks/scripts', calls)
        self.assertIn(str(self.root / 'caller/dedicated data'), calls)
        self.assertTrue(calls.splitlines()[-1].endswith(' test'))
        self.assertEqual(len((run / 'results.tsv').read_text().splitlines()), 8)

    def test_missing_runtime_exits_before_build(self):
        self.assert_failure('Godot runtime missing', GODOT_EXECUTABLE='../missing')
        self.assertFalse((self.root / 'calls').exists())

    def test_wrong_runtime_rejected(self):
        self.assert_failure('Expected Godot 4.7.2.stable', FAKE_VERSION='4.6.0.stable')
        self.assertFalse((self.root / 'imported').exists())

    def test_nonzero_godot_exit_rejected(self):
        self.assert_failure('fixture failed assertion', FAULT='exit')
        self.assertNotIn('python3', (self.root / 'calls').read_text())

    def test_zero_exit_parse_error_rejected(self):
        self.assert_failure('Parse Error: fixture', FAULT='parse')
        self.assertNotIn('python3', (self.root / 'calls').read_text())

    def test_python_failure_rejected(self):
        self.assert_failure('fixture packaging failure', FAULT='python')
        self.assertFalse((self.root / 'calls').read_text().splitlines()[-1].endswith(' test'))

    def test_native_failure_rejected(self):
        self.assert_failure('fixture native failure', FAULT='native')


if __name__ == '__main__':
    unittest.main(verbosity=2)
