"""Export aggregate GPU evidence without publishing Instruments' process/environment data.

GPU active time unions overlapping intervals within Instruments render groups.
Auxiliary-only groups and all-process activity are reported separately. None of
these groups establishes display presentation cadence or energy consumption.
"""
import argparse
import json
import math
import subprocess
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path


def export_rows(directory, schema):
    destination = directory / (schema + '.xml')
    if not destination.exists():
        subprocess.run([
            'xcrun', 'xctrace', 'export', '--input', str(directory / 'game.trace'),
            '--xpath', f'/trace-toc/run[@number="1"]/data/table[@schema="{schema}"]',
            '--output', str(destination)
        ], check=True, stdout=subprocess.DEVNULL)
    tree = ET.parse(destination)
    identifiers = {node.attrib['id']: node for node in tree.iter() if 'id' in node.attrib}
    columns = [column.findtext('mnemonic') for column in tree.findall('.//schema/col')]
    rows = []
    for row in tree.findall('.//row'):
        values = {}
        for column, node in zip(columns, row):
            while 'ref' in node.attrib:
                node = identifiers[node.attrib['ref']]
            values[column] = node.text or node.attrib.get('fmt', '')
        rows.append(values)
    return rows


def union_length(intervals):
    total = 0
    end = -1
    for start, stop in sorted(intervals):
        total += max(0, stop - max(start, end))
        end = max(end, stop)
    return total


def percentiles(values):
    ordered = sorted(values)
    if not ordered:
        return {'unavailable': True}
    return {f'p{p}': round(ordered[math.ceil(len(ordered) * p / 100) - 1], 4)
            for p in [50, 95, 99]}


def summarize_gpu(rows):
    frames = defaultdict(list)
    render_groups = set()
    all_intervals = []
    unassigned = 0
    for row in rows:
        if 'Godot (' not in row['process'] or row['state'] != 'Active':
            continue
        start = int(row['start'])
        interval = (start, start + int(row['duration']))
        all_intervals.append(interval)
        if not row['frame-number'].isdigit():
            unassigned += 1
            continue
        key = int(row['frame-number'])
        frames[key].append(interval)
        if row.get('channel-name') in ('Vertex', 'Fragment') or 'Render Command' in row.get('event-label', ''):
            render_groups.add(key)
    # Instruments can assign separate IDs to auxiliary transfers. They are not
    # extra rendered frames. Trim only the first/last render-containing groups.
    ordered = sorted(render_groups, key=lambda key: min(start for start, _ in frames[key]))
    complete = [frames[key] for key in ordered[1:-1]]
    auxiliary = [values for key, values in frames.items() if key not in render_groups]
    active = union_length(all_intervals)
    span = max(stop for _, stop in all_intervals) - min(start for start, _ in all_intervals) if all_intervals else 0
    return {
        'metal_gpu_active_ms': percentiles([union_length(group) / 1e6 for group in complete]),
        'instruments_render_groups': len(complete),
        'render_boundary_groups_excluded': min(2, len(ordered)),
        'auxiliary_only_groups': len(auxiliary),
        'auxiliary_only_group_active_ms': percentiles([union_length(group) / 1e6 for group in auxiliary]),
        'unassigned_active_intervals': unassigned,
        'all_process_active_ms': round(active / 1e6, 4),
        'observed_active_interval_span_ms': round(span / 1e6, 4) if span else None,
        'active_fraction_of_observed_span': active / span if span else None,
        'method': 'Union of all active intervals within each Instruments render-containing group; '
                  'first/last render groups excluded from those percentiles. Auxiliary-only groups '
                  'are separate and include boundaries. All-process union includes every active '
                  'Godot interval, including unassigned IDs and trace boundaries; overlapping '
                  'categories must not be summed. Observed span runs from first active start to '
                  'last active end, not the configured trace duration.'
    }


def summarize(directory):
    gpu = summarize_gpu(export_rows(directory, 'metal-gpu-intervals'))
    thermal = export_rows(directory, 'device-thermal-state-intervals')
    presented = export_rows(directory, 'ca-client-presented-handler')
    result = {
        **gpu,
        'thermal_intervals': thermal,
        'presented_handler_rows': len(presented),
        'limitations': 'GPU evidence covers only the trace interval. Consult the run tracing '
                       'policy for overlap with frame-cadence sampling. GPU active time does '
                       'not measure power or display presentation.'
    }
    (directory / 'metal-summary.json').write_text(json.dumps(result, indent=2) + '\n')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('directory', type=Path)
    print(json.dumps(summarize(parser.parse_args().directory), indent=2))
