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
var config={"width":1920,"height":1080,"fullscreen":false,"span":36.0,"warmup":10.0,"duration":15.0,"workload":"legacy-stress","effects_per_second":4.0}
var failure=""
var last_tick=-1
var last_tick_time=0.0

static func validate_config(value: Dictionary) -> String:
	for key in ["width","height","span","duration"]:
		if not value.has(key) or not (value[key] is float or value[key] is int) or not is_finite(float(value[key])) or float(value[key])<=0:return "Invalid "+key
	if value.width!=int(value.width) or value.height!=int(value.height):return "Dimensions must be integral physical pixels"
	for key in ["warmup","effects_per_second"]:
		if not value.has(key) or not (value[key] is float or value[key] is int) or not is_finite(float(value[key])) or float(value[key])<0:return "Invalid "+key
	if not value.get("fullscreen",false) is bool:return "Invalid fullscreen"
	if value.get("workload","") not in ["normal","normal-effects","legacy-stress"]:return "Invalid workload"
	if float(value.get("effects_per_second",-1))<0:return "Invalid effects rate"
	return ""


func _init(owner, path: String):
	game=owner;output=path
	if FileAccess.file_exists(output+".config.json"):
		var supplied=JSON.parse_string(FileAccess.get_file_as_string(output+".config.json"))
		if supplied is Dictionary:config.merge(supplied,true)
		else:failure="Invalid configuration JSON"
	if failure.is_empty():failure=validate_config(config)
	game.get_window().mode=Window.MODE_FULLSCREEN if config.fullscreen else Window.MODE_WINDOWED
	if not config.fullscreen:game.get_window().size=Vector2i(int(config.width),int(config.height))
	game.get_window().grab_focus()
	game.span=float(config.span)
	game.hud.reduced=false;game.hud.ui_scale=1.0;game.hud.show_map=true;game.hud.resize()
	RenderingServer.viewport_set_measure_render_time(game.get_viewport().get_viewport_rid(),true)
	RenderingServer.frame_post_draw.connect(after_draw)

func step():
	if finished or game.frame.is_empty():return
	if start==0:
		start=game.now()
		last_tick_time=start
		var marker=FileAccess.open(output+".started",FileAccess.WRITE)
		if marker:marker.store_string(str(Time.get_unix_time_from_system()));marker.close()
	var t=game.now()-start
	if not failure.is_empty():finish();return
	if t>1 and game.get_viewport().size!=Vector2i(int(config.width),int(config.height)):
		failure="Actual drawable size differs from requested pixels (window clamp or display mismatch)";finish();return
	if int(game.frame.get("tick",-1))!=last_tick:
		last_tick=int(game.frame.get("tick",-1));last_tick_time=game.now()
	if game.now()-last_tick_time>3:
		failure="Simulation stopped advancing; long-match sample is incomplete";finish();return
	game.focused=true;game.paused=false;game.span=float(config.span)
	# Alternate forwards/reverse on a broad road; the Swift simulation handles movement.
	game.send({"type":"input","inputGeneration":game.input_generation,"input":{"move":{"x":0,"y":0},"aim":{"x":1,"y":0},"throttle":1 if fmod(t,12)<6 else -1,"hullTurn":0,"turretTurn":0,"firing":true,"abilityActivated":false,"dropMine":false}})
	var index=int(t*float(config.effects_per_second))
	if config.workload!="normal" and float(config.effects_per_second)>0 and index!=effect_index:
		effect_index=index
		var at=game.target+Vector3(sin(index*2.3)*8,0.7,cos(index*1.7)*6)
		game.fx.shot(at);game.fx.blast(at,true)
	if t>=float(config.warmup)+float(config.duration):finish()

func after_draw():
	if start==0 or finished:return
	var time=game.now();var elapsed=time-start
	if elapsed>=float(config.warmup) and elapsed<float(config.warmup)+float(config.duration) and last_draw>0:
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
	var result={"scenario":"playable-v2","config":config,"error":failure,"last_simulation_tick":last_tick,"window_px":[game.get_window().size.x,game.get_window().size.y],"screen_px":[DisplayServer.screen_get_size().x,DisplayServer.screen_get_size().y],"screen_scale":DisplayServer.screen_get_scale(),"fullscreen":game.get_window().mode==Window.MODE_FULLSCREEN,"map":game.map_name,"viewport_px":[game.get_viewport().size.x,game.get_viewport().size.y],"camera_width_tiles":game.span,"warmup_seconds":config.warmup,"sample_seconds":config.duration,"native_simulation_tanks":4,"effects_per_second":0 if config.workload=="normal" else config.effects_per_second,"headless":DisplayServer.get_name()=="headless","render_interval_ms":percentiles("render_interval_ms"),"gpu_ms":percentiles("gpu_ms"),"render_cpu_ms":percentiles("render_cpu_ms"),"draw_calls":percentiles("draw_calls"),"samples":samples,"energy_joules":null,"verified_presentation_ms":null,"presentation_measurement":"Requires Metal/Game Performance trace; render intervals are not display presentation timestamps."}
	var file=FileAccess.open(output,FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(result));file.close()
	game.get_viewport().get_texture().get_image().save_png(output.get_basename()+".png")
	game.leave()
