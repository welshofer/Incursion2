"""Reduce streamed game samples after both measured processes have exited."""
import math
from collections import Counter
from statistics import median


def percentiles(values):
    ordered = sorted(values)
    if not ordered:
        return {}
    # Use the same lower quantile as the original playable-v2 recorder.
    return {f"p{q}": ordered[int((len(ordered) - 1) * q / 100)] for q in (50, 95, 99)}


def summarize_frames(frames):
    samples = frames["samples"]
    if frames.get("sample_count", len(samples)) != len(samples) or not samples:
        raise ValueError("No frames or incomplete frame stream")
    summary = {k: v for k, v in frames.items() if k != "samples"}
    for key in ("render_interval_ms", "gpu_ms", "render_cpu_ms", "draw_calls"):
        values = [sample[key] for sample in samples]
        if not all(math.isfinite(v) and v >= 0 for v in values):
            raise ValueError(f"Invalid timing for {key}")
        summary[key] = ({"unavailable": True} if key == "gpu_ms" and max(values) <= 0
                        else percentiles(values))
    summary["render_pauses_over_50ms"] = [
        {k: v for k, v in s.items() if k != "events"} for s in samples if s["render_interval_ms"] > 50]
    # Decode adjacent samples after the run. No trace buffers or sampling
    # pauses in the process we're measuring. Raw samples retain every hitch.
    if "seconds" in samples[0]:
        summary["pause_context"] = pause_context(samples)
    for key in ("draw_to_process_ms", "poll_ms", "update_ms", "submit_ms"):
        if key in samples[0]:
            summary[key] = percentiles(s[key] for s in samples)
    events = [e for s in samples for e in s.get("events", [])]
    bridge = [e for e in events if e["event"] == "bridge"]
    if bridge and "seconds" in bridge[0]:
        summary["snapshot_delivery"] = summarize_delivery(bridge)
    summary["dropped_tick_samples"] = sum(e["dropped_ticks"] for e in bridge)
    for key, values in [
        ("simulation_ms", [t for e in bridge for t in e["simulation_ms"]]),
        ("send_gap_ms", [e["send_gap_ms"] for e in bridge if e.get("send_gap_ms") is not None]),
        ("encode_ms", [e["encode_ms"] for e in bridge if e.get("encode_ms") is not None]),
        ("decode_ms", [e["decode_ms"] for e in bridge])
    ]:
        summary[key] = {"count": len(values), **percentiles(values)}
    if frames.get("events_dropped", 0) or summary["dropped_tick_samples"]:
        raise ValueError("Recorder capacity exceeded. Run is incomplete.")
    if frames["config"].get("control_probe"):
        summary["controls"] = summarize_controls(events)
    if frames["config"].get("map_cycles"):
        summary["deployments"] = summarize_switches(events, frames["config"]["map_cycles"])
    if frames["config"].get("resource_probe"):
        summary["resources"] = summarize_resources(events)
    return summary


def pause_context(samples, limit=12):
    """Keep the longest intervals and the bridge activity on either side."""
    indices = [i for i, sample in enumerate(samples) if sample["render_interval_ms"] > 50]
    indices.sort(key=lambda i: samples[i]["render_interval_ms"], reverse=True)
    result = []
    for i in indices[:limit]:
        point = samples[i]
        low = high = i
        onset = point["seconds"] - point["render_interval_ms"] / 1000
        while low and onset - samples[low - 1]["seconds"] <= 0.5:
            low -= 1
        while high + 1 < len(samples) and samples[high + 1]["seconds"] - point["seconds"] <= 0.25:
            high += 1
        events = [e for s in samples[low:high + 1] for e in s.get("events", [])]
        bridge = [e for e in events if e["event"] == "bridge"]
        result.append({"seconds": point["seconds"], "frame_index": i, "frame_ms": point["render_interval_ms"],
                       "window_indices": [low, high],
                       "activity": [e for e in events if e["event"] in {"switch", "loaded", "pipelines"}],
                       "reads": [{"offset_ms": (e["seconds"] - point["seconds"]) * 1000,
                                  "send_gap_ms": e.get("send_gap_ms"), "decode_ms": e["decode_ms"],
                                  "simulation_ms": e["simulation_ms"]} for e in bridge if "seconds" in e]})
    return result


def summarize_resources(events):
    """Keep engine object counters separate from the OS footprint.

    On Metal, the texture counter can wrap during repeated scene changes.
    Never turn an impossible reading into an apparent multi-terabyte leak.
    Keep the original samples for diagnosis and mark the series unreliable.
    """
    samples = [e for e in events if e["event"] == "resources"]
    if not samples:
        raise ValueError("No Godot resource samples recorded")
    result = {"samples": len(samples)}
    for key in ("objects", "nodes", "resources", "video_bytes", "texture_bytes", "buffer_bytes"):
        values = [s[key] for s in samples]
        invalid = sum(not math.isfinite(v) or v < 0 or
                      (key in ("texture_bytes", "buffer_bytes") and v > s["video_bytes"])
                      for s, v in zip(samples, values))
        if invalid or (key.endswith("_bytes") and not max(values)):
            result[key] = {"unavailable": True, "invalid_samples": invalid}
        else:
            result[key] = {"first": values[0], "last": values[-1],
                           "min": min(values), "max": max(values)}
    return result


