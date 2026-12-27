extends RefCounted
# This recorder belongs to the playable benchmark only. Write each sample directly
# to a buffered file. Keeping a Dictionary for every frame biases memory results.
var output=""
var game
var start=0.0
var last_draw=0.0
var capture: FileAccess
var count=0
var effect_index=-1
var finished=false
var config={"width":1920,"height":1080,"fullscreen":false,"span":36.0,"warmup":10.0,"duration":15.0,"workload":"legacy-stress","effects_per_second":4.0,"control_probe":false,"map_cycles":0}
var failure=""
var last_tick=-1
var last_tick_time=0.0
var events: Array[Dictionary]=[]
var events_dropped=0
var control_index=0
var next_press=0.
var next_turn=1.
var turn_count=0
var turn={}
var switches=0
var next_switch=0.
var switch_start=0.
var awaiting_map=""
var first_load=0.
var configured_size:=Vector2i.ZERO
var next_resource_sample=0.
var process_start=0.
var poll_end=0.
var process_end=0.
var prepare_ms=0.
var setup_end=0.
var initial_setup={}
var previous_pipelines=[]

static func validate_config(value: Dictionary) -> String:
	for key in ["width","height","span","duration"]:
		if not value.has(key) or not (value[key] is float or value[key] is int) or not is_finite(float(value[key])) or float(value[key])<=0:return "Invalid "+key
	if value.width!=int(value.width) or value.height!=int(value.height):return "Dimensions must be integral physical pixels"
	for key in ["warmup","effects_per_second"]:
		if not value.has(key) or not (value[key] is float or value[key] is int) or not is_finite(float(value[key])) or float(value[key])<0:return "Invalid "+key
	if not value.get("fullscreen",false) is bool:return "Invalid fullscreen"
	if value.get("workload","") not in ["normal","normal-effects","legacy-stress","four-tanks"]:return "Invalid workload"
	if not value.get("control_probe",false) is bool:return "Invalid control probe"
	if value.get("field_cache","routes") not in ["off","bridge","routes"]:return "Invalid field cache"
	if not value.get("reduced",false) is bool:return "Invalid reduced effects option"
	if not value.get("complete_round",false) is bool:return "Invalid round option"
	var cycles=value.get("map_cycles",0)
	if not (cycles is int or cycles is float) or not is_finite(float(cycles)) or cycles<0 or cycles>100 or int(cycles)!=cycles:return "Invalid map cycles"
	if cycles>0 and value.get("control_probe",false):return "Run map cycles and control probes separately"
	if value.get("complete_round",false) and (cycles>0 or value.get("control_probe",false) or value.warmup!=0):
		return "Complete rounds start at deployment without a separate probe"
	return ""

func _init(owner, path: String):
	game=owner;output=path
	if FileAccess.file_exists(output+".config.json"):
		var supplied=JSON.parse_string(FileAccess.get_file_as_string(output+".config.json"))
		if supplied is Dictionary:config.merge(supplied,true)
		else:failure="Invalid configuration JSON"
	if failure.is_empty():failure=validate_config(config)
	capture=FileAccess.open(output+".partial",FileAccess.WRITE)
	if not capture:
		push_error("Cannot open benchmark output")
		game.get_tree().quit(1)
		return
	capture.store_string('{"samples":[')
	if not failure.is_empty():return
	configured_size=Vector2i(int(config.width),int(config.height))
	game.get_window().mode=Window.MODE_FULLSCREEN if config.fullscreen else Window.MODE_WINDOWED
	if not config.fullscreen:game.get_window().size=configured_size
	game.get_window().grab_focus()
	game.span=float(config.span)
	game.hud.reduced=config.get("reduced",false);game.hud.ui_scale=1.0;game.hud.show_map=true;game.hud.resize()
	RenderingServer.viewport_set_measure_render_time(game.get_viewport().get_viewport_rid(),true)
	RenderingServer.frame_post_draw.connect(after_draw)

func controls_live() -> bool:
	return config.control_probe

func record(event: Dictionary):
	if start==0. or finished:return
	var t=game.now()-start
	if t<config.warmup:return
	if events.size()>=64:
		events_dropped+=1
		return
	event.seconds=t
	events.append(event)

func record_input(periodic: bool):
	record({"event":"input","periodic":periodic})

func record_press(id: int,kind: String,ms: float):
	record({"event":"feedback","id":id,"kind":kind,"ms":ms})

func record_reply(receipt: Dictionary,ms: float):
	record({"event":"reply","id":receipt.id,"kind":receipt.kind,"result":receipt.result,"ms":ms,"tick":receipt.tick})

