extends Node3D

var peer=StreamPeerTCP.new()
var buffer=PackedByteArray()
var token=""
var hello_sent=false
var native_port=0
var opening_attempts=0
var handshake_complete=false
var player=1
var solo=true
var map_name="river_valley"
var benchmark_output=""
var benchmark
var frame: Dictionary={}
var received_at=0.0
var heartbeat_at=0.0
var last_poll_at=0.0
var connection_stale=false
var remote_host_stalled=false
var input_generation=0
var inspecting=false
var cannon_range=22.0
var artillery_range=8.0
var artillery_radius=3.0
var artillery_aim=false
var training_preview_reported=false
var artillery_preview: Node3D
var requested_target=null
var suppress_fire=true
var shot_continuity=false
var artillery_material=StandardMaterial3D.new()
var frame_logic=preload("res://frame_logic.gd")
var terrain: Array=[]
var mask=PackedByteArray()
var assets=preload("res://scene_assets.gd").new()
var camera=Camera3D.new()
var audio_listener=AudioListener3D.new()
var target=Vector3(8,0,-8)
var span=24.0
var field
var equipment
var region=""
var variant=""
var round_id=0
var pending=false
var prepared_field: PackedScene
const REGIONS={"river_valley":"river", "canyon_pass":"canyon", "training_ground":"training"}
const MODELS={"light":"scout","medium":"vanguard","heavy":"juggernaut"}
var tanks: Dictionary={}
var objects: Dictionary={}
var impacts: Dictionary={}
var fx: Node3D
var ground_fx: Node3D
var hud: CanvasLayer
var sights
var guns: Array=[]
var by_model: Dictionary={}
var choice=1
var map_open=false
var me: int:
	get:return player
var duel: bool:
	get:return variant.ends_with("/duel")
var show_aim: bool:
	get:return hud.mouse_aim and pointer_valid and not inspecting and not traversing()
var cursor: Vector2:
	get:return pointer
var snapshot: Dictionary:
	get:return frame
var focused=true
var paused=false
var fire_pressed=false
var ability_pressed=false
var mine_pressed=false
var input_elapsed=0.0
const INPUT_PERIOD=1./30.
var feedback=preload("res://action_feedback.gd").new()
var combat=preload("res://combat_feedback.gd").new()
var visible_cover:=Vector2.INF
var trigger_start=-1.
var turn_steps={}
var firing_hint=""
var firing_hint_until=0.
var test_taps_sent=false
var test_receipts={}
var pointer=Vector2.ZERO
var pointer_valid=false
var pointer_window_rect=Rect2i()
var restore_window_mode=Window.MODE_WINDOWED
var test_output=""
var test_start=0.0
var test_first: Dictionary={}
var test_seen_shell=false
var test_mine=false
var test_pause_tick=-1
var test_resume_tick=-1
var test_pause_sent=false
var test_resume_sent=false
var test_first_resume_tick=-1
var test_reload_empty=false
var test_reload_partial=false
var test_reload_ready=false
var test_reload_bar_error=0.0
var pickup_events_seen: Dictionary={}
var test_engine_idle_pitch=0.0
var test_engine_max_pitch=0.0
var test_stray: StreamPeerTCP
var test_stray_sent=false
var test_stray_rejected=false
var heartbeat_pongs=0

func _ready():
	Engine.max_fps=90
	get_tree().auto_accept_quit=false
	get_window().min_size=Vector2i(810,520)
	get_window().close_requested.connect(leave)
	get_window().focus_entered.connect(func(): set_activity(true))
	get_window().focus_exited.connect(func(): set_activity(false))
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	var args=OS.get_cmdline_user_args();var port=0
	for i in args.size()-1:
		if args[i]=="--port":port=int(args[i+1])
		elif args[i]=="--token":token=args[i+1]
		elif args[i]=="--test-output":test_output=args[i+1]
		elif args[i]=="--map":map_name=args[i+1]
		elif args[i]=="--playable-benchmark":benchmark_output=args[i+1]
	mask.resize(4096);mask.fill(255)
	field=load("res://valley.gd").new()
	field.match_mode=true
	field.position=Vector3(32,0,-32)
	add_child(field)
	# Bind effects once, before they enter the tree. The field updates this texture in place.
	field.set_mask(mask)
	assets.fog_texture=field.fog_texture
	camera.free()
	camera=field.camera
	equipment=preload("res://field_equipment.gd").new(field)
	add_child(audio_listener);audio_listener.make_current()
	fx=preload("res://effects.gd").new();add_child(fx)
	ground_fx=preload("res://ground_effects.gd").new(assets);add_child(ground_fx)
	hud=preload("res://hud.gd").new();add_child(hud)
	sights=load("res://match_sights.gd").new()
	sights.game=self
	hud.install_sights(sights)
	hud.pause_changed.connect(func(value):
		paused=value
		release_controls()
		if value:fx.suspend();ground_fx.suspend()
		send_activity()
	)
	hud.leave_requested.connect(leave)
	hud.restart_requested.connect(func():send({"type":"restartTraining"}))
	artillery_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	artillery_material.no_depth_test=true
	# The cannon sight is drawn by MatchSights. Only artillery needs a world-space marker.
	artillery_preview=assets.ring(3.0,Color(1,0.78,0.3));artillery_preview.material_override=artillery_material;artillery_preview.hide();add_child(artillery_preview)
	update_camera(0)
	pointer_window_rect=Rect2i(get_window().position,get_window().size)
	if port<=0:
		hud.score.text="Open Incursion 2 and choose Play Solo to start a match."
	else:
		native_port=port
		if not test_output.is_empty():
			test_stray=StreamPeerTCP.new();test_stray.connect_to_host("127.0.0.1",port)
		else:open_native_socket()
	if not benchmark_output.is_empty():benchmark=preload("res://playable_benchmark.gd").new(self,benchmark_output)
	if not (DisplayServer.get_name()=="headless"):set_activity(DisplayServer.window_is_focused())

func now() -> float:return Time.get_ticks_usec()/1000000.0
func point(p: Dictionary, height: float=0.0) -> Vector3:return Vector3(p.x,height,-p.y)

