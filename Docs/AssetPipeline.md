# Asset Pipeline

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

Incursion uses Craftpix 2D tank game asset packs, processed through a Python manifest generator that indexes all sprites into a structured JSON manifest. The runtime uses this manifest to resolve sprite paths by semantic keys.

## Pipeline Overview

```mermaid
flowchart LR
    subgraph Source["Source Asset Packs"]
        TankPack["2d-battle-tank-game-assets<br/>(hulls, weapons, tracks, effects)"]
        ObjectsPack["objects-and-items-for-2d-tank-game<br/>(pickups, bombs, decor)"]
        TilePack["battle-location-top-down-2d-tileset-pack<br/>(terrain, buildings, props)"]
        UIPack["top-down-tank-game-user-interface<br/>(UI elements)"]
        IconsPack["Icons<br/>(pickup/ability icons)"]
    end

    subgraph Generator["generate_tank_asset_manifest.py"]
        Scan["Scan directories"]
        Classify["Classify by type<br/>(hull, weapon, effect, etc.)"]
        Measure["Read PNG dimensions"]
        Sequence["Detect sprite sequences"]
        Output["Write JSON manifest"]
    end

    subgraph Runtime["Swift Runtime"]
        Manifest["TankAssetManifest<br/>(Codable)"]
        Catalog["TankArenaArchetypeCatalog<br/>(class → loadout mapping)"]
        Scene["TankArenaScene<br/>(sprite loading)"]
    end

    Source --> Generator
    Generator --> ManifestJSON["tank_arena_manifest.json"]
    ManifestJSON --> Manifest
    Manifest --> Catalog
    Catalog --> Scene
```

## Asset Packs

### Tank Pack (`2d-battle-tank-game-assets`)

```
PNG/
├── Hulls_Color_A/     # Green tank hulls (8 variants)
├── Hulls_Color_B/     # Desert/tan tank hulls
├── Hulls_Color_C/     # Blue/gray tank hulls
├── Hulls_Color_D/     # Red tank hulls
├── Weapon_Color_A/    # Green turrets (base + fire states)
├── Weapon_Color_B/    # Desert/tan turrets
├── Weapon_Color_C/    # Blue/gray turrets
├── Weapon_Color_D/    # Red turrets
├── Weapon_Color_*_256X256/  # High-res turret atlases
├── Tracks/            # Track pair sprites
└── Effects/           # Projectiles, explosions, flames, smoke
    └── Sprites/       # Animation frame sequences
```

### Objects Pack (`objects-and-items-for-2d-tank-game`)

```
PNG/
├── Bonus_Items/       # Pickup sprites (health, shield, etc.)
├── Decor_Items/       # Environmental props
└── Bombs/             # Mine sprites + animation frames
    └── Sprites/       # Bomb detonation sequences
```

### Tile Pack (`battle-location-top-down-2d-tileset-pack`)

```
PNG/
├── Tiles/             # Ground, road, mud, water tiles
├── Blocks/            # Wall and barrier tiles
├── Buildings/         # Multi-tile building sprites
├── Props/             # Small environmental objects
├── Hedges/            # Vegetation barriers
└── Decor_Tiles/       # Decorative ground overlays
```

### UI Pack (`top-down-tank-game-user-interface`)

```
PNG/
├── Main_Menu/         # Menu backgrounds
├── Main_UI/           # In-game HUD elements
├── Score_Table/       # Scoreboard graphics
├── Buttons/           # Button sprites (normal + active)
├── Victory/           # Win screen elements
├── Defeat/            # Loss screen elements
└── ...                # Other UI groups
```

## Manifest Structure

The generated JSON manifest (`tank_arena_manifest.json`) has this schema:

```mermaid
graph TD
    Root["Manifest Root"] --> Schema["schemaVersion: 1"]
    Root --> Generated["generatedAt: ISO8601"]
    Root --> Recommended["recommendedV1Packs"]
    Root --> Packs["packs"]
    Root --> Stats["stats"]

    Packs --> TankPacks["tanks: TankPack[]"]
    Packs --> TilePacks["tiles: TilePack[]"]
    Packs --> Objects["objects: ObjectsPack"]
    Packs --> UI["ui: UIPack"]
    Packs --> Icons["icons: IconPack"]

    TankPacks --> HullsByColor["hullsByColor: {A,B,C,D}"]
    TankPacks --> WeaponsByColor["weaponsByColor: {A,B,C,D}"]
    TankPacks --> Tracks["tracks: AssetFile[]"]
    TankPacks --> Effects["effects"]

    Effects --> Projectiles["projectiles"]
    Effects --> Explosions["explosionFrames"]
    Effects --> MuzzleFlash["muzzleFlashFrames"]
    Effects --> Flames["flameFrames"]
    Effects --> Smoke["smokeFrames"]
    Effects --> Misc["misc"]
    Effects --> SpriteFrames["spriteFrames"]
```

### Asset File Entry

Each asset is indexed with:

```json
{
    "path": "2d-battle-tank-game-assets/PNG/Hulls_Color_A/Hull_01.png",
    "name": "Hull_01.png",
    "size": { "w": 156, "h": 184 }
}
```

### Sprite Sequences

Animation sequences are auto-detected by the `_N` suffix pattern:

```json
{
    "name": "Explosion_A",
    "frames": 5
}
```

This tells the runtime that `Explosion_A_1.png` through `Explosion_A_5.png` form an animation sequence.

## Archetype Catalog

`TankArenaArchetypeCatalog` maps game concepts to visual assets:

```mermaid
flowchart TD
    Input["TankClass + PlayerColor"] --> Lookup["Catalog Lookup"]
    Lookup --> Loadout["TankVisualLoadout"]

    Loadout --> HullAsset["hull: AssetFile<br/>(e.g., Hull_01 for Light)"]
    Loadout --> WeaponAsset["weapon: AssetFile<br/>(e.g., Gun_01 for Light)"]
    Loadout --> TrackAssets["tracks: (left, right)<br/>(AssetFile pair)"]
```

### Class-to-Hull Mapping

| Class | Hull Index | Description |
|---|---|---|
| Light | Hull_01 | Smallest, fastest hull |
| Medium | Hull_05 | Mid-size balanced hull |
| Heavy | Hull_08 | Largest, most armored hull |

### Color Assignment

| Player Index | Color | Pack Suffix |
|---|---|---|
| 0 | Green | Color_A |
| 1 | Desert | Color_B |
| 2 | Blue | Color_C |
| 3 | Red | Color_D |

## Warrior Sprite Generator

A second script (`generate_warrior_sprites.py`) generates directional warrior sprites for the legacy RTS mode:

```mermaid
flowchart TD
    Parts["PNG/Vector Parts/"] --> Load["Load body, head,<br/>face, weapon parts"]
    Load --> Directions["4 directions:<br/>front, back, left, right"]
    Directions --> States["3 states per direction:<br/>idle (2f), walk (4f), attack (4f)"]
    States --> Composite["Composite render:<br/>layer + position + rotation"]
    Composite --> Output["warrior_{dir}_{state}_{frame}.png"]
    Output --> WarriorManifest["manifest.json"]
```

This produces a 40-frame sprite sheet (4 directions × {2 idle + 4 walk + 4 attack} frames) for animated warriors.

## Build Configuration

In `project.yml`, the tank arena sprites are included as a folder reference (preserving directory structure at runtime):

```yaml
sources:
  - path: Resources
    excludes:
      - Sprites/TankArena/**
    buildPhase: resources
  - path: Resources/Sprites/TankArena
    type: folder
    buildPhase: resources
```

This means `Resources/Sprites/TankArena/` is accessible at runtime via `Bundle.main` with its full directory hierarchy intact.

## Runtime Loading

The `TankAssetManifest` struct loads from `tank_arena_manifest.json` in the app bundle:

```
Bundle.main
    → tank_arena_manifest.json
    → TankAssetManifest (Codable decode)
    → TankArenaArchetypeCatalog.buildV1Catalog(from: manifest)
    → Per-player loadout resolution
    → SKTexture loading from bundle paths
```

The manifest includes fallback path resolution for sprites that may be located in different subdirectories depending on the asset pack version.
