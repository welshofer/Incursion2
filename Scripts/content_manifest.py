"""Fingerprint build inputs, keeping simulation compatibility separately defined."""
import hashlib
import json
from pathlib import Path


def runtime_files(directory: Path):
    return [path for path in directory.rglob("*") if path.is_file()
            and not any(part.startswith(".") for part in path.relative_to(directory).parts)]


def digest(root: Path, paths):
    result = hashlib.sha256()
    for path in sorted(set(paths)):
        data = path.read_bytes()
        result.update(path.relative_to(root).as_posix().encode() + b"\0")
        result.update(len(data).to_bytes(8, "big"))
        result.update(data)
    return result.hexdigest()


def build_manifest(root: Path):
    # App-only changes invalidate packaging without becoming new simulation rules.
    rules = list((root / "Sources/Game").glob("*.swift"))
    rules += [root / "Sources/Renderer/Battlefield3DCamera.swift"]
    content = [path for path in runtime_files(root / "Sources") if path.suffix != ".md"]
    content += runtime_files(root / "Resources")
    study = root / "BridgeStudy"
    if study.is_dir():
        rules += [study / name for name in ("Art/layout.json", "Art/fields.json")]
        content += runtime_files(study / "Godot")
        if (study / "Art/portraits.py").is_file():
            content += [study / "Art/portraits.py"]
        content += list((study / "Models").glob("*.glb"))
        content += [study / name for name in ("stage.sh", "Art/layout.json", "Art/fields.json")]
    content += [path for path in runtime_files(root / "GodotGame")
                if "tests" not in path.relative_to(root / "GodotGame").parts
                and path.suffix in {".gd", ".gdshader", ".tscn", ".scn", ".tres", ".png", ".wav", ".json", ".import", ".uid"}
                and path.name != "validation.json"]
    metadata = ["project.yml", "Incursion2.xcodeproj/project.pbxproj", "Incursion2.entitlements",
                "GodotGame/project.godot", "GodotGame/export_presets.cfg",
                "Scripts/bundle-godot.sh", "Scripts/install-godot.sh",
                "Scripts/build-content-manifest.py", "Scripts/content_manifest.py"]
    content += [root / name for name in metadata]
    return {"contentHash": digest(root, content), "rulesHash": digest(root, rules)}


def validate_content(root: Path, app: Path):
    expected = build_manifest(root)
    try:
        actual = json.loads((app / "Contents/Resources/content-manifest.json").read_text())
    except (OSError, ValueError) as error:
        raise ValueError("Release build has no valid content manifest. Rebuild before packaging.") from error
    if actual != expected:
        raise ValueError("Release build content is stale. Rebuild before packaging.")
    return expected
