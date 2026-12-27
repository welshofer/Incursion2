import tempfile
import unittest
from pathlib import Path

from playable_display import display_surfaces, display_summary, display_swaps
from playable_timings import (return_footprints, summarize_controls, summarize_delivery,
                              summarize_frames, summarize_resources, summarize_switches)


class PlayableTimingTests(unittest.TestCase):
    def test_hitch_context_distinguishes_queued_reads_from_slow_simulation(self):
        sample = dict(draw_calls=110, render_interval_ms=16, gpu_ms=0, render_cpu_ms=1,
                      draw_to_process_ms=15, poll_ms=0.3, update_ms=0.2, submit_ms=0.5)
        event = dict(event="bridge", simulation_ms=[0.15, 0.18], encode_ms=0.3,
                     decode_ms=0.1, send_gap_ms=66.7, dropped_ticks=0)
        samples = [dict(sample, seconds=598.0, events=[dict(event, seconds=597.99)]),
                   dict(sample, seconds=598.7, render_interval_ms=700, draw_to_process_ms=199,
                        events=[dict(event, seconds=598.699), dict(event, seconds=598.7),
                                dict(event="pipelines", draw=9, seconds=598.7)]),
                   dict(sample, seconds=599.1, events=[dict(event, seconds=599.099)])]
        trace = summarize_frames({"config": {}, "samples": samples})
        context = trace["pause_context"][0]
        self.assertEqual(context["window_indices"], [0, 1])
        self.assertEqual(context["activity"][0]["draw"], 9)
        self.assertEqual(len(context["reads"]), 3)
        self.assertAlmostEqual(context["reads"][1]["offset_ms"], -1)
        self.assertEqual(context["reads"][2]["send_gap_ms"], 66.7)
        self.assertEqual(trace["render_pauses_over_50ms"][0]["draw_to_process_ms"], 199)

    def test_invalid_metal_texture_counter_does_not_invalidate_node_counts(self):
        event = dict(event="resources", objects=16, nodes=5, resources=9,
                     video_bytes=1000, texture_bytes=300, buffer_bytes=500)
        result = summarize_resources([event, dict(event, texture_bytes=2 ** 64 - 1, nodes=4)])
        self.assertTrue(result["texture_bytes"]["unavailable"])
        self.assertEqual(result["texture_bytes"]["invalid_samples"], 1)
        self.assertEqual(result["nodes"]["last"], 4)
        self.assertEqual(result["buffer_bytes"]["max"], 500)
        with self.assertRaises(ValueError):
            summarize_resources([])

    def test_delivery_detects_late_bunching_with_constant_throughput(self):
        events = [{"seconds": 30 + i / 15} for i in range(450)]
        events += [{"seconds": 60 + i / 5} for i in range(300)]
        result = summarize_delivery(events)
        self.assertAlmostEqual(result["first_minute"]["hz"], 15)
        self.assertAlmostEqual(result["after_first_minute"]["hz"], 5)
        self.assertEqual(result["after_first_minute"]["gaps_over_150ms"], 299)

    def test_bridge_costs_and_pauses_are_not_repeated_between_frames(self):
        sample = {"draw_calls": 100, "render_interval_ms": 16, "gpu_ms": 0, "render_cpu_ms": 1}
        event = {"event": "bridge", "simulation_ms": [0.1, 0.3], "encode_ms": 0.5, "decode_ms": 0.4, "send_gap_ms": 66.7,
                 "dropped_ticks": 0}
        trace = {"config": {}, "samples": [sample, dict(sample, render_interval_ms=60, events=[event])]}
        summary = summarize_frames(trace)
        self.assertEqual(summary["simulation_ms"]["count"], 2)
        self.assertEqual(summary["encode_ms"]["count"], 1)
        self.assertAlmostEqual(summary["send_gap_ms"]["p95"], 66.7)
        self.assertTrue(summary["gpu_ms"]["unavailable"])
        self.assertEqual(len(summary["render_pauses_over_50ms"]), 1)
        with self.assertRaises(ValueError):
            summarize_frames(dict(trace, events_dropped=1))

    def test_tap_draw_reply_and_held_input_are_different(self):
        summary = summarize_controls([
            {"event": "input", "periodic": True, "seconds": i / 30} for i in range(11)
        ] + [
            {"event": "press"}, {"event": "input", "periodic": False, "seconds": 0.1},
            {"event": "feedback", "id": 1, "ms": 12},
            {"event": "reply", "id": 1, "kind": "fire", "result": "accepted", "ms": 64}
        ])
        self.assertAlmostEqual(summary["periodic_hz"], 30)
        self.assertEqual(summary["extra_sends"], 1)
        self.assertEqual(summary["paired_ids"], 1)
        self.assertEqual(summary["press_to_frame_post_draw_ms"]["p95"], 12)
        self.assertEqual(summary["press_to_confirmed_shot_ms"]["p95"], 64)

    def test_injected_key_time_includes_the_queue_and_requires_complete_pairs(self):
        events = [
            {"event": "input", "periodic": True, "seconds": 1.0},
            {"event": "press", "kind": "mine", "seconds": 1.01},
            {"event": "input", "periodic": True, "seconds": 1.033},
            {"event": "feedback", "id": 1, "kind": "mine", "ms": 16, "seconds": 1.043},
            {"event": "reply", "id": 1, "kind": "mine", "result": "accepted", "ms": 30, "seconds": 1.057},
        ]
        result = summarize_controls(events)
        self.assertAlmostEqual(result["injected_key_to_frame_post_draw_ms"]["p95"], 33)
        self.assertAlmostEqual(result["injected_key_to_reply_ms"]["p95"], 47)
        self.assertEqual(result["press_to_frame_post_draw_ms"]["p95"], 16)
        events[-1]["id"] = 2
        self.assertIsNone(summarize_controls(events)["injected_key_to_reply_ms"])
        events.append({"event": "press", "kind": "fire", "seconds": 1.36})
        self.assertIsNone(summarize_controls(events)["injected_key_to_frame_post_draw_ms"])

    def test_map_sample_must_be_on_river_after_a_settled_return(self):
        events = [{"event": "loaded", "seconds": i * 3, "map": name, "index": i, "ms": 55}
                  for i, name in enumerate(["canyon", "river", "crossing", "river"], start=1)]
        with self.assertRaises(ValueError):
            summarize_switches(events[:-1], 2)
        deployments = summarize_switches(events, 2)
        rows = [{"scene_elapsed_s": t, "godot_footprint_kib": n}
                for t, n in [(6.1, 1000), (7, 10), (8, 20), (9, 1000), (13, 12)]]
        result = return_footprints(deployments, rows)
        self.assertEqual([r["godot_footprint_kib"] for r in result], [15, 12])
        self.assertIsNone(result[0]["swift_footprint_kib"])

    def test_display_uses_matching_frames_and_warmup_and_excludes_repeat_composites(self):
        xml = "<node><schema>" + "".join(
            f"<col><mnemonic>{s}</mnemonic></col>" for s in ["start", "display-name", "event-label"]
        ) + "</schema>"
        for i, (time, pid, frame) in enumerate([(0, 42, 0), (1000, 42, 1), (1016, 22, 2),
                                                (1033, 42, 1), (1066, 42, 3), (2000, 42, 4)]):
            name = '<n id="9">one</n>' if not i else '<n ref="9"/>'
            xml += f'<row><t>{time * 1000000}</t>{name}<s fmt="Godot ({pid}):Frame {frame}:Surface 7"/></row>'
        with tempfile.TemporaryDirectory() as d:
            table = Path(d) / "trace.xml"
            table.write_text(xml + "</node>")
            swaps = display_swaps(table, 42, 12, 12, 1, 1)
            self.assertEqual(swaps, [(1.0, 1), (1.066, 3)])
            summary = display_summary(swaps, 1)
            self.assertEqual(len(summary["presented_pauses_over_50ms"]), 1)
            self.assertAlmostEqual(summary["verified_presentation_ms"]["p99"], 66)
            self.assertEqual(summary["skipped_display_frame_ids"], 1)
            self.assertEqual(summary["cpu_to_display_ms"], {"count": 0})

    def test_display_latency_follows_only_the_first_swap_of_this_games_frames(self):
        columns = ("start", "display-name", "event-label", "cpu-to-display-latency")
        xml = "<node><schema>" + "".join(f"<col><mnemonic>{k}</mnemonic></col>" for k in columns) + "</schema>"
        for t, pid, frame, delay in [(1, 42, 4, '<d id="5">18500000</d>'), (2, 42, 4, '<d>80000000</d>'),
                                      (3, 7, 5, '<d>6000000</d>'), (4, 42, 6, '<d ref="5"/>'),
                                      (5, 42, 1, '<d/>')]:
            xml += f'<row><t>{t * 1000000}</t><n>main</n><s fmt="Godot ({pid}):Frame {frame}:Surface 7"/>{delay}</row>'
        with tempfile.TemporaryDirectory() as d:
            table = Path(d) / "trace.xml"
            table.write_text(xml + "</node>")
            swaps, latencies = display_surfaces(table, 42, 12, 12, 0, 1)
        self.assertEqual(latencies, [18.5, 18.5])
        summary = display_summary(swaps, 1, latencies)
        self.assertEqual(summary["cpu_to_display_ms"]["p95"], 18.5)
        self.assertEqual(summary["presented_frames"], 3)
        self.assertIsNone(summary["skipped_display_frame_ids"])
