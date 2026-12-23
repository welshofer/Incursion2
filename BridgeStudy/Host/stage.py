"""Assemble an isolated host. Never rewrite the application's source tree."""
import shutil
from pathlib import Path

host = Path(__file__).resolve().parent
study = host.parent
root = study.parent
stage = root / "DerivedData/BridgeStudy/Stage"

def overlay(source, pairs):
    text = (root / source).read_text()
    for old, new in pairs:
        if text.count(old) != 1:
            raise SystemExit(f"Update the Crossing overlay for {source}. Could not uniquely locate {old!r}")
        text = text.replace(old, new)
    path = stage / source
    if not path.exists() or path.read_text() != text:
        path.write_text(text)

shutil.copytree(root / "Sources", stage / "Sources", dirs_exist_ok=True,
                ignore=shutil.ignore_patterns("IncursionApp.swift","GodotMatchBridge.swift"))
shutil.copy2(host / "App.swift", stage / "Sources/App/IncursionApp.swift")
shutil.copy2(study / "Tests/CrossingChecks.swift", stage / "Sources/Game")
shutil.copy2(host / "project.yml", stage)
shutil.copy2(root / "Incursion2.entitlements", stage)
for name in ["install-godot.sh", "content_manifest.py", "build-content-manifest.py"]:
    shutil.copy2(root / "Scripts" / name, stage / "Scripts")
overlay("Sources/Godot/GodotMatchBridge.swift", [
    ('"Incursion2/Logs"', '"Incursion2/BridgeStudy/Logs"'),
    ('in the Incursion2 renderer log', 'in the Crossing renderer log')
])
overlay("Scripts/bundle-godot.sh", [
    ("com.welshofer.incursion2.battlefield", "com.welshofer.incursion2.crossing.renderer"),
    ("Incursion 2 Battlefield", "The Crossing")
])
