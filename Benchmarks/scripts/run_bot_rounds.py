"""Run the same 48 real Swift matches on both sides of a gameplay change."""
import argparse
import collections
import concurrent.futures
import csv
import itertools
import json
from pathlib import Path
import shutil
import statistics
import subprocess

ROOT = Path(__file__).resolve().parents[2]
MAPS = {"river_valley": "River Valley", "canyon_pass": "Canyon Pass"}
DEFAULT_SLOTS = (3, 2)  # Scout, Juggernaut. Two Vanguards take the remaining slots.
ROTATIONS = tuple(itertools.permutations(range(1, 5), 2))
TOOLS = ("shots", "mines", "smokeScreen", "radarPing", "artilleryStrike",
         "health", "shield", "speed", "ammo", "attackBoost", "nuke")


def compile_probe(root, out):
    resources = out / "GodotGame"
    (resources / "maps").mkdir(parents=True, exist_ok=True)
    for name in ("layout.json", "fields.json"):
        shutil.copyfile(root / "BridgeStudy/Art" / name, resources / name)
    shutil.copyfile(root / "GodotGame/maps/canyon_pass.json", resources / "maps/canyon_pass.json")
    sources = root / "Sources/Game"
    files = [root / "Sources/Renderer/Battlefield3DCamera.swift", sources / "Crossing.swift",
             sources / "TankAssetManifest.swift"]
    files += [sources / ("TankArena" + name + ".swift") for name in (
        "Types", "Config", "Archetypes", "Simulation", "Actions", "MapGenerator", "MapSelection",
        "RiverValleyMap", "CanalMap", "Combat", "Collision", "Pathfinding", "StateHasher",
        "NetworkLimits", "RuntimeSettings", "NetworkMessages")]
    files += sorted(sources.glob("TankArenaBot*.swift"))
    subprocess.run(["swiftc", "-O", "-whole-module-optimization", "-module-cache-path", out / "modules",
                    *files, ROOT / "Benchmarks/BotRounds/main.swift", "-o", out / "probe"], check=True)


def summary(games):
    def total(key):
        return sum(g[key] for g in games)

    def values(key):
        return [n for g in games for n in g[key]]

    tools = collections.Counter(dict.fromkeys(TOOLS, 0))
    for g in games:
        tools.update(g["tools"])
    sightings = values("firstSight")
    first = [t / 30 for t in sightings if t >= 0]
    return dict(rounds=len(games), quiet_pct=round(100 * sum(values("quiet")) / (4 * total("ticks")), 3),
                contact_pct=round(100 * sum(values("contact")) / sum(values("live")), 3),
                first_sight_median_s=round(statistics.median(first), 2) if first else None,
                never_saw_rival=sightings.count(-1), no_contact_by_60s=sum(t < 0 or t > 1800 for t in sightings),
                longest_stalled_s=max(values("stalledSeconds")), longest_standoff_s=round(max(values("standoffTicks")) / 30, 2),
                time_limits=sum(g["ticks"] == 21600 for g in games),
                draws=sum(g["winner"] == 0 for g in games), scoreless=sum(not any(g["kills"]) for g in games),
                median_high_score=statistics.median(max(g["kills"]) for g in games),
                wins_by_slot=[sum(g["winner"] == i for g in games) for i in range(1, 5)],
                kills_by_slot=[sum(g["kills"][i] for g in games) for i in range(4)],
                deaths=total("deaths"), neutral_deaths=total("neutralDeaths"), captures=total("captures"),
                defenses=total("defenses"), contests=sum(g["contests"] > 0 for g in games), tools=dict(tools))


def class_results(games):
    """Count each Vanguard separately and verify the slot assignment for every start."""
    assignments = collections.defaultdict(collections.Counter)
    report = {name: {"entries": 0, "wins_by_slot": [0] * 4, "kills": 0, "deaths": 0,
                     "neutral_gun_deaths": 0, "damage_dealt": 0, "live_ticks": 0, "contact_ticks": 0}
              for name in ("Scout", "Vanguard", "Juggernaut")}
    for g in games:
        scout, heavy = g["scoutSlot"], g["juggernautSlot"]
        assignments[g["field"], g["seed"], g["swapped"]][scout, heavy] += 1
        for i, slot in enumerate(g["bySlot"]):
            role = "Scout" if i + 1 == scout else "Juggernaut" if i + 1 == heavy else "Vanguard"
            r = report[role]
            r["entries"] += 1
            r["wins_by_slot"][i] += int(g["winner"] == i + 1)
            r["kills"] += g["kills"][i]
            r["deaths"] += slot.get("deaths", 0)
            r["neutral_gun_deaths"] += slot.get("neutralDeaths", 0)
            r["damage_dealt"] += slot.get("damage", 0)
            r["live_ticks"] += g["live"][i]
            r["contact_ticks"] += g["contact"][i]
    expected = collections.Counter(ROTATIONS)
    if not assignments or any(counts != expected for counts in assignments.values()):
        raise ValueError("Each map, seed and side must have every slot pairing exactly once")
    for r in report.values():
        r["wins"] = sum(r["wins_by_slot"])
    return report


