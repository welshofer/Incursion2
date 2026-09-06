#!/usr/bin/env python3
"""
Generate a normalized manifest for Craftpix tank game asset packs.

Example:
  python3 Scripts/generate_tank_asset_manifest.py \
    --source /Users/welshofer/Downloads/tankz \
    --output Resources/Sprites/TankArena/tank_arena_manifest.json
"""

from __future__ import annotations

import argparse
import json
import re
import struct
from collections import Counter, defaultdict
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional


PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"

TANK_PACK_NAMES = [
    "2d-battle-tank-game-assets",
    "2d-top-down-tank-game-assets",
]
OBJECTS_PACK_NAME = "objects-and-items-for-2d-tank-game"
TILE_PACK_NAMES = [
    "battle-location-top-down-2d-tileset-pack",
    "battle-location-top-down-game-tileset-pack",
]
UI_PACK_NAME = "top-down-tank-game-user-interface"
ICONS_PACK_NAME = "Icons"


@dataclass(frozen=True)
class Entry:
    path: str
    name: str
    width: Optional[int]
    height: Optional[int]

    def to_dict(self) -> Dict[str, Any]:
        data: Dict[str, Any] = {"path": self.path, "name": self.name}
        if self.width is not None and self.height is not None:
            data["size"] = {"w": self.width, "h": self.height}
        return data


def png_size(path: Path) -> tuple[Optional[int], Optional[int]]:
    try:
        with path.open("rb") as handle:
            if handle.read(8) != PNG_SIGNATURE:
                return None, None
            handle.read(4)  # chunk length
            if handle.read(4) != b"IHDR":
                return None, None
            width, height = struct.unpack(">II", handle.read(8))
            return width, height
    except OSError:
        return None, None


def make_entry(path: Path, source_root: Path) -> Entry:
    width, height = png_size(path)
    return Entry(
        path=path.relative_to(source_root).as_posix(),
        name=path.name,
        width=width,
        height=height,
    )


def list_pngs(root: Path) -> List[Path]:
    if not root.exists():
        return []
    return sorted(
        (path for path in root.rglob("*.png") if path.is_file()),
        key=lambda item: item.as_posix().lower(),
    )


def entries_for_paths(paths: Iterable[Path], source_root: Path) -> List[Dict[str, Any]]:
    return [make_entry(path, source_root).to_dict() for path in paths]


def list_subdirs(root: Path) -> List[Path]:
    if not root.exists():
        return []
    return sorted((path for path in root.iterdir() if path.is_dir()), key=lambda item: item.name)