func send(message: Dictionary):
	if peer.get_status()==StreamPeerTCP.STATUS_CONNECTED:peer.put_data((JSON.stringify(message)+"\n").to_utf8_buffer())

func open_native_socket():
	opening_attempts+=1
	hello_sent=false
	buffer.clear()
	peer=StreamPeerTCP.new()
	peer.connect_to_host("127.0.0.1",native_port)

func can_retry_opening() -> bool:
	return not handshake_complete and frame.is_empty() and opening_attempts>0 and opening_attempts<3

func network_poll():
	var time=now()
	if time-last_poll_at>5:heartbeat_at=time
	last_poll_at=time
	peer.poll()
	if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
		if peer.get_status()==StreamPeerTCP.STATUS_CONNECTING:return
		# A cold first render can outlast the native candidate's short hello
		# deadline. Retry only before acceptance, never reconnect a live match.
		if can_retry_opening():open_native_socket()
		elif hello_sent or opening_attempts>0:get_tree().quit()
		return
	if not hello_sent:
		heartbeat_at=time
		peer.set_no_delay(true);hello_sent=true;send({"type":"hello","version":1,"token":token});send_activity()
	var count=peer.get_available_bytes()
	if count>0:
		var packet=peer.get_data(count)
		if packet[0]==OK:buffer.append_array(packet[1])
	if buffer.size()>2000000:leave();return
	var newline=buffer.find(10)
	while newline>=0:
		var decode_start=Time.get_ticks_usec() if benchmark!=null else 0
		var message=JSON.parse_string(buffer.slice(0,newline).get_string_from_utf8())
		if message is Dictionary:handshake_complete=true
		if benchmark!=null and message is Dictionary and message.has("timing"):
			benchmark.record_bridge(message.timing,(Time.get_ticks_usec()-decode_start)/1000.)
		buffer=buffer.slice(newline+1)
		if message is Dictionary and message.get("type")=="frame" and int(message.get("version",0))==1:consume(message)
		elif message is Dictionary and message.get("type")=="hostStatus":set_host_stalled(bool(message.get("stalled",false)),int(message.get("inputGeneration",0)))
		elif message is Dictionary and message.get("type")=="activate":restore_window()
		elif message is Dictionary and message.get("type")=="ping":
			heartbeat_at=time;send({"type":"pong"});heartbeat_pongs+=1
		newline=buffer.find(10)
	update_connection_status(time)
	if hello_sent and time-heartbeat_at>12:leave()

func update_connection_status(time: float):
	connection_stale=hello_sent and time-heartbeat_at>4
	if connection_stale:
		clear_actions()
		hud.connection_status.text="Waiting for match connection…"
	elif remote_host_stalled:hud.connection_status.text="Waiting for host… Reconnecting automatically."
	else:hud.connection_status.text=""

func set_host_stalled(value: bool, generation: int=0):
	input_generation=generation
	remote_host_stalled=value
	reset_recoil()
	clear_actions()
	hud.set_host_stalled(value)

func set_activity(value: bool):
	if benchmark!=null:value=true
	if not test_output.is_empty() and (DisplayServer.get_name()=="headless") and not test_pause_sent:value=true
	# A repeated focus notification during Mac window handoff can arrive
	# between a tap and its reply. Only a real transition cancels controls.
	if value!=focused:clear_actions()
	focused=value
	Engine.max_fps=90 if value else 5
	RenderingServer.render_loop_enabled=value
	if fx!=null and not value:
		fx.suspend();ground_fx.suspend()
		for object in objects.values():
			if object.node is GPUParticles3D:object.node.emitting=false
	send_activity()

func send_activity():
	if paused or not focused or map_open or pending:reset_recoil()
	send({"type":"activity","focused":focused,"paused":paused or map_open or pending})

func reset_recoil():
	shot_continuity=false
	combat.silence()
	for model in tanks.values():
		model.recoil_age=1.0;model.recoil.position.z=0.0

func recoil_shot_started(model: Dictionary, state: Dictionary, previous_tick: int, tick: int, elapsed: float) -> bool:
	# Snapshots arrive at 15 Hz from a 30 Hz authority. Missing snapshots,
	# focus recovery and long host gaps establish a baseline, never a new shot.
	return shot_continuity and focused and not paused and not remote_host_stalled and tick>previous_tick and tick-previous_tick<=2 and elapsed<=0.2 and frame_logic.shot_started(model,state,previous_tick)

func advance_recoil(model: Dictionary, delta: float):
	model.recoil_age=minf(1.0,model.recoil_age+delta)
	var age=float(model.recoil_age)
	var stroke=0.13 if model.state.tankClass=="light" else (0.25 if model.state.tankClass=="heavy" else 0.19)
	if hud!=null and hud.reduced:stroke*=.25
	# Fast hydraulic compression followed by a critically damped return.
	var phase=maxf(0.0,age-0.045)*14.0
	model.recoil.position.z=stroke*(age/0.045 if age<0.045 else (1.0+phase)*exp(-phase)) if age<0.65 else 0.0