def write_rounds(games, path, *, rotations=False):
    """Keep exact counts so comparisons can be recomputed without private logs."""
    with path.open("w", newline="") as output:
        writer = csv.writer(output, lineterminator="\n")
        writer.writerow(["map", "starts", "seed", "round_ticks", "winner_slot",
                         "kills_1", "kills_2", "kills_3", "kills_4", "deaths", "neutral_gun_deaths",
                         "captures", "defenses", "contested_gun_ticks", "quiet_bot_ticks",
                         "contact_ticks", "live_ticks", "longest_stalled_s", "longest_standoff_ticks",
                         "first_sight_tick_1", "first_sight_tick_2", "first_sight_tick_3",
                         "first_sight_tick_4", *TOOLS] + (["scout_slot", "juggernaut_slot"] if rotations else []))
        for g in games:
            slots = [g["scoutSlot"], g["juggernautSlot"]] if rotations else []
            writer.writerow([MAPS[g["field"]], "swapped" if g["swapped"] else "original",
                             g["seed"], g["ticks"], g["winner"], *g["kills"], g["deaths"],
                             g["neutralDeaths"], g["captures"], g["defenses"], g["contests"],
                             sum(g["quiet"]), sum(g["contact"]), sum(g["live"]),
                             max(g["stalledSeconds"]), max(g["standoffTicks"]), *g["firstSight"],
                             *(g["tools"].get(tool, 0) for tool in TOOLS), *slots])


def path_summary(games):
    """Detect small loops or unnecessary shots that reset the quiet clock."""
    spans = []
    for game in games:
        for slot in range(4):
            path = [frame[slot] for frame in game["trace"]]
            since = 0
            for i, (_, _, hp, rivals, _) in enumerate(path):
                if hp <= 0 or rivals:
                    since = i + 1
                if i - since >= 89:
                    window = path[i - 89:i + 1]
                    span = max(max(s[axis] for s in window) - min(s[axis] for s in window)
                               for axis in (0, 1))
                    spans.append(span / 10)
    return dict(windows_90s_alive_no_rival=len(spans),
                min_longer_axis_tiles=min(spans, default=None),
                windows_under_3_tiles=sum(s < 3 for s in spans))


def check_reference(games):
    with (ROOT / "Benchmarks/Results/Build7BotRounds.csv").open() as report:
        expected = {(r["map"], r["starts"], int(r["seed"])): r for r in csv.DictReader(report)
                    if r["condition"] == "Build 7"}
    for g in games:
        key = MAPS[g["field"]], "swapped" if g["swapped"] else "original", g["seed"]
        row = expected[key]
        for field, actual in dict(quiet_bot_ticks=sum(g["quiet"]), round_ticks=g["ticks"],
                                  high_score=max(g["kills"]), deaths=g["deaths"], winner_slot=g["winner"],
                                  neutral_gun_deaths=g["neutralDeaths"], captures=g["captures"],
                                  defenses=g["defenses"], contested_gun_ticks=g["contests"]).items():
            if actual != int(row[field]):
                raise ValueError(f"{key} {field} expected {row[field]}, got {actual}")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("out", type=Path, help="directory for compiled probe, per-second paths and results")
    ap.add_argument("--source", type=Path, default=ROOT, help="checkout containing the simulation under test")
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--rotate-classes", action="store_true",
                    help="Repeat each start for the 12 possible Scout and Juggernaut slot pairs")
    ap.add_argument("--check-build7", action="store_true")
    ap.add_argument("--max-quiet", type=float)
    ap.add_argument("--max-standoff", type=float, help="seconds with a visible rival, no fire, movement or HP change")
    args = ap.parse_args()
    out = args.out.resolve()
    out.mkdir(exist_ok=True, parents=True)
    compile_probe(args.source.resolve(), out)

    def measure(case):
        field, swap, seed, (scout, heavy) = case
        result = subprocess.check_output([out / "probe", field, str(seed), str(swap), str(scout), str(heavy)])
        suffix = f"-{scout}-{heavy}" if args.rotate_classes else ""
        (out / f"{field}-{swap}-{seed}{suffix}.json").write_bytes(result)
        return json.loads(result)

    slots = ROTATIONS if args.rotate_classes else [DEFAULT_SLOTS]
    scenarios = itertools.product(MAPS, range(2), range(1, 13), slots)
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        games = list(pool.map(measure, scenarios))
    if args.check_build7:
        check_reference([g for g in games if (g["scoutSlot"], g["juggernautSlot"]) == DEFAULT_SLOTS])
    write_rounds(games, out / "rounds.csv", rotations=args.rotate_classes)
    report = {"all": summary(games), "paths": path_summary(games)}
    if args.rotate_classes:
        report["by_class"] = class_results(games)
    for field, swap in itertools.product(MAPS, (False, True)):
        label = field + ("_swapped" if swap else "_original")
        report[label] = summary([g for g in games if g["field"] == field and g["swapped"] == swap])
    (out / "summary.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    print(json.dumps(report["all"], indent=2, sort_keys=True))
    if args.max_quiet is not None and report["all"]["quiet_pct"] >= args.max_quiet:
        raise SystemExit(f"Quiet time must be below {args.max_quiet}%")
    if args.max_standoff is not None and report["all"]["longest_standoff_s"] >= args.max_standoff:
        raise SystemExit(f"Visible standoffs must be shorter than {args.max_standoff} seconds")


if __name__ == "__main__":
    main()
