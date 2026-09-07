"""Create a portable figure from completed, foreground-validated measurements."""
import json
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Patch

root = Path(__file__).resolve().parents[1] / 'Results'
data = json.loads((root / 'summary.json').read_text())
engines = ['realitykit', 'godot-mobile', 'godot-forward']
labels = ['RealityKit', 'Godot Mobile', 'Godot Forward+']
colors = ['#bb6556', '#467da3', '#4d876b']
metrics = [('update_callback_hz', 'Application updates / second', None),
           ('cpu_percent_one_core', 'CPU % of one logical core', 'median'),
           ('gpu_active_ms_per_traced_frame_median', 'GPU active ms / traced frame', None)]
fig, axes = plt.subplots(1, 3, figsize=(13, 4.6))
for ax, (key, title, aggregate) in zip(axes, metrics):
    for i, engine in enumerate(engines):
        for j, width in enumerate([2560, 6016]):
            candidates = [r for r in data if r['engine'] == engine and r['width'] == width
                          and r['mesh'] == 'budget' and not r['background']]
            if not candidates:
                continue
            result = max(candidates, key=lambda r: r['seconds'])
            value = result.get('instruments', {}).get(key) if key.startswith('gpu_active_') else result.get(key)
            if aggregate and value:
                value = value[aggregate]
            if value is None:
                continue
            x = j + (i - 1) * 0.24
            ax.bar(x, value, width=0.22, color=colors[i], label=labels[i] if j == 0 else None,
                   hatch='//' if result['seconds'] < 320 else None)
            ax.text(x, value, f'{value:.1f}', ha='center', va='bottom', fontsize=9)
    ax.set_title(title, fontsize=11, loc='left', pad=14)
    ax.set_xticks([0, 1], ['2560 × 1440', '6016 × 3260'])
    ax.set_ylim(bottom=0, top=ax.get_ylim()[1] * 1.14)
    ax.spines[['top', 'right']].set_visible(False)
    ax.grid(axis='y', alpha=0.15)
    ax.set_axisbelow(True)
fig.legend(handles=[Patch(color=c, label=l) for c, l in zip(colors, labels)],
           loc='upper left', bbox_to_anchor=(0.045, 0.90), ncol=3, frameon=False, fontsize=10)
fig.suptitle('Incursion 2 — same battlefield, camera width and effects', x=0.05, ha='left', fontsize=15)
fig.text(0.05, 0.015, 'M5 Max • Solid bars: five measured minutes; hatched: one-minute screening. '
         'GPU: short Instruments samples, not power or whole-frame latency.', fontsize=8)
fig.tight_layout(rect=[0.02, 0.06, 1, 0.93])
fig.savefig(root / 'comparison.png', dpi=180)
fig.savefig(root / 'comparison.pdf')
