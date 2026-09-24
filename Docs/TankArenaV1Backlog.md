# Tank Arena V1 Backlog

> Historical Incursion 1 reference. This is not the current Incursion 2
> implementation or build guide. See the [current overview](../README.md) and
> [Godot runtime guide](../GodotGame/README.md).

## Product Goal
Ship a fast, readable top-down tank arena game with online multiplayer for 1-4 human players, auto-filled bots, and short competitive matches.

## Scope Lock (V1)
- Mode: Free-for-all deathmatch.
- Match end: first to 15 kills or 8:00 match timer.
- Slots: 4 total tanks in match.
- Bot fill: auto-fill open slots with AI.
- Maps: 2 arenas.
- Tank classes: Light, Medium, Heavy.
- Pickups: HP, Shield, Speed, Ammo, Attack Boost, Nuke.

## Non-Goals (V1)
- RTS economy/base-building.
- Campaign/co-op PvE.
- Progression/shop economy.
- Secondary modes (CTF, KOH, football).

## Milestones

### M0: Asset Pipeline and Data Definitions (2-3 days)
Acceptance criteria:
- All selected `tankz` packs are indexed into a manifest JSON.
- Runtime can resolve sprite paths by semantic keys (hull, gun, track, pickup, tile).
- One selected art style is locked for gameplay rendering.

Backlog:
| ID | Task | Estimate |
| --- | --- | --- |
| M0-1 | Add tank asset manifest generator script | S |
| M0-2 | Generate and commit initial manifest in `Resources/Sprites/TankArena` | S |
| M0-3 | Define `TankArchetype`, `WeaponType`, `PickupType`, `ArenaTileType` data models | M |
| M0-4 | Add config file for match rules and pickup spawn rates | S |

### M1: Local Combat Loop (4-6 days)
Acceptance criteria:
- 1 local player can move, aim turret, fire, reload, take damage, die, and respawn.
- Arena collisions, projectile hits, and damage rules are deterministic.
- HUD shows HP, ammo/reload, timer, and kills.

Backlog:
| ID | Task | Estimate |
| --- | --- | --- |
| M1-1 | Implement tank movement + turret aim model | M |
| M1-2 | Implement projectile simulation and hit resolution | M |
| M1-3 | Add death/respawn system with spawn safety window | M |
| M1-4 | Build 2 arenas from tile/prop packs with collision masks | M |
| M1-5 | Add in-match HUD and end-of-match flow | M |
| M1-6 | Wire pickup spawn/collect/apply lifecycle | M |

### M2: AI Opponents (3-4 days)
Acceptance criteria:
- Bot tanks can navigate around obstacles, engage enemies, and use pickups.
- Empty slots auto-fill with bots at lobby start.
- Bots produce competitive pressure but do not dominate average player.

Backlog:
| ID | Task | Estimate |
| --- | --- | --- |
| M2-1 | Add simple nav graph or steering over arena collision map | M |
| M2-2 | Build bot state machine (seek, kite, retreat, pickup) | M |
| M2-3 | Add difficulty tiers (easy/normal/hard) | S |
| M2-4 | Bot fill policy in pre-match setup | S |

### M3: Multiplayer Netcode and Lobby (6-9 days)
Acceptance criteria:
- 1-4 human players can create/join lobby and start match.
- Movement/aim/fire/hit/death/pickups sync correctly under normal latency.
- Match can finish and show synchronized scoreboard and winner.

Backlog:
| ID | Task | Estimate |
| --- | --- | --- |
| M3-1 | Define authoritative simulation model (host or dedicated server) | M |
| M3-2 | Implement network replication for tank state and projectiles | L |
| M3-3 | Add client interpolation + basic prediction | M |
| M3-4 | Build lobby flow (create/join/ready/bot fill) | M |
| M3-5 | Add reconnect and disconnect handling rules | M |

### M4: Balance, Readability, and Ship Readiness (3-5 days)
Acceptance criteria:
- Tank and projectile readability is clear for 4 simultaneous players.
- No critical desync or crash in 20-minute soak tests.
- Stable 60 FPS in target environment with 4 players + bots.

Backlog:
| ID | Task | Estimate |
| --- | --- | --- |
| M4-1 | Tune class stats, weapon DPS, reload, and pickup cadence | M |
| M4-2 | Add team/player readability aids (outline/rim color markers) | S |
| M4-3 | Optimize hot paths and reduce overdraw in effects | M |
| M4-4 | Multiplayer soak tests and bug triage pass | M |
| M4-5 | Add release checklist and known-issues log | S |

## Suggested Build Sequence
1. M0 fully complete.
2. M1 local loop on one map.
3. M2 bots and second map.
4. M3 networking and lobby.
5. M4 tuning and hardening.

## V1 Exit Criteria
- Full match loop works online with 1-4 humans and bot-fill up to 4 total tanks.
- Two arenas are playable with stable spawn and pickup behavior.
- Scoreboard and victory flow are correct for all players.
- No P0 bugs open.