def summarize_delivery(bridge):
    """Distinguish simulation throughput from the cadence actually seen by Godot."""
    def window(frames):
        gaps = [(b["seconds"] - a["seconds"]) * 1000 for a, b in zip(frames, frames[1:])]
        if not gaps or frames[-1]["seconds"] <= frames[0]["seconds"]:
            return None
        return {"hz": (len(frames) - 1) / (frames[-1]["seconds"] - frames[0]["seconds"]),
                "gap_ms": percentiles(gaps), "longest_ms": max(gaps),
                "gaps_over_150ms": sum(x > 150 for x in gaps), "frames": len(frames)}
    return {"sample": window(bridge),
            "first_minute": window([e for e in bridge if e["seconds"] < 60]),
            "after_first_minute": window([e for e in bridge if e["seconds"] >= 60])}


def summarize_controls(events):
    periodic = [e["seconds"] for e in events if e["event"] == "input" and e["periodic"]]
    gaps = [(b - a) * 1000 for a, b in zip(periodic, periodic[1:])]
    if not gaps or periodic[-1] <= periodic[0]:
        raise ValueError("No periodic inputs recorded")
    draws = {e["id"]: e for e in events if e["event"] == "feedback"}
    replies = {e["id"]: e for e in events if e["event"] == "reply"}
    turns = {axis: [e["ms"] for e in events if e["event"] == "turn" and e["axis"] == axis]
             for axis in ("hull", "turret")}
    shots = [e["ms"] for e in replies.values() if e["kind"] == "fire" and e["result"] == "accepted"]
    presses = [e for e in events if e["event"] == "press"]

    def from_injection(results):
        # The benchmark starts a fresh match with no other inputs. Report
        # enqueue-to-result only for an uninterrupted one-to-one sequence.
        # A missing event must never shift all the subsequent pairings.
        if not presses or len(presses) != len(results):
            return None
        delays = []
        for sequence, press in enumerate(presses, start=1):
            result = results.get(sequence)
            if (not result or "seconds" not in press or "seconds" not in result or
                    press["kind"] != result["kind"] or press["seconds"] > result["seconds"]):
                return None
            delays.append((result["seconds"] - press["seconds"]) * 1000)
        return percentiles(delays)

    return {
        "periodic_sends": len(periodic),
        "periodic_hz": (len(periodic) - 1) / (periodic[-1] - periodic[0]),
        "periodic_gap_ms": percentiles(gaps),
        "extra_sends": sum(1 for e in events if e["event"] == "input" and not e["periodic"]),
        "issued": len(presses),
        "feedback_count": len(draws), "reply_count": len(replies),
        "paired_ids": len(draws.keys() & replies.keys()),
        "turn_to_motion_draw_ms": {axis: {"count": len(values), **percentiles(values)}
                                   for axis, values in turns.items()},
        "missed_turns": sum(e["event"] == "missed_turn" for e in events),
        "injected_key_to_frame_post_draw_ms": from_injection(draws),
        "injected_key_to_reply_ms": from_injection(replies),
        "press_to_frame_post_draw_ms": percentiles(e["ms"] for e in draws.values()),
        "press_to_reply_ms": percentiles(e["ms"] for e in replies.values()),
        "press_to_confirmed_shot_ms": percentiles(shots), "confirmed_shots": len(shots),
        "decisions": dict(Counter(e["result"] for e in replies.values())),
        "scope": "Injected keys include Godot event queuing. Press starts at the game handler. "
                 "Turns start at the action state change. Draw is local submission. Replies are from Swift."
    }


def summarize_switches(events, cycles):
    loaded = [e for e in events if e["event"] == "loaded"]
    expected = [region for i in range(int(cycles))
                for region in ("canyon" if i % 2 == 0 else "crossing", "river")]
    if [e["map"] for e in loaded] != expected:
        raise ValueError("Missing or out-of-order map deployment")
    costs = {}
    for region in set(expected):
        visits = [e for e in loaded if e["map"] == region]
        costs[region] = {key: percentiles(e[key] for e in visits)
                         for key in ("ms", "asset_ms", "instantiate_ms", "material_ms", "geometry_ms",
                                     "total_ms", "setup_to_draw_ms") if all(key in e for e in visits)}
    return {"count": len(loaded), "returns": int(cycles), "by_map": costs,
            "load_to_draw_ms": percentiles(e["ms"] for e in loaded), "visits": loaded}


def return_footprints(deployments, rows):
    """Compare the same River Valley view after each return, excluding transition frames."""
    visits = []
    for event in deployments["visits"]:
        if event["map"] != "river":
            continue
        t = event["seconds"]
        ready = [r for r in rows if r.get("scene_elapsed_s") is not None
                 and t + 0.65 <= r["scene_elapsed_s"] < t + 3.0]
        result = {"cycle": event["index"] // 2, "seconds": t}
        for process in ("swift", "godot"):
            key = process + "_footprint_kib"
            charges = [r[key] for r in ready if r.get(key) is not None]
            result[key] = median(charges) if charges else None
        visits.append(result)
    return visits