func record_bridge(timing: Dictionary,decode_ms: float):
	record({"event":"bridge","simulation_ms":timing.simulationMS,"encode_ms":timing.get("previousEncodeMS"),
		"send_gap_ms":timing.get("sendGapMS"),"decode_ms":decode_ms,"dropped_ticks":timing.droppedTicks})

func drive_controls(elapsed: float):
	if not turn.is_empty() and elapsed>=turn.release:
		Input.action_release("inc_"+turn.key)
		if not turn.moved:record({"event":"missed_turn","axis":turn.axis})
		turn.clear()
	if elapsed>=next_turn and elapsed<float(config.duration)-1. and game.field.vehicles.has(game.player):
		# Alternate the direction and the axis, leaving time to settle between
		# inputs. Capture the start before updating Godot's physical action map.
		var key=["turn_left","turret_right","turn_right","turret_left"][turn_count%4]
		var axis="hull" if turn_count%2==0 else "turret"
		var node=game.field.vehicles[game.player][axis]
		turn={"axis":axis,"key":key,"start":game.now(),"angle":node.rotation.y,"release":elapsed+.44,"moved":false}
		game.pointer_valid=false
		Input.action_press("inc_"+key)
		turn_count+=1
		next_turn+=1.051+float(turn_count*137%397)*.001
	# Feed the same input callbacks as a player. A press followed by a release
	# in the same render update specifically exercises the one-shot path.
	# Vary the spacing deterministically. Fixed 400 ms presses always hit
	# the same phase of a 30 Hz simulation and can bias reply percentiles.
	if elapsed<next_press or elapsed>float(config.duration)-1.:return
	var index=control_index
	control_index+=1
	next_press+=.319+float((index*47+11)%163)*.001
	var action=["fire","fire","mine","ability","fire"][index%5]
	var event=InputEventKey.new()
	event.physical_keycode=game.hud.bindings.keys[action]
	event.pressed=true
	record({"event":"press","kind":action})
	Input.parse_input_event(event)
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)

func cycle_map(t: float):
	if switches>=2*int(config.map_cycles) or not awaiting_map.is_empty() or t<next_switch:return
	awaiting_map="river" if switches%2 else ("canyon" if switches%4==0 else "crossing")
	switch_start=t
	record({"event":"switch","to":awaiting_map,"index":switches+1})
	game.redeploy(awaiting_map,0 if awaiting_map=="crossing" else 1,"vanguard",true)

