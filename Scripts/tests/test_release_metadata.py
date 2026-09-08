import plistlib
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from release_metadata import apply_distribution_metadata, validate_versions


class ReleaseVersionTests(unittest.TestCase):
    def test_packaging_replaces_stale_capability_with_explicit_channel_capability(self):
        old = {"CFBundleVersion": "2", "IncursionGameCenterEnabled": True}
        for channel in ["local", "direct", "testflight"]:
            restored = plistlib.loads(plistlib.dumps(apply_distribution_metadata(old, channel)))
            self.assertEqual(restored["IncursionGameCenterEnabled"], channel == "testflight")
            self.assertEqual(restored["IncursionDistributionChannel"], channel)
            self.assertEqual(restored["CFBundleVersion"], "2")
        self.assertTrue(old["IncursionGameCenterEnabled"])

    def test_increment_rejects_old_app_and_accepts_rebuilt_app(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / "Incursion2.app"
            (app / "Contents").mkdir(parents=True)
            info = app / "Contents/Info.plist"
            info.write_bytes(plistlib.dumps({"CFBundleVersion": "1", "CFBundleShortVersionString": "0.1.0"}))
            expected = {"CFBundleVersion": "2", "CFBundleShortVersionString": "0.1.0"}
            with self.assertRaisesRegex(ValueError, "Stale app version"):
                validate_versions(app, expected)
            info.write_bytes(plistlib.dumps(expected))
            self.assertEqual(validate_versions(app, expected), expected)

    def test_marketing_version_and_unexpanded_settings_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            (app / "Contents").mkdir()
            info = app / "Contents/Info.plist"
            expected = {"CFBundleVersion": "1", "CFBundleShortVersionString": "0.1.0"}
            for actual in ["1.0", "$(MARKETING_VERSION)"]:
                info.write_bytes(plistlib.dumps(dict(expected, CFBundleShortVersionString=actual)))
                with self.assertRaises(ValueError):
                    validate_versions(app, expected)


if __name__ == "__main__":
    unittest.main()