func _process(delta):
	if benchmark!=null:benchmark.process_start=now()
	if test_stray!=null:
		test_stray.poll()
		if test_stray.get_status()==StreamPeerTCP.STATUS_CONNECTED and not test_stray_sent:
			test_stray.put_data((JSON.stringify({"type":"hello","version":1,"token":"invalid-test-token"})+"\n").to_utf8_buffer());test_stray_sent=true
		if test_stray_sent and test_stray.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
			test_stray_rejected=true;test_stray=null;open_native_socket()
	network_poll()
	if benchmark!=null:benchmark.poll_end=now()
	sights.queue_redraw()
	if benchmark!=null:benchmark.step()
	if get_window().mode!=Window.MODE_MINIMIZED:restore_window_mode=get_window().mode
	if not test_output.is_empty() and not frame.is_empty():test_step()
	if not focused or frame.is_empty():return
	var time=now()
	feedback.advance(time)
	combat.advance(time)
	if time>=firing_hint_until:firing_hint=""
	fx.volume=hud.volume;fx.reduced=hud.reduced
	fx.engine_volume=hud.engine_volume
	var engine_active=false
	for model in tanks.values():
		if int(model.state.playerIndex)==player:
			engine_active=not paused and model.state.health>0 and model.state.respawnTicksRemaining==0
			fx.update_engine(model.state,delta,engine_active)
	var contacts=frame.get("audibleEngines",[])
	fx.update_distant_engines(contacts if contacts is Array else [],audio_listener.global_position,delta,engine_active)
	if not paused:
		ground_fx.advance(delta,mask,hud.reduced)
		var fraction=clampf((time-received_at)/(1.0/15.0),0,1)
		for id in tanks:
			var model=tanks[id]
			advance_recoil(model,delta)
			if not model.node.visible:continue
			var state=model.state
			model.node.position=model.from_position.lerp(point(state.position,.018),fraction)
			var hull=model.hull
			var angle=lerp_angle(model.from_angle,state.bodyAngle,fraction)
			var gun=lerp_angle(model.from_turret,state.turretAngle,fraction)
			if int(state.playerIndex)==player:
				var pose=local_pose(model,delta,time)
				angle=pose.x;gun=pose.y
			if model.recoil_age<.055 and model.has("shot_angle"):gun=model.shot_angle
			hull.rotation.y=angle
			var cell_index=int(clampf(-model.node.position.z,0,63))*64+int(clampf(model.node.position.x,0,63))
			ground_fx.observe(id,model.node.position,angle,terrain[cell_index])
			model.turret.rotation.y=gun
			model.position=Vector2(model.node.position.x-32,-model.node.position.z-32)
			model.hull_angle=angle
			model.damage=maxf(0.,model.damage-delta*4.7)
			model.phase=fmod(model.phase+state.currentSpeed*delta*81.7,TAU)
			field.paint_vehicle(int(state.playerIndex),model)
		for key in objects:
			var o=objects[key]
			if o.has("from"):o.node.position=o.from.lerp(o.to,fraction)
	update_camera(delta)
	hud.update_direction_cues(camera,target)
	sync_pointer_after_window_change()
	var aim=aim_point(pointer)
	if hud.diagnostics.visible:
		hud.diagnostics.text="RENDER UPDATES %d/s · TICK %d · %d×%d · WIDTH %.0f\nPOINTER %.0f, %.0f · WORLD %.2f, %.2f"%[Engine.get_frames_per_second(),frame.tick,get_viewport().size.x,get_viewport().size.y,span,pointer.x,pointer.y,aim.x,-aim.z]
		if feedback.last_draw_ms>=0:
			hud.diagnostics.text+="\nPRESS TO DRAW %.1f ms · LAST HOST REPLY %s"%[feedback.last_draw_ms,"%.1f ms"%feedback.last_ack_ms if feedback.last_ack_ms>=0 else "—"]
	update_targeting(aim)
	var hide_cursor=show_aim and by_model.has(player) and frame_logic.is_alive(by_model[player]) and not paused and not map_open and not artillery_aim and not remote_host_stalled and not sights.hud_hidden
	var mode=Input.MOUSE_MODE_HIDDEN if hide_cursor else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode!=mode:Input.mouse_mode=mode
	if benchmark==null or benchmark.controls_live():
		var periodic=input_due(delta)
		if periodic or not feedback.queue.is_empty():send_input(aim,periodic)
	if benchmark!=null:benchmark.process_end=now()

func input_due(delta: float) -> bool:
	input_elapsed+=delta
	if input_elapsed<INPUT_PERIOD:return false
	# Retain fractional time. Don't send a burst of old controls after a hitch.
	input_elapsed=fmod(input_elapsed,INPUT_PERIOD)
	return true

func local_pose(model: Dictionary, delta: float, time: float) -> Vector2:
	var state: Dictionary=model.state
	var pose=Vector2(state.bodyAngle,state.turretAngle)
	if turn_steps.is_empty() or time-received_at>.15 or pending or remote_host_stalled or connection_stale or inspecting or map_open:
		return pose
	var aim=aim_point(pointer)
	var direction=Vector2(aim.x-state.position.x,-aim.z-state.position.y) if show_aim else Vector2.ZERO
	var turn=float(hud.bindings.down("turn_left"))-float(hud.bindings.down("turn_right"))
	var turret=float(hud.bindings.down("turret_left"))-float(hud.bindings.down("turret_right"))
	var target_angles=frame_logic.local_angles(pose.x,pose.y,turn_steps,turn,turret,direction)
	var weight=1.-exp(-delta*45.)
	return Vector2(lerp_angle(model.hull.rotation.y,target_angles.x,weight),lerp_angle(model.turret.rotation.y,target_angles.y,weight))

func update_camera(delta: float):
	if inspecting and not paused and not map_open:
		var pan=Vector2(float(hud.bindings.down("turn_right"))-float(hud.bindings.down("turn_left")),float(hud.bindings.down("drive_back"))-float(hud.bindings.down("drive_forward")))
		target+=(camera.global_basis.x*pan.x+camera.global_basis.x.cross(Vector3.UP)*pan.y)*span*0.55*delta
		target.x=clampf(target.x,0,64);target.z=clampf(target.z,-64,0)
	for model in tanks.values():
		if int(model.state.playerIndex)==player:
			if not inspecting:target=model.node.position
			audio_listener.global_position=model.node.position+Vector3(0,0.8,0)
	field.magnification=span
	field.follow(Vector2(target.x-32,-target.z-32),delta,delta<=0)
	# Listen from the battlefield, not from the elevated orthographic camera.
	audio_listener.global_basis=camera.global_basis

func aim_point(screen: Vector2, plane_height: float = 0.72) -> Vector3:
	var origin=camera.project_ray_origin(screen);var direction=camera.project_ray_normal(screen)
	return origin+direction*((plane_height-origin.y)/direction.y)

