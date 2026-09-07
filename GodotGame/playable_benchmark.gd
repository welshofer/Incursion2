extends RefCounted
# Uses the real battlefield, HUD, tank models, particles and bridge. Rendering
# intervals are submission cadence; only a Metal trace can prove presentation.
var output=""
var game
var start=0.0
var last_draw=0.0
var samples=[]
var effect_index=-1
var finished=false

func _init(owner, path: String):
	game=owner;output=path
	game.get_window().mode=Window.MODE_WINDOWED
	game.get_window().size=Vector2i(1920,1080)
	game.get_window().grab_focus()
	game.span=36.0
	game.hud.reduced=false;game.hud.ui_scale=1.0;game.hud.show_map=true;game.hud.resize()
	RenderingServer.viewport_set_measure_render_time(game.get_viewport().get_viewport_rid(),true)
	RenderingServer.frame_post_draw.connect(after_draw)

func step():
	if finished or game.frame.is_empty():return
	if start==0:
		start=game.now()
		var marker=FileAccess.open(output+".started",FileAccess.WRITE)
		if marker:marker.store_string(str(Time.get_unix_time_from_system()));marker.close()
	var t=game.now()-start
	game.focused=true;game.paused=false;game.span=36.0
	# Alternate forwards/reverse on a broad road; the Swift simulation handles movement.
	game.send({"type":"input","input":{"move":{"x":0,"y":0},"aim":{"x":1,"y":0},"throttle":1 if fmod(t,12)<6 else -1,"hullTurn":0,"turretTurn":0,"firing":true,"abilityActivated":false,"dropMine":false}})
	var index=int(t*4)
	if index!=effect_index:
		effect_index=index
		var at=game.target+Vector3(sin(index*2.3)*8,0.7,cos(index*1.7)*6)
		game.fx.shot(at);game.fx.blast(at,true)
	if t>=40:finish()

func after_draw():
	if start==0 or finished:return
	var time=game.now();var elapsed=time-start
	if elapsed>=10 and elapsed<25 and last_draw>0:
		var viewport=game.get_viewport().get_viewport_rid()
		samples.append({"seconds":elapsed,"render_interval_ms":(time-last_draw)*1000,
			"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(viewport),
			"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(viewport)+RenderingServer.get_frame_setup_time_cpu(),
			"draw_calls":RenderingServer.viewport_get_render_info(viewport,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)})
	last_draw=time

func percentiles(key: String) -> Dictionary:
	var values=[]
	for sample in samples:values.append(sample[key])
	values.sort()
	if values.is_empty():return {}
	if key=="gpu_ms" and values[-1]<=0:return {"unavailable":true}
	return {"p50":values[int((values.size()-1)*0.50)],"p95":values[int((values.size()-1)*0.95)],"p99":values[int((values.size()-1)*0.99)]}

func finish():
	finished=true
	var result={"scenario":"playable-v1","map":game.map_name,"viewport_px":[game.get_viewport().size.x,game.get_viewport().size.y],"camera_width_tiles":game.span,"warmup_seconds":10,"sample_seconds":15,"native_simulation_tanks":4,"effects_per_second":4,"headless":DisplayServer.get_name()=="headless","render_interval_ms":percentiles("render_interval_ms"),"gpu_ms":percentiles("gpu_ms"),"render_cpu_ms":percentiles("render_cpu_ms"),"draw_calls":percentiles("draw_calls"),"samples":samples,"presentation_measurement":"Requires Metal/Game Performance trace; render intervals are not display presentation timestamps."}
	var file=FileAccess.open(output,FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(result));file.close()
	game.get_viewport().get_texture().get_image().save_png(output.get_basename()+".png")
	game.leave()
