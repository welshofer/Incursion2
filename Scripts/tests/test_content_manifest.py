import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from content_manifest import build_manifest, validate_content


class ContentFreshnessTests(unittest.TestCase):
    def test_native_ui_fog_and_metadata_reject_old_app_but_docs_do_not(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            crossing = ["Sources/Game/Crossing.swift", "BridgeStudy/stage.sh",
                        "BridgeStudy/Art/layout.json", "BridgeStudy/Art/fields.json",
                        "BridgeStudy/Models/field-kit.glb", "BridgeStudy/Godot/crossing.gd"]
            files = crossing + ["Sources/Game/Rules.swift", "Sources/Renderer/Battlefield3DCamera.swift",
                     "Sources/Renderer/TankArenaFogModel.swift", "Sources/App/Lobby.swift",
                     "Resources/Portrait.png", "project.yml", "Incursion2.xcodeproj/project.pbxproj",
                     "Incursion2.entitlements", "GodotGame/project.godot", "GodotGame/export_presets.cfg",
                     "GodotGame/texture.png.import", "GodotGame/battlefield.gd.uid",
                     "Scripts/bundle-godot.sh", "Scripts/install-godot.sh",
                     "Scripts/build-content-manifest.py", "Scripts/content_manifest.py"]
            for name in files:
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("original")
            app = root / "app"
            manifest = app / "Contents/Resources/content-manifest.json"
            manifest.parent.mkdir(parents=True)
            original = build_manifest(root)
            manifest.write_text(json.dumps(original))
            for name in crossing + ["Sources/App/Lobby.swift", "Sources/Renderer/TankArenaFogModel.swift",
                         "project.yml", "Resources/Portrait.png", "GodotGame/texture.png.import",
                         "GodotGame/battlefield.gd.uid"]:
                with self.subTest(name=name):
                    path = root / name
                    path.write_text("changed")
                    changes_rules = name in ("Sources/Game/Crossing.swift", "BridgeStudy/Art/layout.json",
                                             "BridgeStudy/Art/fields.json")
                    self.assertEqual(build_manifest(root)["rulesHash"] != original["rulesHash"], changes_rules)
                    with self.assertRaisesRegex(ValueError, "stale"):
                        validate_content(root, app)
                    path.write_text("original")
            (root / "README.md").write_text("Documentation change")
            (root / "Sources/README.md").write_text("Source documentation")
            (root / "GodotGame/README.md").write_text("Runtime documentation")
            (root / "BridgeStudy/Models/Field Kit.blend").write_text("Unexported art")
            cache = root / "GodotGame/.godot/imported/cache.scn"
            cache.parent.mkdir(parents=True)
            cache.write_text("Imported cache")
            self.assertEqual(validate_content(root, app), original)
            (root / "Sources/Game/Rules.swift").write_text("new rules")
            self.assertNotEqual(build_manifest(root)["rulesHash"], original["rulesHash"])

    def test_missing_manifest_is_an_actionable_packaging_failure(self):
        root = Path(__file__).resolve().parents[2]
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "no valid content manifest"):
                validate_content(root, Path(directory))


if __name__ == "__main__":
    unittest.main()