func sync_pointer_after_window_change():
	if DisplayServer.get_name()=="headless":return
	var window_rect=Rect2i(get_window().position,get_window().size)
	if window_rect==pointer_window_rect:return
	if pointer_valid:
		pointer+=Vector2(pointer_window_rect.position-window_rect.position)
		pointer_valid=get_viewport().get_visible_rect().has_point(pointer)
	pointer_window_rect=window_rect
	# Mouse events are local pixels. A stationary cursor produces no new event when
	# macOS moves/resizes the window. Preserve the event's screen position against
	# the new client origin; do not mix global desktop and viewport coordinate units.

func restore_window():
	if get_window().mode==Window.MODE_MINIMIZED:get_window().mode=restore_window_mode
	get_window().grab_focus()

func send_input(aim: Vector3,periodic: bool=true):
	if remote_host_stalled or pending:
		clear_actions()
		return
	var local={}
	for t in frame.tanks:
		if int(t.playerIndex)==player:local=t
	if local.is_empty() or not frame_logic.is_alive(local):
		clear_actions()
		return
	var direction=Vector2(aim.x-local.position.x,-aim.z-local.position.y).normalized() if show_aim else Vector2.ZERO
	var throttle=float(hud.bindings.down("drive_forward"))-float(hud.bindings.down("drive_back"))
	var turn=float(hud.bindings.down("turn_left"))-float(hud.bindings.down("turn_right"))
	var turret=float(hud.bindings.down("turret_left"))-float(hud.bindings.down("turret_right"))
	var held=Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or hud.bindings.down("fire")
	if not held:suppress_fire=false;trigger_start=-1.
	# The leading edge travels only as an identified tap. A sustained trigger
	# resumes normal repeat fire, never a retry of a click released meanwhile.
	var firing=held and trigger_start>=0. and now()-trigger_start>=.15 and not suppress_fire and not artillery_aim
	if paused or connection_stale or inspecting or map_open:
		throttle=0;turn=0;turret=0;firing=false;direction=Vector2.ZERO
		clear_actions()
	if not test_output.is_empty():
		var t=now()-test_start;throttle=1 if t<2.0 else 0;turn=1 if t>=2 and t<3 else 0
		if t>3 and not test_taps_sent:
			test_taps_sent=true
			for kind in ["fire","mine","ability"]:queue_action(kind)
	var message={"type":"input","inputGeneration":input_generation,"input":{"move":{"x":0,"y":0},"aim":{"x":direction.x,"y":direction.y},"throttle":throttle,"hullTurn":turn,"turretTurn":turret,"firing":firing,"abilityActivated":false,"dropMine":false}}
	if feedback.queue.is_empty():send(message)
	else:
		for tap in feedback.queue:
			message.tap=tap
			send(message.duplicate())
		feedback.queue.clear()
	if benchmark!=null:benchmark.record_input(periodic)
	fire_pressed=false;ability_pressed=false;mine_pressed=false;requested_target=null

func queue_action(kind: String, ground=null):
	if paused or inspecting or map_open or connection_stale or remote_host_stalled or pending or not focused:return
	for state in frame.get("tanks",[]):
		if int(state.playerIndex)!=player or not frame_logic.is_alive(state):continue
		var time=now()
		if kind=="fire":fire_pressed=true;trigger_start=time;suppress_fire=false
		if kind=="mine":mine_pressed=true
		if kind=="ability":ability_pressed=true;requested_target=ground
		feedback.press(kind,state,int(frame.get("tick",0)),time,ground)
		return

static func forward(bearing: float) -> Vector2:
	return Vector2(-sin(bearing),cos(bearing))

func requested() -> Vector2:
	var aim=aim_point(pointer)
	return Vector2(aim.x-32,-aim.z-32)

func traversing() -> bool:
	return hud.bindings.down("turret_left") or hud.bindings.down("turret_right")

func clear_actions():
	fire_pressed=false;mine_pressed=false;ability_pressed=false;requested_target=null
	artillery_aim=false;suppress_fire=true;trigger_start=-1.
	feedback.clear()
	firing_hint=""

func release_controls():
	clear_actions()
	pointer_valid=false

func toggle_map():
	if pending or paused or frame.is_empty():return
	map_open=not map_open
	release_controls()
	if map_open:
		choice=int(variant.get_slice("/",1)) if not variant.is_empty() else 1
		fx.suspend();ground_fx.suspend()
	send_activity()

func change_field(code: String):
	redeploy(code,0 if code=="crossing" else 1,variant.get_slice("/",2),duel)

func deploy(lane: int):
	redeploy(region,lane,variant.get_slice("/",2),duel)

func redeploy(code: String, lane: int, hull: String, combat: bool):
	if variant.is_empty() or not solo or pending:return
	var request="%s/%d/%s/%s"%[code,lane,hull,"duel" if combat else "range"]
	pending=true;map_open=false
	release_controls()
	send_activity()
	# Prepare the scene on the paused outgoing frame. The new authoritative
	# snapshot will instantiate it on a subsequent frame. Threaded requests
	# had long stalls on the bridge kit. Release the temporary pack on use.
	if peer.get_status()==StreamPeerTCP.STATUS_CONNECTED:
		var prepare_start=Time.get_ticks_usec()
		var path: String=field.next_field_asset(code)
		if not path.is_empty():prepared_field=load(path) as PackedScene
		if benchmark!=null:benchmark.prepare_ms=(Time.get_ticks_usec()-prepare_start)*.001
	send({"type":"crossing","lessonAction":request})

