#!/usr/bin/env python3
"""
Generate a minimal SpriteKit-friendly warrior atlas from the 4-direction parts pack.

Output:
  Resources/Sprites/Warrior/warrior_{direction}_{state}_{frame}.png
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from PIL import Image, ImageEnhance


CANVAS_SIZE = (96, 96)


def trim_alpha(image: Image.Image) -> Image.Image:
    bbox = image.getbbox()
    return image.crop(bbox) if bbox else image


def ensure_rgba(image: Image.Image) -> Image.Image:
    if image.mode != "RGBA":
        return image.convert("RGBA")
    return image


def scale_to_width(image: Image.Image, width: int) -> Image.Image:
    if image.width == width:
        return image
    scale = width / float(image.width)
    height = max(1, int(round(image.height * scale)))
    return image.resize((width, height), Image.Resampling.LANCZOS)


def paste_center(
    canvas: Image.Image,
    image: Image.Image,
    center: Tuple[int, int],
    angle_deg: float = 0.0,
    alpha: float = 1.0,
) -> None:
    layer = image
    if alpha < 1.0:
        a = layer.split()[3]
        a = ImageEnhance.Brightness(a).enhance(alpha)
        layer = layer.copy()
        layer.putalpha(a)

    if abs(angle_deg) > 0.001:
        layer = layer.rotate(angle_deg, expand=True, resample=Image.Resampling.BICUBIC)

    x = int(round(center[0] - layer.width / 2))
    y = int(round(center[1] - layer.height / 2))
    canvas.alpha_composite(layer, (x, y))


def load_trimmed_parts(root: Path) -> Dict[str, Image.Image]:
    parts: Dict[str, Image.Image] = {}
    for png_path in root.glob("*.png"):
        image = ensure_rgba(Image.open(png_path))
        parts[png_path.name] = trim_alpha(image)
    return parts


def build_part_sets(parts: Dict[str, Image.Image]) -> Dict[str, dict]:
    return {
        "front": {
            "body": "Body - Front.png",
            "head": "Head - Front.png",
            "faces": [
                "Face 01 - Front.png",
                "Face 02 - Front.png",
                "Face 03 - Front.png",
                "Face 04 - Front View.png",
            ],
            "weapon": "Melee Weapon.png",
        },
        "back": {
            "body": "Body - Back.png",
            "head": "Head - Back.png",
            "faces": [],
            "weapon": "Melee Weapon.png",
        },
        "left": {
            "body": "Body - L View.png",
            "head": "Head - L View.png",
            "faces": [
                "Face 01 - L View.png",
                "Face 02 - L View.png",
                "Face 03 - L View.png",
                "Face 04 - L View.png",
            ],
            "weapon": "Melee Weapon - L View.png",
        },
        "right": {
            "body": "Body - R View.png",
            "head": "Head - R View.png",
            "faces": [
                "Face 01 - R View.png",
                "Face 02 - R View.png",
                "Face 03 - R View.png",
                "Face 04 - R View.png",
            ],
            "weapon": "Melee Weapon.png",
        },
    }


def render_frame(
    direction: str,
    state: str,
    frame_index: int,
    spec: dict,
    parts: Dict[str, Image.Image],
    slash_parts: List[Image.Image],
) -> Image.Image:
    canvas = Image.new("RGBA", CANVAS_SIZE, (0, 0, 0, 0))

    body = scale_to_width(parts[spec["body"]], 54)
    head = scale_to_width(parts[spec["head"]], 52)
    weapon = scale_to_width(parts[spec["weapon"]], 40)
    face: Optional[Image.Image] = None
    if spec["faces"]:
        face_name = spec["faces"][frame_index % len(spec["faces"])]
        face = scale_to_width(parts[face_name], 34)

    # Baseline centers
    body_center = [48, 59]
    head_center = [48, 35]
    face_center = [48, 42]
    weapon_center = [66, 58]
    weapon_angle = -15.0

    # Direction adjustments
    if direction == "left":
        weapon_center = [31, 58]
        weapon_angle = 165.0
        face_center[0] -= 3
    elif direction == "right":
        weapon_center = [67, 58]
        weapon_angle = -10.0
        face_center[0] += 2
    elif direction == "back":
        weapon_center = [63, 58]
        weapon_angle = -35.0
        face = None

    # State motion
    slash_image: Optional[Image.Image] = None
    slash_center = [58, 50]
    slash_angle = 0.0
    slash_alpha = 1.0
    if state == "idle":
        bob = [-1, 1][frame_index % 2]
        head_center[1] += bob
        body_center[1] += bob
        weapon_center[1] += bob
        if face is not None:
            face_center[1] += bob
    elif state == "walk":
        bob_cycle = [0, -2, 0, 2]
        sway_cycle = [-2, 0, 2, 0]
        bob = bob_cycle[frame_index % 4]
        sway = sway_cycle[frame_index % 4]
        body_center[1] += bob
        head_center[1] += bob
        weapon_center[0] += sway
        weapon_center[1] += bob
        weapon_angle += sway * 4
        if face is not None:
            face_center[1] += bob
            face_center[0] += sway // 2
    elif state == "attack":
        recoil = [0, -1, -3, -1][frame_index % 4]
        body_center[1] += recoil
        head_center[1] += recoil
        if face is not None:
            face_center[1] += recoil

        if direction == "front":
            swing = [-70, -25, 20, 38]
            slash_center = [62, 47]
            slash_angle = 10
        elif direction == "back":
            swing = [80, 120, 165, 205]
            slash_center = [60, 44]
            slash_angle = -35
        elif direction == "left":
            swing = [220, 195, 160, 140]
            slash_center = [36, 48]
            slash_angle = 180
        else:
            swing = [-35, -5, 26, 50]
            slash_center = [69, 48]
            slash_angle = 0

        weapon_angle = swing[frame_index % 4]
        slash_image = scale_to_width(slash_parts[min(frame_index, 2)], 56)
        slash_alpha = [0.65, 0.9, 1.0, 0.75][frame_index % 4]

    # Render layers
    if direction == "back":
        paste_center(canvas, weapon, tuple(weapon_center), weapon_angle)
        paste_center(canvas, body, tuple(body_center))
        paste_center(canvas, head, tuple(head_center))
        if slash_image is not None:
            paste_center(canvas, slash_image, tuple(slash_center), slash_angle, alpha=slash_alpha)
    else:
        paste_center(canvas, body, tuple(body_center))
        paste_center(canvas, head, tuple(head_center))
        if face is not None:
            paste_center(canvas, face, tuple(face_center))
        paste_center(canvas, weapon, tuple(weapon_center), weapon_angle)
        if slash_image is not None:
            paste_center(canvas, slash_image, tuple(slash_center), slash_angle, alpha=slash_alpha)

    return canvas


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, help="Path to PNG/Vector Parts folder")
    parser.add_argument("--output", required=True, help="Output folder for generated frames")
    args = parser.parse_args()

    source_root = Path(args.source).expanduser().resolve()
    output_root = Path(args.output).expanduser().resolve()
    output_root.mkdir(parents=True, exist_ok=True)

    parts = load_trimmed_parts(source_root)
    part_sets = build_part_sets(parts)
    slash_parts = [
        trim_alpha(ensure_rgba(Image.open(source_root / "Slash FX 00.png"))),
        trim_alpha(ensure_rgba(Image.open(source_root / "Slash FX 01.png"))),
        trim_alpha(ensure_rgba(Image.open(source_root / "Slash FX 02.png"))),
    ]

    frame_plan = {"idle": 2, "walk": 4, "attack": 4}
    manifest = {"directions": {}, "size": {"w": CANVAS_SIZE[0], "h": CANVAS_SIZE[1]}}

    for direction, spec in part_sets.items():
        manifest["directions"][direction] = {}
        for state, frame_count in frame_plan.items():
            names: List[str] = []
            for frame_index in range(frame_count):
                image = render_frame(direction, state, frame_index, spec, parts, slash_parts)
                filename = f"warrior_{direction}_{state}_{frame_index}.png"
                image.save(output_root / filename)
                names.append(filename)
            manifest["directions"][direction][state] = names

    (output_root / "manifest.json").write_text(json.dumps(manifest, indent=2))
    print(f"Generated {sum(len(v) for d in manifest['directions'].values() for v in d.values())} frames into {output_root}")


if __name__ == "__main__":
    main()
