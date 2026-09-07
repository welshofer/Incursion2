"""Run the shipping scene with a fixed workload and retain CPU/GPU trace evidence."""
import argparse,csv,json,os,platform,statistics,subprocess,time,shutil
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('name');p.add_argument('--trace',action='store_true');p.add_argument('--app',type=Path);p.add_argument('--baseline-art');args=p.parse_args()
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
log=(out/'native.log').open('w');proc=subprocess.Popen([str(app),'--playable-benchmark',str(out/'frames.json')],stdout=log,stderr=subprocess.STDOUT,cwd=root)
rows=[];started=time.monotonic();child=None;trace=None
try:
    while proc.poll() is None and time.monotonic()-started<100:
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
        if args.trace and child and scene_elapsed is not None and scene_elapsed>26 and trace is None:
            trace=subprocess.Popen(['xcrun','xctrace','record','--template','Game Performance','--attach',str(child),'--time-limit','10s','--output',str(out/'game.trace'),'--no-prompt'],stdout=(out/'trace.log').open('w'),stderr=subprocess.STDOUT)
        time.sleep(1)
    if proc.poll() is None:raise RuntimeError('Playable benchmark did not finish within 100 seconds')
    if trace:trace.wait(timeout=45)
    frames=json.loads((out/'frames.json').read_text())
    if frames['headless'] or frames['viewport_px'] != [1920,1080] or frames['camera_width_tiles']!=36:
        raise RuntimeError('Invalid benchmark: rendering mode, viewport or camera changed')
    selected=[row for row in rows if row['scene_elapsed_s'] is not None and 10<row['scene_elapsed_s']<25 and 'godot_cpu' in row]
    summary={k:v for k,v in frames.items() if k!='samples'}
    summary.update(machine=platform.machine(),macos=platform.mac_ver()[0],chip=subprocess.check_output(['sysctl','-n','machdep.cpu.brand_string'],text=True).strip(),commit=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip(),working_tree_dirty=bool(subprocess.check_output(['git','status','--porcelain'],cwd=root)),baseline_art=args.baseline_art,trace_requested=args.trace,trace_exit_code=trace.returncode if trace else None)
    for name in ['swift','godot']:summary[name+'_median_cpu_percent_one_core']=statistics.median(row[name+'_cpu'] for row in selected)
    summary['energy_measurement']='See Instruments Game Performance trace if available; no watts inferred from CPU or frame rate.'
    (out/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
    with (out/'process.csv').open('w') as f:
        writer=csv.DictWriter(f,fieldnames=sorted(set().union(*(r.keys() for r in rows))));writer.writeheader();writer.writerows(rows)
    print(json.dumps(summary,indent=2))
finally:
    if proc.poll() is None:proc.terminate()
    if child and proc.poll() is None:
        subprocess.run(['kill','-TERM',str(child)],check=False)
    log.close()
