"""Run one visible renderer at a time, collect samples and a late Instruments capture."""
import argparse, csv, json, os, pathlib, re, shutil, statistics, subprocess, time, hashlib, collections
p=argparse.ArgumentParser();p.add_argument('engine',choices=['realitykit','godot-mobile','godot-forward']);p.add_argument('--seconds',type=int,default=320);p.add_argument('--width',type=int,default=2560);p.add_argument('--height',type=int,default=1440);p.add_argument('--mesh',choices=['original','budget'],default='budget');p.add_argument('--background',action='store_true');p.add_argument('--no-effects',action='store_true');p.add_argument('--trace',action='store_true');p.add_argument('--name');a=p.parse_args()
root=pathlib.Path(__file__).resolve().parents[2]
name=a.name or f'{a.engine}-{a.mesh}-{a.width}x{a.height}'
out=root/'Benchmarks/Results/raw'/name;out.mkdir(parents=True,exist_ok=True)
env={k:os.environ[k] for k in ['HOME','USER','LOGNAME','PATH','TMPDIR','LANG'] if k in os.environ}
env.update(INC2_BENCH_FIXTURE=str(root/'Benchmarks/Godot/fixture'),INC2_BENCH_OUTPUT=str(out),INC2_BENCH_SECONDS=str(a.seconds),INC2_BENCH_WIDTH=str(a.width),INC2_BENCH_HEIGHT=str(a.height),INC2_BENCH_MESH_MODE=a.mesh,INC2_BENCH_PARTICLES='0' if a.no_effects else '1',INC2_BENCH_BACKGROUND='1' if a.background else '0')
if a.engine=='realitykit': cmd=[str(root/'Benchmarks/.derived/Build/Products/Release/Incursion2.app/Contents/MacOS/Incursion2'),'--benchmark']
else: cmd=[str(root/'Benchmarks/.tools/Godot.app/Contents/MacOS/Godot'),'--path',str(root/'Benchmarks/Godot'),'--rendering-method','mobile' if a.engine=='godot-mobile' else 'forward_plus','--rendering-driver','metal']
fixture_path=root/'Benchmarks/Godot/fixture/scene.json'
if a.engine!='realitykit':
 fixture=json.loads(fixture_path.read_text())
 assert fixture.get('mesh_mode', 'original')==a.mesh, 'Run RealityKit in the requested mesh mode first.'
log=open(out/'run.log','w'); proc=subprocess.Popen(cmd,env=env,stdout=log,stderr=subprocess.STDOUT,cwd=root)
print(json.dumps({'event':'started','name':name,'pid':proc.pid,'output':str(out)}),flush=True)
with open(out/'process.csv','w') as f:
 writer=csv.writer(f);writer.writerow(['elapsed_s','cpu_percent_one_core','rss_kb','system_gpu_percent','system_tiler_percent','system_renderer_percent'])
 started=time.monotonic();trace=None;trace_started=False;simulation_offset=None;last_frame_change=started;last_frame_size=0
 caffeinate=subprocess.Popen(['caffeinate','-di','-w',str(proc.pid)],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 while proc.poll() is None:
  elapsed=time.monotonic()-started
  frame_path=out/'frames.csv'
  if frame_path.exists():
   size=frame_path.stat().st_size
   if size!=last_frame_size:
    last_frame_change=time.monotonic();last_frame_size=size
    if simulation_offset is None:
     with frame_path.open() as ff:
      ff.readline();first=ff.readline().split(',')[0]
     if first:simulation_offset=elapsed-float(first)
  if elapsed>60 and time.monotonic()-last_frame_change>20:
   (out/'INVALID.txt').write_text('No rendering frame delivery for 20 seconds; run discarded.\n')
   proc.terminate();break
  result=subprocess.run(['ps','-p',str(proc.pid),'-o','%cpu=,rss='],capture_output=True,text=True).stdout.split()
  gpu=subprocess.run(['ioreg','-r','-c','AGXAccelerator','-l'],capture_output=True,text=True).stdout
  def metric(k):
   m=re.search(r'"'+re.escape(k)+r'"=(\d+)',gpu);return int(m.group(1)) if m else ''
  if len(result)==2: writer.writerow([round(elapsed,3),*result,metric('Device Utilization %'),metric('Tiler Utilization %'),metric('Renderer Utilization %')]);f.flush()
  if a.trace and not trace_started and elapsed>max(15,a.seconds-45):
   trace_started=True
   trace=subprocess.Popen(['xcrun','xctrace','record','--template','Game Performance','--attach',str(proc.pid),'--time-limit','10s','--output',str(out/'gpu.trace'),'--no-prompt'],env=env,stdout=open(out/'trace.log','w'),stderr=subprocess.STDOUT)
   print(json.dumps({'event':'trace_started','name':name,'elapsed':elapsed}),flush=True)
  if elapsed > a.seconds+120: proc.terminate();raise RuntimeError('Benchmark failed to exit after its declared duration')
  time.sleep(1)
 proc.wait(timeout=15)
 if trace: trace.wait(timeout=90)
 caffeinate.wait(timeout=15)
log.close()
metadata={'engine':a.engine,'mesh':a.mesh,'width':a.width,'height':a.height,'seconds':a.seconds,'effects':not a.no_effects,'background':a.background,'exit_code':proc.returncode,'pid':proc.pid,'wall_seconds':time.monotonic()-started,'trace':trace_started,'simulation_start_offset_s':simulation_offset}
fixture=json.loads(fixture_path.read_text());counts=collections.Counter(n['mesh'] for n in fixture['nodes'] if 'mesh' in n)
metadata['fixture_sha256']=hashlib.sha256(fixture_path.read_bytes()).hexdigest()
metadata['model_instances']=sum(counts.values())
metadata['scene_triangles']=sum(counts[i]*sum(len(part['indices'])//3 for part in mesh['parts']) for i,mesh in enumerate(fixture['meshes']))
(out/'run.json').write_text(json.dumps(metadata,indent=2)+'\n')
print(json.dumps({'event':'finished',**metadata}),flush=True)
