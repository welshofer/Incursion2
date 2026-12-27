"""Run the shipping scene with a fixed workload and retain CPU/GPU trace evidence."""
import argparse,csv,hashlib,json,math,os,platform,statistics,subprocess,time,shutil
from pathlib import Path
from playable_memory import footprint_kib, physical_memory, resident_memory
from playable_display import export_display
from playable_timings import return_footprints, summarize_frames
p=argparse.ArgumentParser();p.add_argument('name');p.add_argument('--trace',action='store_true');p.add_argument('--app',type=Path);p.add_argument('--baseline-art');p.add_argument('--width',type=int,default=1920);p.add_argument('--height',type=int,default=1080)
p.add_argument('--fullscreen',action='store_true');p.add_argument('--span',type=float,default=36)
p.add_argument('--warmup',type=float,default=30);p.add_argument('--duration',type=float,default=600)
p.add_argument('--workload',choices=['normal','normal-effects','legacy-stress','four-tanks'],default='normal')
p.add_argument('--battle-length',choices=['short','strategic'],default='short')
p.add_argument('--effects-per-second',type=float,default=4)
p.add_argument('--display-trace',action='store_true',help='Record Instruments Display for the measured route')
p.add_argument('--display-seconds',type=int,default=0,help='Limit Display recording to a fixed window during sampling')
p.add_argument('--display-offset',type=int,default=0,help='Start this window N seconds after warmup')
p.add_argument('--control-probe',action='store_true',help='Exercise normal sampling and tap callbacks')
p.add_argument('--resource-probe',action='store_true',help='Include Godot resource counters once per second')
p.add_argument('--map-cycles',type=int,default=0,help='Switch away from and back to River Valley N times')
p.add_argument('--field-cache',choices=['off','bridge','routes'],help='Compare cold, prepared bridge and prepared route geometry')
p.add_argument('--reduced',action='store_true',help='Use the low-effects accessibility option')
p.add_argument('--complete-round',action='store_true',help='Run from deployment to the terminal snapshot, duration is a timeout')
args=p.parse_args()
if args.complete_round and (args.warmup or args.map_cycles or args.control_probe):
    p.error('A complete round requires --warmup 0 and no control or switch probes')
if args.trace and args.display_trace:
    p.error('Choose one Instruments capture')
if ((args.display_seconds or args.display_offset) and (not args.display_trace or args.display_seconds<1
        or args.display_offset<0 or args.display_seconds+args.display_offset>args.duration)):
    p.error('Select a Display capture window within the sample')
if not 0<=args.map_cycles<=100 or (args.map_cycles and args.control_probe):
    p.error('Use either a control probe or 1–100 map cycles')
if args.map_cycles and args.duration < 6 * args.map_cycles + 5:
    p.error('Allow at least 6 seconds per map cycle plus 5 seconds, and extra time for loading')
if (args.control_probe or args.map_cycles) and args.workload in ('legacy-stress','four-tanks'):
    p.error('Use a normal workload for control and map probes')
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
config.update(control_probe=args.control_probe,map_cycles=args.map_cycles)
if args.resource_probe:config.update(resource_probe=True)
if args.field_cache:config.update(field_cache=args.field_cache)
if args.reduced:config.update(reduced=True)
if args.complete_round:config.update(complete_round=True)
(out/'frames.json.config.json').write_text(json.dumps(config))
command=[str(app),'--playable-benchmark',str(out/'frames.json')]
home=(out/'home').resolve()
home.mkdir()
log=(out/'native.log').open('w');proc=subprocess.Popen(command,stdout=log,stderr=subprocess.STDOUT,cwd=root,
    env=dict(os.environ,HOME=str(home),CFFIXED_USER_HOME=str(home)))