func extra_controls(event: InputEventKey) -> bool:
	var k=event.physical_keycode
	if hud.bindings.keys.values().has(k):return false
	if not variant.is_empty() and solo:
		var lane=int(variant.get_slice("/",1))
		if k in [KEY_1,KEY_2,KEY_3]:
			change_field(["river","canyon","crossing"][k-KEY_1]);return true
		if map_open:
			var count=field.sites[region].routes.size()
			if k==KEY_UP:choice=posmod(choice-1,count)
			if k==KEY_DOWN:choice=(choice+1)%count
			if k in [KEY_ENTER,KEY_KP_ENTER]:deploy(choice)
			return true
		if k==KEY_N:deploy((lane+1)%field.sites[region].routes.size());return true
		if k==KEY_R:deploy(lane);return true
		if k==KEY_B:redeploy(region,lane,variant.get_slice("/",2),not duel);return true
		if k==KEY_T:
			var next={"scout":"vanguard","vanguard":"juggernaut","juggernaut":"scout"}
			redeploy(region,lane,next[variant.get_slice("/",2)],duel);return true
	if map_open:return false
	match k:
		KEY_F:sights.hud_hidden=not sights.hud_hidden
		KEY_H,KEY_F1,KEY_P:hud.toggle_pause()
		KEY_MINUS,KEY_KP_SUBTRACT:span=min(34,span+2)
		KEY_EQUAL,KEY_PLUS,KEY_KP_ADD:span=max(15,span-2)
		KEY_0:span=24
		_:return false
	return true

func _input(event):
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		pointer=event.position
		pointer_valid=get_viewport().get_visible_rect().has_point(pointer)
		pointer_window_rect=Rect2i(get_window().position,get_window().size)

func _unhandled_input(event):
	if remote_host_stalled and not (event is InputEventKey and event.physical_keycode==KEY_ESCAPE):return
	if pending:return
	if event is InputEventKey and event.pressed and not event.echo:
		if map_open and event.physical_keycode==KEY_ESCAPE:toggle_map();return
		if not paused and hud.bindings.event_is(event,"tactical_map"):toggle_map();return
		if not paused and sights!=null and extra_controls(event):return
		if map_open:return
		if event.physical_keycode==KEY_ESCAPE:
			if artillery_aim:cancel_artillery()
			else:hud.toggle_pause()
		elif event.physical_keycode==KEY_F3:hud.diagnostics.visible=not hud.diagnostics.visible
		elif hud.bindings.event_is(event,"inspect") and not paused:
			inspecting=not inspecting;clear_actions()
		elif hud.bindings.event_is(event,"ability") and not paused and not inspecting:
			for state in frame.get("tanks",[]):
				if int(state.playerIndex)==player and frame_logic.is_alive(state):
					if state.tankClass=="heavy" and state.abilityCooldownTicksRemaining<=0:
						if artillery_aim:cancel_artillery()
						else:artillery_aim=true;training_preview_reported=false
					else:queue_action("ability")
		elif hud.bindings.event_is(event,"mine") and not paused and not inspecting:queue_action("mine")
		elif hud.bindings.event_is(event,"fire") and not paused and not inspecting:
			if artillery_aim:confirm_artillery()
			else:queue_action("fire")
	if event is InputEventMouseButton and event.pressed and not paused:
		if sights!=null and event.button_index==MOUSE_BUTTON_LEFT and sights.chart.click(self,event.position):
			suppress_fire=true;return
		if map_open:
			if event.button_index==MOUSE_BUTTON_RIGHT:sights.chart.marker=Vector2.INF
			return
		if event.button_index==MOUSE_BUTTON_LEFT and not inspecting:
			if artillery_aim:confirm_artillery()
			else:queue_action("fire")
		elif event.button_index==MOUSE_BUTTON_RIGHT:cancel_artillery()
		elif event.button_index==MOUSE_BUTTON_WHEEL_UP:span=max(15,span-2)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:span=min(34,span+2)

func report_training_lesson(action: String):
	if hud.training_active:send({"type":"trainingLesson","lessonAction":action,"inputGeneration":input_generation})

func cancel_artillery():
	if artillery_aim and training_preview_reported:report_training_lesson("artilleryCancel")
	artillery_aim=false;training_preview_reported=false

func confirm_artillery():
	if not pointer_valid:return
	var ground=aim_point(pointer,0.0)
	for state in frame.tanks:
		if int(state.playerIndex)==player and frame_logic.is_alive(state) and point(state.position).distance_to(ground)<=artillery_range and ground.x>=0 and ground.x<64 and ground.z<=0 and ground.z> -64:
			queue_action("ability",{"x":ground.x,"y":-ground.z})
			artillery_aim=false;suppress_fire=true;fire_pressed=false


func reset_round():
	clear_actions()
	for entity in tanks.values():
		entity.node.hide()
		field.paint_vehicle(int(entity.state.playerIndex),entity)
		entity.node.queue_free()
	for entity in objects.values():
		entity.node.hide()
		entity.node.queue_free()
	tanks.clear();objects.clear();impacts.clear();pickup_events_seen.clear()
	combat.reset()
	visible_cover=Vector2.INF
	field.vehicles.clear()
	hud.pickup_notice_until=0
	sights.chart.marker=Vector2.INF
	sights.hud_hidden=false
	map_open=false
	frame={};terrain=[];shot_continuity=false
	fx.suspend();ground_fx.suspend()
	ground_fx.clear_tracks()
	inspecting=false;artillery_aim=false;requested_target=null
	mine_pressed=false;ability_pressed=false;fire_pressed=false;suppress_fire=true

