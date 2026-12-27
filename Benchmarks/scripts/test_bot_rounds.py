import csv
import tempfile
import unittest
from pathlib import Path

from run_bot_rounds import ROTATIONS, class_results, path_summary, summary, write_rounds


class BotRoundTests(unittest.TestCase):
    def test_rotated_classes_count_both_vanguards_and_require_each_pair_once(self):
        games = [dict(field="canyon_pass", seed=1, swapped=False, scoutSlot=scout, juggernautSlot=heavy,
                      winner=1, kills=[1, 2, 3, 4], live=[600] * 4, contact=[90, 0, 70, 20],
                      bySlot=[{}, {"damage": 11}, {}, {"deaths": 1, "neutralDeaths": 1}])
                 for scout, heavy in ROTATIONS]
        report = class_results(games)
        self.assertEqual(report["Vanguard"]["entries"], 24)
        self.assertEqual(report["Vanguard"]["wins_by_slot"], [6, 0, 0, 0])
        for name in ("Scout", "Juggernaut"):
            self.assertEqual(report[name]["entries"], 12)
            self.assertEqual(report[name]["wins"], 3)
            self.assertEqual(report[name]["kills"], 30)
            self.assertEqual(report[name]["neutral_gun_deaths"], 3)
            self.assertEqual(report[name]["damage_dealt"], 33)
        for bad in [games[:-1], games[:-1] + games[:1], games + games[-1:]]:
            with self.assertRaisesRegex(ValueError, "slot pairing"):
                class_results(bad)

    def test_path_windows_exclude_contact_and_deaths_even_without_drive_intent(self):
        trace = [[[i % 10, 0, 1, 0, 0], [0, i, 1, 0, 0],
                  [0, 0, int(i != 50), 0, 1], [0, 0, 1, int(i == 60), 1]]
                 for i in range(91)]
        self.assertEqual(path_summary([dict(trace=trace)]),
                         dict(windows_90s_alive_no_rival=4, min_longer_axis_tiles=0.9, windows_under_3_tiles=2))

    def test_weighted_time_visibility_and_high_scores_have_distinct_denominators(self):
        draw = dict(field="river_valley", swapped=False, seed=1, ticks=21600, winner=0,
                    quiet=[21600, 0, 0, 0], live=[21600] * 4, contact=[0] * 4, firstSight=[-1] * 4,
                    stalledSeconds=[0, 0, 693, 0], standoffTicks=[0] * 4, kills=[0, 0, 0, 0], deaths=4, neutralDeaths=4,
                    captures=0, defenses=0, contests=0, tools={})
        win = dict(draw, swapped=True, ticks=10800, winner=3, quiet=[0] * 4, live=[9000] * 4,
                   contact=[4500] * 4, firstSight=[30, 1800, 1801, 60], kills=[0, 4, 10, 5],
                   deaths=20, neutralDeaths=1, standoffTicks=[0, 120, 0, 330], contests=20, tools={"mines": 1})
        result = summary([draw, win])
        self.assertEqual(result["quiet_pct"], 16.667)
        self.assertEqual(result["contact_pct"], 14.706)
        self.assertEqual(result["first_sight_median_s"], 31)
        self.assertEqual(result["no_contact_by_60s"], 5)
        self.assertEqual(result["never_saw_rival"], 4)
        self.assertEqual(result["median_high_score"], 5)
        self.assertEqual(result["longest_standoff_s"], 11)
        self.assertEqual(result["wins_by_slot"], [0, 0, 1, 0])
        self.assertEqual(result["kills_by_slot"], [0, 4, 10, 5])
        self.assertEqual(result["contests"], 1)
        self.assertEqual(result["tools"]["shots"], 0)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "rounds.csv"
            write_rounds([draw, win], path)
            with path.open() as report:
                a, b = csv.DictReader(report)
            self.assertEqual(a["first_sight_tick_4"], "-1")
            self.assertEqual(a["longest_stalled_s"], "693")
            self.assertEqual(b["contact_ticks"], "18000")
            self.assertEqual(b["contested_gun_ticks"], "20")
            self.assertEqual(b["mines"], "1")
            self.assertEqual(b["nuke"], "0")
