"""Read Godot-attributed compositor swaps from the Instruments Display instrument."""
from collections import defaultdict
from datetime import datetime
from pathlib import Path
import json
import re
import subprocess
import xml.etree.ElementTree as ET

from playable_timings import percentiles


def display_surfaces(xml, pid, trace_start_s, marker_s, warmup, duration):
    """Retain only this child's displayed surfaces. Exclude duplicate composites.

    A callback on an application thread can arrive late or for a discarded
    drawable. Use the Display instrument's actual Swap Time column instead.
    """
    pattern = re.compile(rf"\bGodot \({int(pid)}\):Frame ([\d,]+):Surface ")
    streams = defaultdict(list)
    names, lookup = [], {}
    for _, element in ET.iterparse(xml, events=("end",)):
        if element.tag == "schema":
            names = [column.findtext("mnemonic") for column in element.findall("col")]
            if not {"start", "display-name", "event-label"}.issubset(names):
                raise ValueError("Unrecognized Instruments displayed surface columns")
        elif element.tag == "row":
            fields = {}
            for key, node in zip(names, element):
                if "ref" in node.attrib:
                    value = lookup.get(node.attrib["ref"], "")
                else:
                    value = (node.text or "").strip() or node.get("fmt", "")
                    if "id" in node.attrib:
                        lookup[node.attrib["id"]] = value
                fields[key] = value
            match = pattern.search(fields["event-label"])
            if match:
                t = int(fields["start"]) / 1e9 + (trace_start_s - marker_s)
                if warmup <= t < warmup + duration:
                    latency = fields.get("cpu-to-display-latency", "")
                    latency_ms = int(latency) / 1e6 if latency.isdigit() else None
                    streams[fields["display-name"]].append((t, int(match[1].replace(",", "")), latency_ms))
            element.clear()
    swaps = []
    latencies = []
    # Duplicate composites may have different or missing latency metadata.
    for t, frame, latency in sorted(max(streams.values(), key=len, default=[]), key=lambda row: row[:2]):
        if not swaps or (frame != swaps[-1][1] and t > swaps[-1][0]):
            swaps.append((t, frame))
            if latency is not None:
                latencies.append(latency)
    return swaps, latencies


def display_swaps(xml, pid, trace_start_s, marker_s, warmup, duration):
    return display_surfaces(xml, pid, trace_start_s, marker_s, warmup, duration)[0]


def display_summary(swaps, duration, latencies=()):
    if len(swaps) < 2:
        raise ValueError("No usable displayed surfaces attributed to this Godot process")
    intervals = [(t, (t - prev) * 1000) for (prev, _), (t, _) in zip(swaps, swaps[1:])]
    span = swaps[-1][0] - swaps[0][0]
    advances = [right[1] - left[1] for left, right in zip(swaps, swaps[1:])]
    return {
        "verified_presentation_ms": percentiles(ms for _, ms in intervals),
        "cpu_to_display_ms": {"count": len(latencies), **percentiles(latencies)},
        "first_swap_s": swaps[0][0], "last_swap_s": swaps[-1][0],
        # Frame numbers can restart. A gap is missing attribution, not proof of a GPU stall.
        "skipped_display_frame_ids": sum(n - 1 for n in advances) if min(advances) > 0 else None,
        "presented_frames": len(swaps), "presented_span_s": span,
        "presented_window_fraction": span / duration,
        "presented_pauses_over_50ms": [{"seconds": t, "ms": ms} for t, ms in intervals if ms > 50],
        "presentation_measurement": (
            "Instruments Display, displayed-surfaces-interval Swap Time between distinct "
            "Godot frames on the primary presenting display. Excludes other processes and warmup. "
            "This measures compositor presentation, not photon or physical input latency.")
    }


def export_display(directory: Path, pid, warmup, duration):
    trace = directory / "game.trace"
    toc = directory / "display-toc.xml"
    table = directory / "displayed-surfaces-interval.xml"
    for dest, selector in [
        (toc, ["--toc"]),
        (table, ["--xpath", '/trace-toc/run[@number="1"]/data/table[@schema="displayed-surfaces-interval"]'])
    ]:
        if not dest.exists():
            subprocess.run(["xcrun", "xctrace", "export", "--input", str(trace),
                            *selector, "--output", str(dest)], check=True, stdout=subprocess.DEVNULL)
    start = datetime.fromisoformat(ET.parse(toc).findtext(".//start-date")).timestamp()
    marker = float((directory / "frames.json.started").read_text())
    swaps, latencies = display_surfaces(table, pid, start, marker, warmup, duration)
    result = display_summary(swaps, duration, latencies)
    (directory / "swaps.json").write_text(json.dumps(swaps))
    return result
