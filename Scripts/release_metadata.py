"""Validate an existing app against the selected project's release settings."""
import json
import plistlib
import subprocess


def apply_distribution_metadata(info, channel):
    if channel not in {"local", "direct", "testflight"}:
        raise ValueError("Unknown distribution channel")
    return dict(info, IncursionDistributionChannel=channel,
                IncursionGameCenterEnabled=channel == "testflight")


def project_versions(root, configuration="Release"):
    result = subprocess.run(
        ["xcodebuild", "-project", str(root / "Incursion2.xcodeproj"),
         "-scheme", "Incursion2", "-configuration", configuration,
         "-showBuildSettings", "-json", "CODE_SIGNING_ALLOWED=NO"],
        check=True, capture_output=True, text=True, cwd=root,
    )
    settings = next(entry["buildSettings"] for entry in json.loads(result.stdout)
                    if entry["target"] == "Incursion2")
    return {"CFBundleShortVersionString": settings["MARKETING_VERSION"],
            "CFBundleVersion": settings["CURRENT_PROJECT_VERSION"]}


def validate_versions(app, expected):
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    for key, value in expected.items():
        if not str(value).strip() or str(info.get(key, "")) != str(value):
            raise ValueError(f"Stale app version: {key} is {info.get(key)!r}, "
                             f"expected {value!r}. Rebuild before packaging.")
    return expected