func consume(message: Dictionary):
	var serial=int(message.get("studyRound",0))
	# Only the local route picker numbers deployments. A normal match has no study serial.
	if message.has("studyRound") and serial<round_id:return
	if serial==round_id and int(message.snapshot.tick)<int(frame.get("tick",-1)):return
	# A partial first frame must not tear down the previous deployment.
	if frame.is_empty() or serial!=round_id:
		if not message.has("terrain") or not message.has("fog"):return
	if message.has("terrain"):
		if not message.terrain is Array or message.terrain.size()!=4096:return
		for tile in message.terrain:
			if not tile is String or tile.is_empty():return
	var next_mask: PackedByteArray=mask
	if message.has("fog"):
		if not message.fog is String:return
		next_mask=Marshalls.base64_to_raw(message.fog)
		if next_mask.size()!=4096:return
	var fog_changed: bool=next_mask!=mask
	if serial!=round_id:
		round_id=serial
		reset_round()
		pending=false
		variant=message.get("studyVariant","")
		choice=int(variant.get_slice("/",1))
		send_activity()
	var first=frame.is_empty();player=int(message.localPlayer);solo=message.solo
	var previous=frame
	var snapshot_elapsed=now()-received_at
	frame=message.snapshot;received_at=now()
	visible_cover=Vector2(message.visibleCover.x-32,message.visibleCover.y-32) if message.has("visibleCover") else Vector2.INF
	var active_cues=not first and shot_continuity and focused and not paused and not map_open and not remote_host_stalled and snapshot_elapsed<.8
	turn_steps=message.get("turnSteps",{})
	if frame.has("actionReceipts"):
		feedback.confirm(frame.actionReceipts,received_at,benchmark)
		if not test_output.is_empty():
			for receipt in frame.actionReceipts:test_receipts[receipt.kind]=receipt.result
	cannon_range=float(message.get("cannonRangeTiles",22))
	artillery_range=float(message.get("artilleryRangeTiles",8));artillery_radius=float(message.get("artilleryRadiusTiles",3))
	hud.pickup_guide=message.get("pickupGuide",{})
	hud.match_rules=message.get("matchRules",{})
	hud.map_name=str(message.get("map","river_valley")).replace("_"," ").to_upper()
	var training_class="medium"
	for state in frame.tanks:
		if int(state.playerIndex)==player:training_class=state.tankClass
	hud.update_training(message.get("training"),training_class)
	if test_resume_sent and test_first_resume_tick<0:test_first_resume_tick=int(frame.tick)
	if first:
		region=REGIONS[message.map] if variant.is_empty() else variant.get_slice("/",0)
		if region=="crossing":hud.map_name="THE CROSSING"

	if message.has("terrain"):terrain=message.terrain
	if fog_changed:
		mask=next_mask
		field.set_mask(mask)
	if first:
		var reuse="off"
		if solo and not variant.is_empty():
			reuse=benchmark.config.get("field_cache","routes") if benchmark!=null else "routes"
		field.load_field(region,terrain,prepared_field,reuse)
		prepared_field=null
		if benchmark!=null:benchmark.setup_end=now()
	if message.has("terrain"):field.update_terrain(terrain)
	if message.has("terrain"):sights.chart.refresh(self)
	elif fog_changed:sights.chart.remember(mask)
	guns=message.pillboxMemory
	by_model.clear()
	# The native bridge probe compares the standalone reload bars to
	# the host value. Live sights draw their own projected indicators.
	var update_indicators=hud.field_sights==null or not test_output.is_empty()
	# A repeated tick can have a different roster. Track this packet by
	# tank ID without hiding and redisplaying every attached mesh.
	var present: Dictionary[int,bool]={}
	for state in frame.tanks:
		var id=int(state.id)
		present[id]=true
		by_model[int(state.playerIndex)]=state
		if not tanks.has(id):
			var vehicle=field.make_vehicle(int(state.playerIndex),MODELS[state.tankClass])
			vehicle.node=vehicle.root
			vehicle.recoil=vehicle.gun
			vehicle.state=state
			vehicle.last_seen_tick=-2
			vehicle.recoil_age=1.0
			add_child(vehicle.node)
			var protection=equipment.ring(.884,Color("78cef2"))
			protection.name="protection"
			vehicle.node.add_child(protection)
			vehicle.position=Vector2(state.position.x-32,state.position.y-32)
			vehicle.hull_angle=state.bodyAngle
			field.vehicles[int(state.playerIndex)]=vehicle
			tanks[id]=vehicle
		var model=tanks[id]
		if int(state.playerIndex)==player and model.state.get("deaths",0)!=state.get("deaths",0):
			clear_actions()
		if first or model.last_seen_tick!=int(previous.get("tick",-1)) or not frame_logic.is_alive(model.state):
			model.node.position=point(state.position,.018)
			model.hull.rotation.y=state.bodyAngle
			model.turret.rotation.y=state.turretAngle
			model.recoil_age=1.0
			model.damage=0.
			ground_fx.last.erase(id)
		elif state.health<model.state.health:
			model.damage=.63
		if not first and recoil_shot_started(model,state,int(previous.get("tick",-1)),int(frame.tick),snapshot_elapsed):
			model.recoil_age=0.0
			var shot=state.get("discharge",{})
			var a=shot.get("angle",state.turretAngle)
			model.shot_angle=a
			model.turret.rotation.y=a
			if int(state.playerIndex)==player and float(shot.get("aimError",0.))>deg_to_rad(3.):
				firing_hint="FIRED WHILE TURNING  ·  %.0f° OFF AIM"%rad_to_deg(shot.aimError)
				firing_hint_until=received_at+1.15
			fx.shot(point(state.position,0.72)+Vector3(-sin(a),0,-cos(a))*model.length,state.tankClass)
			if state.tankClass=="heavy" and not hud.reduced:
				var cell=int(state.position.y)*64+int(state.position.x)
				if cell>=0 and cell<terrain.size():ground_fx.report(point(state.position),a,terrain[cell])
		if int(state.playerIndex)==player:
			for cue in combat.receive(frame.get("combatCues",[]),state,int(frame.tick),received_at,active_cues):
				fx.instrument(cue)
			var fill=float(frame.reloadProgressByPlayerIndex.get(str(player),0.))
			var stage=combat.reload_transition(fill,int(state.reloadTicksRemaining),active_cues and frame_logic.is_alive(state))
			if not stage.is_empty():fx.instrument(stage)
		model.from_position=model.node.position;model.from_angle=model.hull.rotation.y
		model.from_turret=model.turret.rotation.y;model.state=state;model.last_seen_tick=int(frame.tick)
		model.node.visible=state.health>0 and state.respawnTicksRemaining<=0
		model.node.get_node("protection").visible=state.invulnerabilityTicksRemaining>0
		if update_indicators:
			# JSON numbers decode as floats. Swift's dictionary keys are integer strings.
			hud.update_tank_indicator(state,player,frame.reloadProgressByPlayerIndex.get(str(int(state.playerIndex)),0))
	for id in tanks:
		var model=tanks[id]
		if not present.has(id):model.node.hide()
		if not model.node.visible:field.paint_vehicle(int(model.state.playerIndex),model)
	shot_continuity=focused and not paused and not map_open and not remote_host_stalled
	if first:update_camera(0)
	var active_objects={}
	for shell in frame.projectiles:
		var key="shell%d"%int(shell.id);active_objects[key]=true
		if not objects.has(key):
			var n=assets.box(Vector3(0.045,0.045,0.24),Color(1,0.84,0.37));add_child(n);n.position=point(shell.position,0.72);objects[key]={"node":n}
		var object=objects[key];object.from=object.node.position;object.to=point(shell.position,0.72)
		object.node.rotation.y=atan2(-shell.velocity.x,shell.velocity.y)
	for mine in frame.mines:
		var key="mine%d"%int(mine.id);active_objects[key]=true
		if not objects.has(key):
			objects[key]=equipment.mine()
			add_child(objects[key].node)
			objects[key].node.position=point(mine.position,.03)
		equipment.arm(objects[key],int(mine.armTicksRemaining))
	for pickup in frame.pickups:
		var event=pickup.get("collection")
		if event is Dictionary and int(event.playerIndex)==player:
			var pickup_id=int(pickup.id);var collected_tick=int(event.tick)
			if pickup_events_seen.get(pickup_id,-1)<collected_tick:
				pickup_events_seen[pickup_id]=collected_tick
				if not first and collected_tick>int(previous.get("tick",0)):
					hud.show_pickup(pickup.type,event)
					if focused and not paused:fx.pickup(point(pickup.position,0.3))
		if not pickup.isActive:continue
		var key="pickup%d"%int(pickup.id);active_objects[key]=true
		if not objects.has(key):
			var n=equipment.cache(pickup.type);add_child(n);n.position=point(pickup.position)
			objects[key]={"node":n}
	for cloud in frame.smokeClouds:
		var key="smoke%d"%int(cloud.id);active_objects[key]=true
		if not objects.has(key):
			var n=fx.smoke_cloud(cloud.radiusTiles);n.position=point(cloud.position,0.65);objects[key]={"node":n}
		elif focused:objects[key].node.emitting=true
	for ping in frame.radarPings:
		var key="radar%d"%int(ping.id);active_objects[key]=true
		if not objects.has(key):
			var n=assets.ring(ping.radiusTiles,Color(0.22,0.85,0.72));add_child(n);n.position=point(ping.position,0.06);objects[key]={"node":n}
	for strike in frame.artilleryStrikes:
		var key="strike%d"%int(strike.id);active_objects[key]=true
		if not objects.has(key):
			var n=assets.ring(strike.radiusTiles,Color(1,0.25,0.1));add_child(n);n.position=point(strike.targetPosition,0.08)
			var tag=ArtilleryWarning.new()
			tag.font=sights.strong
			tag.position.y=0.7
			n.add_child(tag)
			objects[key]={"node":n,"tag":tag}
		objects[key].tag.update_delay(int(strike.delayTicksRemaining))
	for pillbox in message.pillboxMemory:
		var key="pillbox%d"%int(pillbox.id);active_objects[key]=true
		if not objects.has(key):
			objects[key]=equipment.battery()
			add_child(objects[key].node)
			objects[key].node.position=point(pillbox.position)
		equipment.aim(objects[key],pillbox)
	for key in objects.keys():
		if not active_objects.has(key):objects[key].node.queue_free();objects.erase(key)
	var current_impacts={}
	for impact in frame.impacts:
		var id=int(impact.id);current_impacts[id]=true
		if active_cues and not impacts.has(id):
			var armor_hit=impact.get("material","")=="armor"
			fx.blast(point(impact.position,0.4),impact.type in ["explosion","artillery","mineDetonation","nuke"],armor_hit,impact.get("material","")=="shield")
	impacts=current_impacts
	hud.update_frame(frame,player,terrain,mask)
	if not test_output.is_empty():
		if not frame.projectiles.is_empty() or not frame.impacts.is_empty():test_seen_shell=true
		for state in frame.tanks:
			if int(state.playerIndex)!=player:continue
			if state.minesRemaining<3:test_mine=true
			# Inspect the actual UI controls after JSON decoding and HUD updates.
			var fill=float(hud.tank_indicators[int(state.id)].ready.value)
			var expected=float(frame.reloadProgressByPlayerIndex[str(player)])
			test_reload_bar_error=max(test_reload_bar_error,abs(fill-expected),abs(hud.ready_bar.value-expected))
			if state.reloadTicksRemaining>0:
				test_reload_empty=test_reload_empty or fill<0.1
				test_reload_partial=test_reload_partial or (fill>0.1 and fill<0.9)
			elif test_reload_empty:test_reload_ready=test_reload_ready or is_equal_approx(fill,1)

