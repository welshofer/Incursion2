"""Assemble an isolated host. Never rewrite the application's source tree."""
import shutil
from pathlib import Path

host = Path(__file__).resolve().parent
study = host.parent
root = study.parent
stage = root / "DerivedData/BridgeStudy/Stage"

def overlay(source, pairs, extension=None):
    text = (root / source).read_text()
    for old, new in pairs:
        if text.count(old) != 1:
            raise SystemExit(f"Update the Crossing overlay for {source}. Could not uniquely locate {old!r}")
        text = text.replace(old, new)
    if extension:
        text += "\n" + (host / extension).read_text()
    path = stage / source
    if not path.exists() or path.read_text() != text:
        path.write_text(text)

shutil.copytree(root / "Sources", stage / "Sources", dirs_exist_ok=True,
                ignore=shutil.ignore_patterns("IncursionApp.swift","GodotMatchBridge.swift","TankArenaMatchDriver.swift"))
shutil.copy2(host / "App.swift", stage / "Sources/App/IncursionApp.swift")
shutil.copy2(host / "Crossing.swift", stage / "Sources/Game")
shutil.copy2(study / "Tests/CrossingChecks.swift", stage / "Sources/Game")
shutil.copy2(host / "project.yml", stage)
shutil.copy2(root / "Incursion2.entitlements", stage)
shutil.copy2(root / "GodotGame/export_presets.cfg", stage / "GodotGame")
for name in ["install-godot.sh", "content_manifest.py", "build-content-manifest.py"]:
    shutil.copy2(root / "Scripts" / name, stage / "Scripts")
overlay("Sources/Godot/TankArenaMatchDriver.swift", [
    ("let mapSelection: TankArenaMapSelection", "private(set) var mapSelection: TankArenaMapSelection"),
    ("let matchRules: TankArenaMatchRules", "private(set) var matchRules: TankArenaMatchRules")
], "DriverExtension.swift")
overlay("Sources/Godot/GodotMatchBridge.swift", [
    ("struct GodotFrame: Encodable {", """struct GodotFrame: Encodable {
    var studyVariant: String = ""
    var studyRound: Int = 0"""),
    ("private var fog = TankArenaFogOfWarModel()", """private var fog = TankArenaFogOfWarModel()
    private var studyVariant = ""
    private var studyRound = 0"""),
    ("let frame = GodotFrame(map:", "let frame = GodotFrame(studyVariant: studyVariant, studyRound: studyRound, map:"),
    ('case "restartTraining":', '''case "crossing":
            do { try setUpCrossing(command.lessonAction ?? "") }
            catch { fail(error.localizedDescription) }
        case "restartTraining":'''),
    ('"Incursion2/Logs"', '"Incursion2/BridgeStudy/Logs"'),
    ('in the Incursion2 renderer log', 'in the Crossing renderer log')
], "BridgeExtension.swift")
overlay("Scripts/bundle-godot.sh", [
    ("com.welshofer.incursion2.battlefield", "com.welshofer.incursion2.crossing.renderer"),
    ("Incursion 2 Battlefield", "The Crossing")
])