rows=[];started=time.monotonic();child=None;trace=None
try:
    while proc.poll() is None and time.monotonic()-started<args.warmup+args.duration+90:
        elapsed=time.monotonic()-started
        marker=out/'frames.json.started'
        marker_text=marker.read_text().strip() if marker.exists() else ''
        scene_elapsed=time.time()-float(marker_text) if marker_text else None
        if child is None:
            children=subprocess.run(['pgrep','-P',str(proc.pid)],capture_output=True,text=True).stdout.split()
            for candidate in children:
                path=subprocess.run(['ps','-p',candidate,'-o','comm='],capture_output=True,text=True).stdout.strip()
                if Path(path).name in ('Godot','IncursionBattlefield'):
                    child=int(candidate)
                    break
        row={'elapsed_s':round(elapsed,2),'scene_elapsed_s':round(scene_elapsed,2) if scene_elapsed is not None else None}
        for name,pid in [('swift',proc.pid),('godot',child)]:
            if pid is None:continue
            row[name+'_footprint_kib']=footprint_kib(pid)
            values=subprocess.run(['ps','-p',str(pid),'-o','%cpu=,rss='],capture_output=True,text=True).stdout.split()
            if len(values)==2:row[name+'_cpu']=float(values[0]);row[name+'_rss_kb']=int(values[1])
        rows.append(row)
        if args.trace and child and scene_elapsed is not None and scene_elapsed>=args.warmup and trace is None:
            trace=subprocess.Popen(['xcrun','xctrace','record','--template','Game Performance','--attach',str(child),'--time-limit','10s','--output',str(out/'game.trace'),'--no-prompt'],stdout=(out/'trace.log').open('w'),stderr=subprocess.STDOUT)
        trace_due=not args.display_seconds or (scene_elapsed is not None and scene_elapsed>=args.warmup+args.display_offset)
        if args.display_trace and child and trace is None and trace_due:
            trace=subprocess.Popen(['xcrun','xctrace','record','--instrument','Display','--attach',str(child),
                '--time-limit',f'{args.display_seconds or math.ceil(args.duration+args.warmup+3)}s','--output',str(out/'game.trace'),'--no-prompt'],
                stdout=(out/'trace.log').open('w'),stderr=subprocess.STDOUT)
        time.sleep(1)
    if proc.poll() is None:raise RuntimeError('Playable benchmark timed out')
    if trace:trace.wait(timeout=max(240,(args.display_seconds or args.duration)*5))
    frames=json.loads((out/'frames.json').read_text())
    if frames.get('error') or frames['headless'] or frames['viewport_px'] != [args.width,args.height] or frames['camera_width_tiles']!=args.span or frames['fullscreen']!=args.fullscreen:
        raise RuntimeError('Invalid benchmark: '+str(frames.get('error') or 'rendering mode, viewport, fullscreen or camera changed'))
    if args.complete_round:
        if frames.get('winner') is None:
            raise RuntimeError('Full round did not receive a terminal result')
        args.duration=frames['sample_seconds']
    selected=[row for row in rows if row['scene_elapsed_s'] is not None and args.warmup<row['scene_elapsed_s']<args.warmup+args.duration and 'godot_cpu' in row]
    summary=summarize_frames(frames)
    if args.display_trace:
        if not trace or trace.returncode:
            raise RuntimeError('Display trace failed. See trace.log')
        summary.update(export_display(out,child,args.warmup,args.duration))
    if args.map_cycles:
        summary['return_footprints']=return_footprints(summary['deployments'],rows)
    summary['display_trace_requested']=args.display_trace
    summary['display_window_seconds']=args.display_seconds if args.display_trace else None
    summary['display_offset_seconds']=args.display_offset if args.display_trace else None
    summary.update(machine=platform.machine(),macos=platform.mac_ver()[0],chip=subprocess.check_output(['sysctl','-n','machdep.cpu.brand_string'],text=True).strip(),harness_commit=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip(),working_tree_dirty=bool(subprocess.check_output(['git','status','--porcelain'],cwd=root)),baseline_art=args.baseline_art,trace_requested=args.trace,trace_exit_code=trace.returncode if trace else None)
    for name in ['swift','godot']:summary[name+'_median_cpu_percent_one_core']=statistics.median(row[name+'_cpu'] for row in selected if name+'_cpu' in row) if any(name+'_cpu' in row for row in selected) else None
    summary["resident_memory"] = resident_memory(rows, args.warmup, args.duration)
    summary["physical_memory"] = physical_memory(rows, args.warmup, args.duration)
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
    if child and str(child) in subprocess.run(['pgrep','-P',str(proc.pid)],capture_output=True,text=True).stdout.split():
        subprocess.run(['kill','-TERM',str(child)],check=False)
    log.close()