class ArtilleryWarning extends Label3D:
	func _ready():
		billboard=BaseMaterial3D.BILLBOARD_ENABLED
		fixed_size=true
		no_depth_test=true
		font_size=32
		outline_size=9
		outline_modulate=Color("1a1213")
		# Above the river and foam, below the field's visibility pass.
		outline_render_priority=2
		render_priority=3
		get_viewport().size_changed.connect(size_warning)
		size_warning()

	func size_warning():
		# Fixed-size billboards scale with viewport height. Limit their
		# width as well so they stay compact in a tall window.
		var view=get_viewport().get_visible_rect().size
		pixel_size=minf(.00145,.00094*view.x/maxf(1.,view.y))

	func update_delay(ticks: int):
		modulate=Color("ff8052") if ticks<=15 else Color("ffdc7d")
		var seconds=maxf(.1,ticks/30.) if ticks>0 else 0.
		text="INCOMING %.1fs"%seconds

func test_step():
	var local={}
	for state in frame.tanks:
		if int(state.playerIndex)==player:local=state
	if local.is_empty():return
	if test_start==0:test_start=now();test_first=local.duplicate(true)
	var elapsed=now()-test_start
	if elapsed>0.1 and test_engine_idle_pitch==0:test_engine_idle_pitch=fx.engine.pitch_scale
	test_engine_max_pitch=maxf(test_engine_max_pitch,fx.engine.pitch_scale)
	# Exercise the same event path as a real mouse, through Godot's camera projection.
	# The target stays eight tiles away while camera follow/zoom and resize change.
	var cursor=InputEventMouseMotion.new()
	cursor.position=camera.unproject_position(point(local.position,0.72)+Vector3(0.6,0,-0.8)*8)
	Input.parse_input_event(cursor)
	if elapsed>4 and elapsed<5:span=48
	if elapsed>7:span=24
	if elapsed>7.5 and get_window().size!=Vector2i(1920,1080):get_window().size=Vector2i(1920,1080)
	if elapsed>5 and not test_pause_sent:
		test_pause_sent=true;set_activity(false)
	if elapsed>5.5 and test_pause_tick<0:test_pause_tick=int(frame.tick)
	if elapsed>6.5 and not test_resume_sent:
		test_resume_tick=int(frame.tick);test_resume_sent=true;set_activity(true)
	# Allow the Vanguard's 7.5-second reload to finish after the focus pause.
	if elapsed<14:return
	var error=0.0
	for screen in [Vector2(80,120),get_viewport().get_visible_rect().size*0.5,get_viewport().get_visible_rect().size-Vector2(100,150)]:
		error=max(error,camera.unproject_position(aim_point(screen)).distance_to(screen))
	var model=tanks[int(local.id)]
	var forward=-model.turret.global_basis.z.normalized()
	var alignment=rad_to_deg(acos(clampf(forward.dot(Vector3(0.6,0,-0.8)),-1,1)))
	var result={"turret_alignment_degrees":alignment,"tick":frame.tick,"moved_tiles":point(local.position).distance_to(point(test_first.position)),"hull_rotation":abs(angle_difference(test_first.bodyAngle,local.bodyAngle)),"shell_or_impact_seen":test_seen_shell,"mine_used":test_mine,"paused_tick_unchanged":test_pause_tick==test_resume_tick and test_first_resume_tick-test_pause_tick<=2,"resumed_ticks":int(frame.tick)-test_resume_tick,"cursor_error_pixels":error,"terrain_count":terrain.size(),"explored_tiles":mask.count(0)+mask.count(174),"renderer":RenderingServer.get_current_rendering_method(),"headless":(DisplayServer.get_name()=="headless")}
	result.merge({"reload_bar_emptied":test_reload_empty,"reload_bar_partial":test_reload_partial,"reload_bar_ready_again":test_reload_ready,"reload_bar_max_error":test_reload_bar_error})
	result.merge({"listener_distance_from_tank":audio_listener.global_position.distance_to(point(local.position,0.8)),"engine_idle_pitch":test_engine_idle_pitch,"engine_max_pitch":test_engine_max_pitch,"engine_stopped_pitch":fx.engine.pitch_scale,"audio_clips_loaded":fx.clips.keys().filter(func(cue):return fx.clips[cue] is AudioStream),"stray_connection_rejected":test_stray_rejected,"heartbeat_pongs":heartbeat_pongs})
	fx.update_distant_engines([{"bearing":0,"intensity":0.25,"load":0.5}],audio_listener.global_position,1.0,true)
	result["distant_engine_playing"]=fx.distant_engines[0].playing
	result["distant_engine_direction_error"]=fx.distant_engines[0].global_position.distance_to(audio_listener.global_position+Vector3(3,0,0))
	fx.suspend()
	result["engines_stopped_on_suspend"]=not fx.engine.playing and fx.distant_engines.all(func(motor):return not motor.playing)
	result["actions"]=test_receipts
	var file=FileAccess.open(test_output,FileAccess.WRITE);file.store_string(JSON.stringify(result,"  "));file.close();leave()