func step():
	if finished or game.frame.is_empty():return
	if start==0:
		start=game.now()
		initial_setup=game.field.setup_ms.duplicate()
		last_tick_time=start
		next_switch=float(config.warmup)+3.
		var marker=FileAccess.open(output+".started",FileAccess.WRITE)
		if marker:marker.store_string(str(Time.get_unix_time_from_system()));marker.close()
	var t=game.now()-start
	if not failure.is_empty():finish();return
	if t>.1 and t<1. and not config.fullscreen and game.get_window().size!=configured_size:
		game.get_window().size=configured_size
	if t>1 and game.get_viewport().size!=configured_size:
		failure="Actual drawable size differs from requested pixels (window clamp or display mismatch)";finish();return
	if int(game.frame.get("tick",-1))!=last_tick:
		last_tick=int(game.frame.get("tick",-1));last_tick_time=game.now()
	if config.get("complete_round",false) and game.frame.get("winnerPlayerIndex")!=null:
		finish()
		return
	if game.now()-last_tick_time>3:
		failure="Simulation stopped advancing; long-match sample is incomplete";finish();return
	game.focused=true;game.paused=false;game.span=float(config.span)
	if config.get("resource_probe",false) and t>=next_resource_sample:
		next_resource_sample=t+1.
		record({"event":"resources","objects":Performance.get_monitor(Performance.OBJECT_COUNT),
			"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
			"texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
			"buffer_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)})
	if controls_live():
		if t>=config.warmup:drive_controls(t-float(config.warmup))
	elif config.map_cycles>0:
		cycle_map(t)
	else:
		# The reference route uses a fixed alternating drive. The control probe
		# above exercises the ordinary input sampler in a separate run.
		game.send({"type":"input","inputGeneration":game.input_generation,"input":{"move":{"x":0,"y":0},"aim":{"x":1,"y":0},"throttle":1 if fmod(t,12)<6 else -1,"hullTurn":0,"turretTurn":0,"firing":true,"abilityActivated":false,"dropMine":false}})
	var index=int(t*float(config.effects_per_second))
	if config.workload!="normal" and float(config.effects_per_second)>0 and index!=effect_index:
		effect_index=index
		var at=game.target+Vector3(sin(index*2.3)*8,0.7,cos(index*1.7)*6)
		game.fx.shot(at);game.fx.blast(at,true)
	if t>=float(config.warmup)+float(config.duration):
		if switches!=2*int(config.map_cycles):failure="Insufficient time to complete map cycles"
		if config.get("complete_round",false):failure="No terminal snapshot within round budget"
		finish()

func after_draw():
	if start==0 or finished:return
	var time=game.now();var elapsed=time-start
	if not turn.is_empty() and not turn.moved and game.field.vehicles.has(game.player):
		var node=game.field.vehicles[game.player][turn.axis]
		if absf(angle_difference(turn.angle,node.rotation.y))>.001:
			record({"event":"turn","axis":turn.axis,"ms":(time-turn.start)*1000.})
			turn.moved=true
	if first_load==0.:first_load=elapsed
	if not awaiting_map.is_empty() and not game.pending and game.region==awaiting_map:
		switches+=1
		var event={"event":"loaded","map":game.region,"index":switches,"ms":(elapsed-switch_start)*1000.,
			"asset_ms":prepare_ms,"setup_to_draw_ms":maxf(0.,(time-setup_end)*1000.)}
		event.merge(game.field.setup_ms)
		record(event)
		awaiting_map=""
		next_switch=elapsed+3.
	if elapsed>=float(config.warmup) and elapsed<float(config.warmup)+float(config.duration) and last_draw>0:
		if config.get("resource_probe",false):
			var pipelines=[Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
				Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH),
				Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
				Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS),
				Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)]
			if previous_pipelines!=pipelines:
				record({"event":"pipelines","draw":pipelines[0],"mesh":pipelines[1],"surface":pipelines[2],
					"canvas":pipelines[3],"specialization":pipelines[4],"map":game.region,
					"tanks":game.frame.tanks.size(),"shots":game.frame.projectiles.size(),
					"smoke":game.frame.smokeClouds.size(),"artillery":game.frame.artilleryStrikes.size(),
					"radar":game.frame.radarPings.size(),"mines":game.frame.mines.size(),
					"impacts":game.frame.impacts.size(),"supplies":game.frame.pickups.size()})
				previous_pipelines=pipelines
		var viewport=game.get_viewport().get_viewport_rid()
		var sample={"seconds":elapsed,"render_interval_ms":(time-last_draw)*1000,
			"draw_to_process_ms":maxf(0.,(process_start-last_draw)*1000.),
			"poll_ms":maxf(0.,(poll_end-process_start)*1000.),
			"update_ms":maxf(0.,(process_end-poll_end)*1000.),
			"submit_ms":maxf(0.,(time-process_end)*1000.),
			"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(viewport),
			"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(viewport)+RenderingServer.get_frame_setup_time_cpu(),
			"draw_calls":RenderingServer.viewport_get_render_info(viewport,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)}
		if not events.is_empty():sample.events=events
		if count>0:capture.store_string(",\n")
		capture.store_string(JSON.stringify(sample))
		count+=1
		events.clear()
	last_draw=time

func finish():
	finished=true
	var result={"scenario":"playable-v3","config":config,"error":failure,"last_simulation_tick":last_tick,
		"window_px":[game.get_window().size.x,game.get_window().size.y],
		"screen_px":[DisplayServer.screen_get_size().x,DisplayServer.screen_get_size().y],
		"screen_scale":DisplayServer.screen_get_scale(),"fullscreen":game.get_window().mode==Window.MODE_FULLSCREEN,
		"map":game.map_name,"viewport_px":[game.get_viewport().size.x,game.get_viewport().size.y],
		"camera_width_tiles":game.span,"warmup_seconds":config.warmup,"sample_seconds":config.duration,
		"effects_per_second":0 if config.workload=="normal" else config.effects_per_second,
		"native_simulation_tanks":4,"headless":DisplayServer.get_name()=="headless",
		"sample_count":count,"events_dropped":events_dropped,"map_switches":switches,
		"first_draw_ms":first_load*1000.,"initial_setup":initial_setup,"energy_joules":null,"verified_presentation_ms":null,
		"presentation_measurement":"Requires an independent display trace. See run_playable.py."}
	if config.get("complete_round",false):
		result.sample_seconds=game.now()-start
		result.winner=game.frame.get("winnerPlayerIndex")
	capture.store_string("],"+JSON.stringify(result).trim_prefix("{"))
	capture.close()
	if DirAccess.rename_absolute(output+".partial",output)!=OK:push_error("Could not publish benchmark file")
	game.get_viewport().get_texture().get_image().save_png(output.get_basename()+".png")
	game.leave()
