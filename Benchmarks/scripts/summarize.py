"""Publish portable aggregates; retain raw traces locally, never infer watts from GPU load."""
import csv,json,statistics,sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
def stats(values):
 values=sorted(values)
 if not values:return None
 return {'median':statistics.median(values),'p95':values[min(len(values)-1,int(len(values)*.95))],'min':values[0],'max':values[-1]}
def summarize(directory):
 meta=json.loads((directory/'run.json').read_text())
 data=list(csv.DictReader((directory/'frames.csv').open()))
 upper=meta['seconds']-30 if meta['background'] else meta['seconds']
 # Ignore first 20 seconds; compare the same 300 seconds of the sustained runs.
 rows=[r for r in data if 20<=float(r['elapsed_s'])<upper]
 if len(rows)<2: raise ValueError('Insufficient steady-state samples')
 times=[float(r['elapsed_s']) for r in rows]
 result={**meta,'steady_samples':len(rows),'steady_seconds':times[-1]-times[0],
  'update_callback_hz':(len(rows)-1)/(times[-1]-times[0]),
  'interval_ms':stats([float(r['interval_ms']) for r in rows]),
  'update_ms':stats([float(r['update_ms']) for r in rows]),
  'actual_dimensions':sorted(set((float(r['width_px']),float(r['height_px'])) for r in rows)),
  'source_directory':directory.name}
 if 'active' in rows[0]:result['foreground_fraction']=statistics.mean(float(r['active']) for r in rows)
 if 'thermal' in rows[0]:result['thermal_states']=sorted(set(int(r['thermal']) for r in rows))
 for key in ['draw_calls','primitives','render_cpu_ms','gpu_ms','video_bytes']:
  if key in rows[0]:
   values=[float(r[key]) for r in rows]
   result[key]=stats(values) if any(values) else None
 offset=meta.get('simulation_start_offset_s') or 0
 process=[r for r in csv.DictReader((directory/'process.csv').open()) if 20+offset<=float(r['elapsed_s'])<upper+offset]
 for key in ['cpu_percent_one_core','rss_kb','system_gpu_percent','system_tiler_percent','system_renderer_percent']:
  result[key]=stats([float(r[key]) for r in process if r[key]])
 if meta['background']:
  bg=[r for r in data if float(r['elapsed_s'])>meta['seconds']-25]
  result['background_callback_hz']=(len(bg)-1)/(float(bg[-1]['elapsed_s'])-float(bg[0]['elapsed_s'])) if len(bg)>1 else 0
  bgp=[r for r in csv.DictReader((directory/'process.csv').open()) if meta['seconds']-20+offset<float(r['elapsed_s'])<meta['seconds']+offset]
  result['background_cpu']=stats([float(r['cpu_percent_one_core']) for r in bgp])
  result['background_system_gpu']=stats([float(r['system_gpu_percent']) for r in bgp if r['system_gpu_percent']])
 trace=directory/'trace-summary.json'
 if trace.exists():result['instruments']=json.loads(trace.read_text())
 validation=directory/'validation.json'
 if validation.exists():result['validation']=json.loads(validation.read_text())
 # The frame API can report a unavailable zero GPU time; do not publish that as 0 ms.
 return result
if __name__=='__main__':
 results=[]
 for directory in sorted((root/'Results/raw').iterdir()):
  if (directory/'run.json').exists() and not (directory/'INVALID.txt').exists():
   meta=json.loads((directory/'run.json').read_text())
   if meta['exit_code']==0 and meta.get('foreground_clock_gate',False):results.append(summarize(directory))
 (root/'Results/summary.json').write_text(json.dumps(results,indent=2)+'\n')
 for r in results:
  print(r['source_directory'], 'Hz',round(r['update_callback_hz'],1),'p95ms',round(r['interval_ms']['p95'],2),'CPU',r['cpu_percent_one_core']['median'],'systemGPU',r['system_gpu_percent']['median'],'pixels',r['actual_dimensions'])