func leave():
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	send({"type":"leave"});RenderingServer.render_loop_enabled=true;get_tree().quit()

func update_targeting(aim: Vector3):
	for model in tanks.values():
		var state=model.state
		if int(state.playerIndex)!=player:continue
		if not frame_logic.is_alive(state):
			clear_actions()
			artillery_preview.hide()
			hud.targeting_status.text="WEAPONS UNAVAILABLE · RESPAWNING" if state.get("respawnTicksRemaining",0)>0 else "WEAPONS UNAVAILABLE · TANK DESTROYED"
			hud.targeting_status.modulate=Color(0.7,0.75,0.77)
			return
		var text="READY";var color=Color(0.32,0.9,0.65)
		artillery_preview.visible=artillery_aim and not paused
		if artillery_aim:
			var ground_aim=aim_point(pointer,0.0)
			artillery_preview.position=ground_aim+Vector3(0,0.04,0)
			artillery_preview.scale=Vector3.ONE*artillery_radius/3.0
			if not training_preview_reported and pointer_valid and not paused:
				report_training_lesson("artilleryPreview");training_preview_reported=true
			var distance=ground_aim.distance_to(point(state.position))
			text="ARTILLERY · CLICK TO CONFIRM · ESC CANCEL" if distance<=artillery_range else "ARTILLERY · OUT OF RANGE (%.0f TILES)"%artillery_range
			color=Color(1,0.78,0.3) if distance<=artillery_range else Color(1,0.38,0.25)
			artillery_material.albedo_color=color
		elif inspecting:text="INSPECTING · %s RETURN TO TANK"%hud.bindings.title("inspect");color=Color(0.7,0.8,0.9)
		elif not show_aim:text="CANNON READY" if state.reloadTicksRemaining<=0 else "RELOADING"
		else:
			var offset=aim-point(state.position);offset.y=0
			var distance=offset.length()
			var direction=Vector3(-sin(state.turretAngle),0,-cos(state.turretAngle))
			var angle=rad_to_deg(acos(clampf(direction.dot(offset.normalized()),-1,1))) if distance>0.01 else 0.0
			if distance>cannon_range:text="OUT OF RANGE · %.1f / %.0f TILES"%[distance,cannon_range];color=Color(1,0.38,0.25)
			elif angle>3:text="TRAVERSING · %.0f°"%angle;color=Color(1,0.78,0.3)
			elif state.reloadTicksRemaining>0:text="RELOADING";color=Color(1,0.78,0.3)
		hud.targeting_status.text=text;hud.targeting_status.modulate=color
