import unittest

from playable_memory import physical_memory, resident_memory


class PlayableMemoryTests(unittest.TestCase):
    def test_footprint_windows_use_only_successful_measurements(self):
        rows = [{"scene_elapsed_s": t, "swift_footprint_kib": a, "godot_footprint_kib": b}
                for t, a, b in [(None, 500, 500), (5, 800, 44), (6, 10, 60),
                                (25, 17, 51), (30, 80, None), (35, 10, 500)]]
        result = physical_memory(rows, 5, 30)
        self.assertEqual(result["paired_sum"]["first_median_kib"], 70)
        self.assertIsNone(result["paired_sum"]["last_median_kib"])
        self.assertEqual(result["swift"]["last_median_kib"], 80)
        self.assertEqual(result["paired_sum"]["sampled_peak_kib"], 70)
        self.assertEqual(result["godot"]["samples"], 2)
    def test_active_window_excludes_startup_and_uses_coincident_peaks(self):
        rows = [{"scene_elapsed_s": t, "swift_rss_kb": a, "godot_rss_kb": b}
                for t, a, b in [(None, 800, 900), (5, 900, 900), (6, 100, 25),
                                (8, 40, 90), (10, 850, 900)]]
        result = resident_memory(rows, warmup=5, duration=5)
        self.assertEqual(result["swift"], {"samples": 2, "median_kib": 70, "sampled_peak_kib": 100})
        self.assertEqual(result["godot"]["median_kib"], 57.5)
        self.assertEqual(result["paired_sum"]["sampled_peak_kib"], 130)

    def test_unpaired_observations_stay_separate(self):
        result = resident_memory([{"scene_elapsed_s": 1, "swift_rss_kb": 80},
                                  {"scene_elapsed_s": 2, "godot_rss_kb": 55}], 0, 4)
        self.assertEqual(result["swift"]["samples"], 1)
        self.assertEqual(result["godot"]["sampled_peak_kib"], 55)
        self.assertEqual(result["paired_sum"],
                         {"samples": 0, "median_kib": None, "sampled_peak_kib": None})

    def test_no_active_samples_do_not_look_like_zero_usage(self):
        result = resident_memory([], 10, 20)
        for key in ("swift", "godot", "paired_sum"):
            self.assertIsNone(result[key]["median_kib"])
            self.assertIsNone(result[key]["sampled_peak_kib"])
