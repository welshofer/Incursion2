"""Summarize process-attributed GPU intervals and presentation callback samples."""
from pathlib import Path
import argparse,collections,json,statistics,xml.etree.ElementTree as ET

def rows(path):
 tree=ET.parse(path); ids={e.attrib['id']:e for e in tree.iter() if 'id' in e.attrib}
 def resolve(e): return ids[e.attrib['ref']] if 'ref' in e.attrib else e
 def value(e):
  e=resolve(e)
  return e.text if e.text and e.text.strip() else e.attrib.get('fmt','')
 def label(e): return resolve(e).attrib.get('fmt',value(e))
 return tree.findall('.//row'),value,label

def union(intervals):
 result=[]
 for a,b in sorted(intervals):
  if result and a<=result[-1][1]: result[-1][1]=max(result[-1][1],b)
  else: result.append([a,b])
 return sum(b-a for a,b in result)

def summarize(root):
 meta=json.loads((root/'run.json').read_text());name='Incursion2' if meta['engine']=='realitykit' else 'Godot'; pid=meta['pid']
 result={}
 path=root/'metal-gpu-intervals.xml'
 if path.exists():
  data,v,label=rows(path);channels=collections.defaultdict(list);byframe=collections.defaultdict(list)
  for r in data:
   if f'({pid})' not in label(r[10]): continue
   start=float(v(r[0]))/1e9; end=start+float(v(r[1]))/1e9
   if label(r[7])!='Active':continue
   channels[label(r[2])].append((start,end));byframe[v(r[3])].append((start,end))
  allints=[x for c in channels.values() for x in c]
  if allints:
   span=max(b for a,b in allints)-min(a for a,b in allints)
   result['gpu_capture_span_s']=span
   result['gpu_active_union_s']=union(allints)
   result['gpu_active_union_fraction']=union(allints)/span
   result['gpu_channel_active_s']={k:union(x) for k,x in channels.items()}
   frame_ms=sorted(union(x)*1000 for k,x in byframe.items() if k and k!='0')
   if frame_ms: result['gpu_active_ms_per_traced_frame_median']=statistics.median(frame_ms);result['gpu_active_ms_per_traced_frame_p95']=frame_ms[int(len(frame_ms)*.95)]
 path=root/'ca-client-presented-handler.xml'
 if path.exists():
  data,v,label=rows(path);times=[];status=collections.Counter()
  for r in data:
   if f'({pid})' not in label(r[6]):continue
   status[v(r[2])]+=1
   # Use the trace-relative presentation callback timestamp. The absolute at-time
   # column is not in the same clock units in these macOS captures.
   if v(r[2])=='2': times.append(float(v(r[0]))/1e9)
  times=sorted(set(times));deltas=sorted((b-a)*1000 for a,b in zip(times,times[1:]) if b>a)
  result['presentation_status_counts']=dict(status)
  result['presentation_sample_usable']=len(times)>=30 and len(times)>=sum(status.values())*.9
  if deltas:
   result['presentation_callbacks']=len(times);result['presentation_span_s']=times[-1]-times[0]
   result['presentation_callback_hz']=(len(times)-1)/(times[-1]-times[0])
   result['presentation_interval_ms_median']=statistics.median(deltas)
   result['presentation_interval_ms_p95']=deltas[int(len(deltas)*.95)]
  if not result['presentation_sample_usable']:
   result['presentation_note']='Too few status-2 callbacks or mixed callback statuses; do not interpret their cadence as displayed FPS.'
 (root/'trace-summary.json').write_text(json.dumps(result,indent=2)+'\n')
 return result
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('directories',nargs='+',type=Path);a=p.parse_args()
 for path in a.directories:print(path.name,json.dumps(summarize(path)))
