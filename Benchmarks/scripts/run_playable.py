"""Run the shipping scene with a fixed workload and retain CPU/GPU trace evidence."""
import argparse,csv,hashlib,json,math,os,platform,statistics,subprocess,time,shutil
from pathlib import Path
from playable_memory import resident_memory
p=argparse.ArgumentParser();p.add_argument('name');p.add_argument('--trace',action='store_true');p.add_argument('--app',type=Path);p.add_argument('--baseline-art');p.add_argument('--width',type=int,default=1920);p.add_argument('--height',type=int,default=1080)
p.add_argument('--fullscreen',action='store_true');p.add_argument('--span',type=float,default=36)
p.add_argument('--warmup',type=float,default=30);p.add_argument('--duration',type=float,default=600)
p.add_argument('--workload',choices=['normal','normal-effects','legacy-stress'],default='normal')
p.add_argument('--battle-length',choices=['short','strategic'],default='short')
p.add_argument('--effects-per-second',type=float,default=4)
args=p.parse_args()
if not all(math.isfinite(v) for v in [args.width,args.height,args.span,args.duration,args.warmup,args.effects_per_second]) or min(args.width,args.height,args.span,args.duration)<=0 or args.warmup<0 or args.effects_per_second<0:
    p.error('Dimensions, span and duration must be positive; warmup/effects must be nonnegative')
root=Path(__file__).resolve().parents[2];out=root/'Benchmarks/Results/raw'/args.name
out.mkdir(parents=True,exist_ok=False)
bundle=(args.app or root/'DerivedData/Build/Products/Release/Incursion2.app').resolve()
if args.baseline_art:
    baseline=out/'Baseline.app';shutil.copytree(bundle,baseline);bundle=baseline
    game=bundle/'Contents/Resources/GodotGame'
    for target,source in [('legacy_models.gd','battlefield_models.gd'),('terrain.gdshader','terrain.gdshader')]:
        content=subprocess.check_output(['git','show',args.baseline_art+':GodotGame/'+source],cwd=root)
        (game/target).write_bytes(content)
    source=game/'scene_assets.gd';text=source.read_text()
    text=text.replace('var models','var models\nvar legacy_models')
    text=text.replace('models=preload("res://battlefield_models.gd").new(self)','models=preload("res://battlefield_models.gd").new(self)\n\tlegacy_models=load("res://legacy_models.gd").new(self)')
    text=text.replace('return models.tank(player,tank_class)','return legacy_models.tank(player,tank_class)');source.write_text(text)
    subprocess.run(['codesign','--force','--sign','-',str(bundle)],check=True)
app=bundle/'Contents/MacOS/Incursion2'
config=dict(width=args.width,height=args.height,fullscreen=args.fullscreen,span=args.span,warmup=args.warmup,duration=args.duration,workload=args.workload,battleLength=args.battle_length,effects_per_second=args.effects_per_second)
(out/'frames.json.config.json').write_text(json.dumps(config))
command=[str(app),'--playable-benchmark',str(out/'frames.json')]
log=(out/'native.log').open('w');proc=subprocess.Popen(command,stdout=log,stderr=subprocess.STDOUT,cwd=root)
rows=[];started=time.monotonic();child=None;trace=None
try:
    while proc.poll() is None and time.monotonic()-started<args.warmup+args.duration+90:
        elapsed=time.monotonic()-started
        marker=out/'frames.json.started'
        scene_elapsed=time.time()-float(marker.read_text()) if marker.exists() else None
        if child is None:
            children=subprocess.run(['pgrep','-P',str(proc.pid)],capture_output=True,text=True).stdout.split()
            if children:child=int(children[0])
        row={'elapsed_s':round(elapsed,2),'scene_elapsed_s':round(scene_elapsed,2) if scene_elapsed is not None else None}
        for name,pid in [('swift',proc.pid),('godot',child)]:
            if pid is None:continue
            values=subprocess.run(['ps','-p',str(pid),'-o','%cpu=,rss='],capture_output=True,text=True).stdout.split()
            if len(values)==2:row[name+'_cpu']=float(values[0]);row[name+'_rss_kb']=int(values[1])
        rows.append(row)
        if args.trace and child and scene_elapsed is not None and scene_elapsed>=args.warmup and trace is None:
            trace=subprocess.Popen(['xcrun','xctrace','record','--template','Game Performance','--attach',str(child),'--time-limit','10s','--output',str(out/'game.trace'),'--no-prompt'],stdout=(out/'trace.log').open('w'),stderr=subprocess.STDOUT)
        time.sleep(1)
    if proc.poll() is None:raise RuntimeError('Playable benchmark timed out')
    if trace:trace.wait(timeout=45)
    frames=json.loads((out/'frames.json').read_text())
    if frames.get('error') or frames['headless'] or frames['viewport_px'] != [args.width,args.height] or frames['camera_width_tiles']!=args.span or frames['fullscreen']!=args.fullscreen:
        raise RuntimeError('Invalid benchmark: '+str(frames.get('error') or 'rendering mode, viewport, fullscreen or camera changed'))
    selected=[row for row in rows if row['scene_elapsed_s'] is not None and args.warmup<row['scene_elapsed_s']<args.warmup+args.duration and 'godot_cpu' in row]
    summary={k:v for k,v in frames.items() if k!='samples'}
    summary.update(machine=platform.machine(),macos=platform.mac_ver()[0],chip=subprocess.check_output(['sysctl','-n','machdep.cpu.brand_string'],text=True).strip(),harness_commit=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip(),working_tree_dirty=bool(subprocess.check_output(['git','status','--porcelain'],cwd=root)),baseline_art=args.baseline_art,trace_requested=args.trace,trace_exit_code=trace.returncode if trace else None)
    for name in ['swift','godot']:summary[name+'_median_cpu_percent_one_core']=statistics.median(row[name+'_cpu'] for row in selected if name+'_cpu' in row) if any(name+'_cpu' in row for row in selected) else None
    summary["resident_memory"] = resident_memory(rows, args.warmup, args.duration)
    summary['battleLength']=args.battle_length
    summary['app_path']=str(bundle)
    summary['app_executable_sha256']=hashlib.sha256(app.read_bytes()).hexdigest()
    manifest=bundle/'Contents/Resources/content-manifest.json'
    summary['app_content_manifest']=json.loads(manifest.read_text()) if manifest.exists() else None
    summary['process_cpu_note']='ps CPU is a process lifetime average, not isolated frame work. Framework CPU timing excludes native simulation. Trace overlaps sampling and must match across paired runs.'
    summary['energy_measurement']='See Instruments Game Performance trace if available; no watts inferred from CPU or frame rate.'
    (out/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
    print(json.dumps(summary,indent=2))
finally:
    with (out/'process.csv').open('w') as f:
        writer=csv.DictWriter(f,fieldnames=sorted(set().union(*(r.keys() for r in rows))));writer.writeheader();writer.writerows(rows)
    if proc.poll() is None:proc.terminate()
    if trace and trace.poll() is None:trace.terminate()
    if child:
        subprocess.run(['kill','-TERM',str(child)],check=False)
    log.close()
