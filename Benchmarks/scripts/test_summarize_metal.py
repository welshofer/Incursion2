import unittest

from summarize_metal import summarize_gpu


def interval(group, start_ms, duration_ms, channel='Compute', label='Blit Command', **extra):
    return {'frame-number': str(group), 'start': str(int(start_ms * 1e6)),
            'duration': str(int(duration_ms * 1e6)), 'channel-name': channel,
            'event-label': label, 'process': 'Godot (123)', 'state': 'Active', **extra}


class GPUAggregationTests(unittest.TestCase):
    def test_auxiliary_ids_do_not_halve_the_render_group_median(self):
        rows = [interval(2, 0, 1, 'Vertex'), interval(6, 10, 1, 'Fragment'),
                interval(4, 2, 2, 'Vertex'), interval(4, 3, 2, 'Fragment'),
                interval(4, 5, 1), interval(3, 3, 0.5),
                interval('unknown', 6, 1),
                interval(99, 0, 100, process='Other (456)'),
                interval(4, 0, 100, state='Pending')]
        result = summarize_gpu(rows)
        self.assertEqual(result['instruments_render_groups'], 1)
        self.assertEqual(result['render_boundary_groups_excluded'], 2)
        self.assertEqual(result['metal_gpu_active_ms'], {'p50': 4, 'p95': 4, 'p99': 4})
        self.assertEqual(result['auxiliary_only_groups'], 1)
        self.assertEqual(result['auxiliary_only_group_active_ms']['p50'], 0.5)
        self.assertEqual(result['unassigned_active_intervals'], 1)
        self.assertEqual(result['all_process_active_ms'], 7)
        self.assertEqual(result['observed_active_interval_span_ms'], 11)
        self.assertAlmostEqual(result['active_fraction_of_observed_span'], 7 / 11)

    def test_render_label_classifies_work_without_vertex_channel(self):
        rows = [interval(i, i * 3, 2, label='Command Buffer:Render Command 3') for i in range(3)]
        result = summarize_gpu(rows)
        self.assertEqual(result['instruments_render_groups'], 1)
        self.assertEqual(result['metal_gpu_active_ms']['p50'], 2)
        self.assertEqual(result['auxiliary_only_groups'], 0)

    def test_empty_or_auxiliary_only_trace_does_not_claim_render_measurements(self):
        for rows in ([], [interval(1, 1, 1)]):
            result = summarize_gpu(rows)
            self.assertEqual(result['instruments_render_groups'], 0)
            self.assertEqual(result['metal_gpu_active_ms'], {'unavailable': True})
        self.assertIsNone(summarize_gpu([])['active_fraction_of_observed_span'])


if __name__ == '__main__':
    unittest.main()
