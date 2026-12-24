"""Summarize the same active window as run_playable's process measurements."""

from statistics import median


def _stats(values):
    return {
        "samples": len(values),
        "median_kib": median(values) if values else None,
        "sampled_peak_kib": max(values, default=None),
    }


def resident_memory(rows, warmup, duration):
    """Report ps RSS separately and pair observations from the same sampling pass."""
    native, renderer, paired = [], [], []
    for row in rows:
        elapsed = row.get("scene_elapsed_s")
        if elapsed is None or not warmup < elapsed < warmup + duration:
            continue
        swift = row.get("swift_rss_kb")
        godot = row.get("godot_rss_kb")
        if swift is not None:
            native.append(swift)
        if godot is not None:
            renderer.append(godot)
        if swift is not None and godot is not None:
            paired.append(swift + godot)
    return {
        "swift": _stats(native),
        "godot": _stats(renderer),
        "paired_sum": _stats(paired),
        "note": "Sampled process RSS in KiB. Sums may count shared pages twice. "
                "Short peaks between samples may be missed.",
    }
