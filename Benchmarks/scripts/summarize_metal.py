"""Export aggregate GPU evidence without publishing Instruments' process/environment data.

GPU active time unions overlapping encoder intervals within each Godot frame.
It is GPU execution time, not display presentation cadence or energy consumption.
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


def summarize(directory):
    frames = defaultdict(list)
    unassigned = 0
    for row in export_rows(directory, 'metal-gpu-intervals'):
        if 'Godot (' not in row['process'] or row['state'] != 'Active':
            continue
        if not row['frame-number'].isdigit():
            unassigned += 1
            continue
        start = int(row['start'])
        frames[int(row['frame-number'])].append((start, start + int(row['duration'])))
    # The trace may begin/end in the middle of a frame. Drop both boundary frames.
    complete = [frames[key] for key in sorted(frames)[1:-1]]
    thermal = export_rows(directory, 'device-thermal-state-intervals')
    presented = export_rows(directory, 'ca-client-presented-handler')
    result = {
        'metal_gpu_active_ms': percentiles([union_length(frame) / 1e6 for frame in complete]),
        'metal_frames': len(complete),
        'unassigned_gpu_intervals_excluded': unassigned,
        'method': 'Union of Godot Active GPU intervals per frame, excluding trace boundary frames.',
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
