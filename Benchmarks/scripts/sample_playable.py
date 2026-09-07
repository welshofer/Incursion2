"""Sample an already-running playable match without controlling its windows.

CPU is ps's percent of one logical core. Use CUA to establish and verify the
foreground/minimized state; pass the observed physical viewport and camera width.
Do not use these changing combat scenes as controlled cross-engine benchmarks.
"""
import argparse
import csv
import json
from pathlib import Path
import statistics
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument("output", type=Path)
parser.add_argument("--swift-pid", type=int, required=True)
parser.add_argument("--godot-pid", type=int, required=True)
parser.add_argument("--phase", choices=["foreground", "minimized"], required=True)
parser.add_argument("--width", type=int, required=True)
parser.add_argument("--height", type=int, required=True)
parser.add_argument("--camera-width", type=float, default=36)
parser.add_argument("--seconds", type=int, default=40)
parser.add_argument("--discard", type=int, default=20)
args = parser.parse_args()
args.output.mkdir(parents=True, exist_ok=True)
rows = []
started = time.monotonic()
for _ in range(args.seconds):
    row = {"elapsed_s": round(time.monotonic() - started, 3)}
    for name, pid in [("swift", args.swift_pid), ("godot", args.godot_pid)]:
        values = subprocess.check_output(["ps", "-p", str(pid), "-o", "%cpu=,rss="], text=True).split()
        row[name + "_cpu"] = float(values[0])
        row[name + "_rss_kb"] = int(values[1])
    rows.append(row)
    time.sleep(1)
with (args.output / "process.csv").open("w") as file:
    writer = csv.DictWriter(file, fieldnames=rows[0])
    writer.writeheader()
    writer.writerows(rows)
measured = rows[args.discard:]
if not measured:
    raise SystemExit("No measured samples remain after warmup")
summary = {name + "_median_cpu_percent_one_core": statistics.median(r[name + "_cpu"] for r in measured)
           for name in ["swift", "godot"]}
summary.update(phase=args.phase, seconds=args.seconds, discarded_samples=args.discard,
               viewport_px=[args.width, args.height], camera_width_tiles=args.camera_width)
(args.output / "process-summary.json").write_text(json.dumps(summary, indent=2) + "\n")
(args.output / "run.json").write_text(json.dumps({"engine": "godot-forward", "pid": args.godot_pid}))
print(json.dumps(summary))
