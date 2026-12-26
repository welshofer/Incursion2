"""Summarize the same active window as run_playable's process measurements."""

import ctypes
import sys
from statistics import median


class _UsageV0(ctypes.Structure):
    """Darwin sys/resource.h, rusage_info_v0. Use the fixed version, not CURRENT."""
    _fields_ = [("uuid", ctypes.c_uint8 * 16)] + [
        (name, ctypes.c_uint64) for name in
        ("user", "system", "idle_wakeups", "interrupt_wakeups", "pageins", "wired",
         "resident", "phys_footprint", "start", "exit")
    ]


_usage = None
if sys.platform == "darwin":
    _usage = ctypes.CDLL(None).proc_pid_rusage
    _usage.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.POINTER(_UsageV0)]
    _usage.restype = ctypes.c_int


def footprint_kib(pid):
    usage = _UsageV0()
    if _usage is not None and _usage(pid, 0, ctypes.byref(usage)) == 0:
        return usage.phys_footprint / 1024
    return None


def physical_memory(rows, warmup, duration):
    """Keep paired peaks and compare equally sized windows after warmup."""
    result = {}
    width = min(60, duration / 3)
    for name in ("swift", "godot", "paired_sum"):
        samples = []
        for row in rows:
            t = row.get("scene_elapsed_s")
            if t is None or not warmup < t < warmup + duration:
                continue
            keys = ("swift", "godot") if name == "paired_sum" else (name,)
            values = [row.get(k + "_footprint_kib") for k in keys]
            if None not in values:
                samples.append((t - warmup, sum(values)))
        result[name] = _stats([v for _, v in samples])
        for edge, values in (
                ("first", [v for t, v in samples if t <= width]),
                ("last", [v for t, v in samples if t > duration - width])):
            result[name][edge + "_median_kib"] = median(values) if values else None
    result["window_seconds"] = width
    result["note"] = "Darwin ri_phys_footprint. Paired sums are process charges, not system memory use."
    return result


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