def summarize_sizes(entries: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    counter: Counter[str] = Counter()
    for entry in entries:
        size = entry.get("size")
        if size:
            counter[f"{size['w']}x{size['h']}"] += 1
    return [{"size": size, "count": count} for size, count in sorted(counter.items())]


def group_sprite_sequences(entries: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    groups: dict[str, int] = defaultdict(int)
    for entry in entries:
        stem = Path(entry["name"]).stem
        match = re.match(r"(.+)_\d+$", stem)
        key = match.group(1) if match else stem
        groups[key] += 1
    return [{"name": key, "frames": groups[key]} for key in sorted(groups)]


def build_tank_pack(pack_root: Path, source_root: Path) -> Dict[str, Any]:
    png_root = pack_root / "PNG"
    hulls: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    weapons: Dict[str, Dict[str, List[Dict[str, Any]]]] = defaultdict(
        lambda: {"base": [], "fireA": [], "fireB": [], "atlas256": []}
    )
    tracks: List[Dict[str, Any]] = []
    effects: Dict[str, List[Dict[str, Any]]] = {
        "projectiles": [],
        "explosionFrames": [],
        "muzzleFlashFrames": [],
        "flameFrames": [],
        "smokeFrames": [],
        "misc": [],
        "spriteFrames": [],
    }

    for folder in list_subdirs(png_root):
        folder_name = folder.name
        if folder_name.startswith("Hulls_Color_"):
            color = folder_name.split("_")[-1]
            hulls[color] = entries_for_paths(list_pngs(folder), source_root)
            continue

        if folder_name.startswith("Weapon_Color_"):
            match = re.match(r"Weapon_Color_([A-Z])(_256X256)?", folder_name)
            if not match:
                continue
            color = match.group(1)
            is_256 = bool(match.group(2))
            for path in list_pngs(folder):
                entry = make_entry(path, source_root).to_dict()
                if is_256:
                    weapons[color]["atlas256"].append(entry)
                    continue
                stem = Path(entry["name"]).stem
                if stem.endswith("_A"):
                    weapons[color]["fireA"].append(entry)
                elif stem.endswith("_B"):
                    weapons[color]["fireB"].append(entry)
                else:
                    weapons[color]["base"].append(entry)
            continue

        if folder_name == "Tracks":
            tracks = entries_for_paths(list_pngs(folder), source_root)
            continue

        if folder_name == "Effects":
            for path in list_pngs(folder):
                entry = make_entry(path, source_root).to_dict()
                relative = path.relative_to(folder).as_posix()
                stem = Path(entry["name"]).stem
                if relative.startswith("Sprites/"):
                    effects["spriteFrames"].append(entry)
                elif "Shell" in stem or stem in {"Laser", "Plasma"}:
                    effects["projectiles"].append(entry)
                elif stem.startswith("Explosion_"):
                    effects["explosionFrames"].append(entry)
                elif stem.startswith("Flash_"):
                    effects["muzzleFlashFrames"].append(entry)
                elif stem.startswith("Flame_"):
                    effects["flameFrames"].append(entry)
                elif stem.startswith("Smoke_"):
                    effects["smokeFrames"].append(entry)
                else:
                    effects["misc"].append(entry)

    return {
        "name": pack_root.name,
        "hullsByColor": {key: hulls[key] for key in sorted(hulls)},
        "weaponsByColor": {key: weapons[key] for key in sorted(weapons)},
        "tracks": tracks,
        "effects": effects,
        "spriteSequences": group_sprite_sequences(effects["spriteFrames"]),
    }


def build_objects_pack(pack_root: Path, source_root: Path) -> Dict[str, Any]:
    png_root = pack_root / "PNG"
    bonus_items = entries_for_paths(list_pngs(png_root / "Bonus_Items"), source_root)
    decor_items = entries_for_paths(list_pngs(png_root / "Decor_Items"), source_root)
    bombs = entries_for_paths(list_pngs(png_root / "Bombs"), source_root)

    bomb_sprites = [
        entry
        for entry in bombs
        if "/Sprites/" in entry["path"] or entry["path"].endswith("Sprites")
    ]
    bomb_stills = [entry for entry in bombs if entry not in bomb_sprites]

    return {
        "name": pack_root.name,
        "bonusItems": bonus_items,
        "decorItems": decor_items,
        "bombs": {
            "stills": bomb_stills,
            "sprites": bomb_sprites,
            "spriteSequences": group_sprite_sequences(bomb_sprites),
        },
    }


def build_tiles_pack(pack_root: Path, source_root: Path) -> Dict[str, Any]:
    png_root = pack_root / "PNG"
    categories: Dict[str, List[Dict[str, Any]]] = {}
    for folder in list_subdirs(png_root):
        categories[folder.name] = entries_for_paths(list_pngs(folder), source_root)
    return {"name": pack_root.name, "categories": categories}


def build_ui_pack(pack_root: Path, source_root: Path) -> Dict[str, Any]:
    png_root = pack_root / "PNG"
    groups: Dict[str, Dict[str, Any]] = {}
    for folder in list_subdirs(png_root):
        files = entries_for_paths(list_pngs(folder), source_root)
        groups[folder.name] = {
            "count": len(files),
            "sizes": summarize_sizes(files),
            "files": files,
        }
    return {"name": pack_root.name, "groups": groups}


def build_icons_pack(pack_root: Path, source_root: Path) -> Dict[str, Any]:
    files = entries_for_paths(list_pngs(pack_root), source_root)
    return {"name": pack_root.name, "files": files}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, help="Path to the root tankz folder")
    parser.add_argument("--output", required=True, help="Path to output manifest JSON")
    args = parser.parse_args()

    source_root = Path(args.source).expanduser().resolve()
    output_path = Path(args.output).expanduser().resolve()
    output_path.parent.mkdir(parents=True, exist_ok=True)

    warnings: List[str] = []

    def must_exist(name: str) -> Optional[Path]:
        path = source_root / name
        if not path.exists():
            warnings.append(f"Missing expected pack: {name}")
            return None
        return path

    tank_packs = [must_exist(name) for name in TANK_PACK_NAMES]
    tile_packs = [must_exist(name) for name in TILE_PACK_NAMES]
    objects_pack = must_exist(OBJECTS_PACK_NAME)
    ui_pack = must_exist(UI_PACK_NAME)
    icons_pack = must_exist(ICONS_PACK_NAME)

    manifest: Dict[str, Any] = {
        "schemaVersion": 1,
        "generatedAt": datetime.now(timezone.utc).isoformat(),
        "sourceRoot": str(source_root),
        "recommendedV1Packs": {
            "tanks": "2d-battle-tank-game-assets",
            "tiles": "battle-location-top-down-2d-tileset-pack",
            "objects": OBJECTS_PACK_NAME,
            "ui": UI_PACK_NAME,
        },
        "packs": {
            "tanks": [build_tank_pack(path, source_root) for path in tank_packs if path],
            "tiles": [build_tiles_pack(path, source_root) for path in tile_packs if path],
            "objects": build_objects_pack(objects_pack, source_root) if objects_pack else None,
            "ui": build_ui_pack(ui_pack, source_root) if ui_pack else None,
            "icons": build_icons_pack(icons_pack, source_root) if icons_pack else None,
        },
        "warnings": warnings,
    }

    all_png_count = len(list_pngs(source_root))
    manifest["stats"] = {
        "allPngFilesInSource": all_png_count,
        "tankPackCount": len(manifest["packs"]["tanks"]),
        "tilePackCount": len(manifest["packs"]["tiles"]),
    }

    output_path.write_text(json.dumps(manifest, indent=2))
    print(f"Wrote manifest to {output_path}")
    print(f"Scanned {all_png_count} png files under {source_root}")
    if warnings:
        print(f"Warnings: {len(warnings)}")


if __name__ == "__main__":
    main()
