extends Node3D

var peer=StreamPeerTCP.new()
var buffer=PackedByteArray()
var token=""
var hello_sent=false
var player=1
var solo=true
var frame: Dictionary={}
var received_at=0.0
var heartbeat_at=0.0
var last_poll_at=0.0
var connection_stale=false
var frame_logic=preload("res://frame_logic.gd")
var terrain: Array=[]
var mask=PackedByteArray()
var fog_texture: ImageTexture
var assets=preload("res://scene_assets.gd").new()
var camera=Camera3D.new()
var audio_listener=AudioListener3D.new()
var target=Vector3(8,0,-8)
var span=36.0
var tanks: Dictionary={}
var objects: Dictionary={}
var impacts: Dictionary={}
var fx: Node3D
var hud: CanvasLayer
var reticle: Node3D
var focused=true
var paused=false
var fire_pressed=false
var ability_pressed=false
var mine_pressed=false
var input_elapsed=0.0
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
var test_port=0
var heartbeat_pongs=0

func _ready():
	Engine.max_fps=60
	get_tree().auto_accept_quit=false
	get_window().close_requested.connect(leave)
	get_window().focus_entered.connect(func(): set_activity(true))
	get_window().focus_exited.connect(func(): set_activity(false))
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	var args=OS.get_cmdline_user_args();var port=0
	for i in args.size()-1:
		if args[i]=="--port":port=int(args[i+1])
		elif args[i]=="--token":token=args[i+1]
		elif args[i]=="--test-output":test_output=args[i+1]
	mask.resize(4096);mask.fill(255)
	fog_texture=ImageTexture.create_from_image(Image.create_from_data(64,64,false,Image.FORMAT_R8,mask))
	if not assets.load_world(self,fog_texture):get_tree().quit(2);return
	terrain=assets.original_terrain.duplicate()
	add_child(camera);camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.size=span;camera.near=0.1;camera.far=180;camera.current=true
	add_child(audio_listener);audio_listener.make_current()
	var sun=DirectionalLight3D.new();add_child(sun);sun.position=Vector3(9,35,-10);sun.look_at(Vector3(32,0,-32))
	sun.light_color=Color(1,0.91,0.75);sun.light_energy=1.5;sun.shadow_enabled=true;sun.directional_shadow_max_distance=70
	var fill=DirectionalLight3D.new();add_child(fill);fill.position=Vector3(10,12,-15);fill.look_at(Vector3.ZERO)
	fill.light_color=Color(0.65,0.78,1);fill.light_energy=0.15
	var environment=WorldEnvironment.new();environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color.BLACK
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color(0.6,0.65,0.7);environment.environment.ambient_light_energy=0.5;add_child(environment)
	fx=preload("res://effects.gd").new();add_child(fx)
	hud=preload("res://hud.gd").new();add_child(hud)
	hud.pause_changed.connect(func(value):
		paused=value
		if value:fx.suspend()
		send_activity()
	)
	hud.leave_requested.connect(leave)
	reticle=Node3D.new();add_child(reticle)
	for p in [Vector3(-0.18,0,0),Vector3(0.18,0,0),Vector3(0,0,-0.18),Vector3(0,0,0.18)]:
		var mark=assets.box(Vector3(0.075,0.022,0.075),Color(1,0.86,0.43));mark.position=p;reticle.add_child(mark)
	update_camera(0)
	pointer_window_rect=Rect2i(get_window().position,get_window().size)
	if port<=0:
		hud.score.text="Open Incursion 2 and choose Deploy Solo to start a match."
	else:
		if not test_output.is_empty():
			test_port=port;test_stray=StreamPeerTCP.new();test_stray.connect_to_host("127.0.0.1",port)
		else:peer.connect_to_host("127.0.0.1",port)
	if not (DisplayServer.get_name()=="headless"):set_activity(DisplayServer.window_is_focused())

func now() -> float:return Time.get_ticks_usec()/1000000.0
func point(p: Dictionary, height: float=0.0) -> Vector3:return Vector3(p.x,height,-p.y)

func send(message: Dictionary):
	if peer.get_status()==StreamPeerTCP.STATUS_CONNECTED:peer.put_data((JSON.stringify(message)+"\n").to_utf8_buffer())

func network_poll():
	var time=now()
	if time-last_poll_at>5:heartbeat_at=time
	last_poll_at=time
	peer.poll()
	if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
		if hello_sent:get_tree().quit()
		return
	if not hello_sent:
		peer.set_no_delay(true);hello_sent=true;send({"type":"hello","version":1,"token":token});send_activity()
	var count=peer.get_available_bytes()
	if count>0:
		var packet=peer.get_data(count)
		if packet[0]==OK:buffer.append_array(packet[1])
	if buffer.size()>2000000:leave();return
	var newline=buffer.find(10)
	while newline>=0:
		var message=JSON.parse_string(buffer.slice(0,newline).get_string_from_utf8())
		buffer=buffer.slice(newline+1)
		if message is Dictionary and message.get("type")=="frame" and int(message.get("version",0))==1:consume(message)
		elif message is Dictionary and message.get("type")=="activate":restore_window()
		elif message is Dictionary and message.get("type")=="ping":
			heartbeat_at=time;send({"type":"pong"});heartbeat_pongs+=1
		newline=buffer.find(10)
	connection_stale=hello_sent and time-heartbeat_at>4
	if connection_stale:
		fire_pressed=false;ability_pressed=false;mine_pressed=false
		hud.connection_status.text="Waiting for match connection…"
	else:hud.connection_status.text=""
	if hello_sent and time-heartbeat_at>12:leave()

func set_activity(value: bool):
	if not test_output.is_empty() and (DisplayServer.get_name()=="headless") and not test_pause_sent:value=true
	focused=value
	Engine.max_fps=60 if value else 5
	RenderingServer.render_loop_enabled=value
	if fx!=null and not value:
		fx.suspend()
		for object in objects.values():
			if object.node is GPUParticles3D:object.node.emitting=false
	fire_pressed=false;ability_pressed=false;mine_pressed=false
	send_activity()

func send_activity():send({"type":"activity","focused":focused,"paused":paused})

func _process(delta):
	if test_stray!=null:
		test_stray.poll()
		if test_stray.get_status()==StreamPeerTCP.STATUS_CONNECTED and not test_stray_sent:
			test_stray.put_data((JSON.stringify({"type":"hello","version":1,"token":"invalid-test-token"})+"\n").to_utf8_buffer());test_stray_sent=true
		if test_stray_sent and test_stray.get_status()!=StreamPeerTCP.STATUS_CONNECTED:
			test_stray_rejected=true;test_stray=null;peer.connect_to_host("127.0.0.1",test_port)
	network_poll()
	if get_window().mode!=Window.MODE_MINIMIZED:restore_window_mode=get_window().mode
	if not test_output.is_empty() and not frame.is_empty():test_step()
	if not focused or frame.is_empty():return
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
		var fraction=clampf((now()-received_at)/(1.0/15.0),0,1)
		for id in tanks:
			var model=tanks[id]
			if not model.node.visible:continue
			var state=model.state
			model.node.position=model.from_position.lerp(point(state.position),fraction)
			var hull=model.hull
			var angle=lerp_angle(model.from_angle,state.bodyAngle,fraction)
			var turn=angle_difference(hull.rotation.y,angle)
			hull.rotation.y=angle
			model.turret.rotation.y=lerp_angle(model.from_turret,state.turretAngle,fraction)
			model.left+=state.currentSpeed*delta-turn*0.5;model.right+=state.currentSpeed*delta+turn*0.5
			for j in 52:
				var side=-1.0 if j<26 else 1.0
				var travel=model.left if side<0 else model.right
				var a=((j%26)/26.0+travel/2.8)*TAU
				var shoe=model.shoes[j]
				shoe.position=Vector3(side*0.5,0.22+cos(a)*0.17,sin(a)*0.68);shoe.rotation.x=-a
		for key in objects:
			var o=objects[key]
			if o.has("from"):o.node.position=o.from.lerp(o.to,fraction)
	update_camera(delta)
	for object in objects.values():
		if object.has("pickup_tag"):object.pickup_tag.visible=object.node.position.distance_to(target)<6
	hud.position_tank_indicators(tanks,camera)
	sync_pointer_after_window_change()
	var aim=aim_point(pointer)
	hud.diagnostics.text="RENDER UPDATES %d/s · TICK %d · %d×%d · WIDTH %.0f\nPOINTER %.0f, %.0f · WORLD %.2f, %.2f"%[Engine.get_frames_per_second(),frame.tick,get_viewport().size.x,get_viewport().size.y,span,pointer.x,pointer.y,aim.x,-aim.z]
	reticle.visible=hud.mouse_aim and pointer_valid and not paused
	reticle.position=aim
	input_elapsed+=delta
	if input_elapsed>=1.0/30:
		input_elapsed=0;send_input(aim)

func update_camera(delta: float):
	for model in tanks.values():
		if int(model.state.playerIndex)==player:
			target=target.lerp(model.node.position,1-exp(-delta*7)) if delta>0 else model.node.position
	var elevation=deg_to_rad(35)
	camera.size=span
	camera.position=target+Vector3(sin(PI/4),0,cos(PI/4))*cos(elevation)*35+Vector3(0,sin(elevation)*35,0)
	camera.look_at(target)
	# Listen from the battlefield, not from the elevated orthographic camera.
	audio_listener.global_position=target+Vector3(0,0.8,0)
	audio_listener.global_basis=camera.global_basis

func aim_point(screen: Vector2) -> Vector3:
	var origin=camera.project_ray_origin(screen);var direction=camera.project_ray_normal(screen)
	return origin+direction*((0.72-origin.y)/direction.y)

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

func send_input(aim: Vector3):
	var local={}
	for t in frame.tanks:
		if int(t.playerIndex)==player:local=t
	if local.is_empty():return
	var direction=Vector2(aim.x-local.position.x,-aim.z-local.position.y).normalized() if hud.mouse_aim and pointer_valid else Vector2.ZERO
	var throttle=float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))
	var turn=float(Input.is_physical_key_pressed(KEY_A))-float(Input.is_physical_key_pressed(KEY_D))
	var turret=float(Input.is_physical_key_pressed(KEY_LEFT))-float(Input.is_physical_key_pressed(KEY_RIGHT))
	var firing=fire_pressed or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_SPACE)
	if paused or connection_stale:throttle=0;turn=0;turret=0;firing=false;direction=Vector2.ZERO
	if not test_output.is_empty():
		var t=now()-test_start;throttle=1 if t<2.0 else 0;turn=1 if t>=2 and t<3 else 0
		firing=t>3 and t<4
		ability_pressed=t>3 and t<3.2;mine_pressed=t>3 and t<3.2
	send({"type":"input","input":{"move":{"x":0,"y":0},"aim":{"x":direction.x,"y":direction.y},"throttle":throttle,"hullTurn":turn,"turretTurn":turret,"firing":firing,"abilityActivated":ability_pressed,"dropMine":mine_pressed}})
	fire_pressed=false;ability_pressed=false;mine_pressed=false

func _input(event):
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		pointer=event.position
		pointer_valid=get_viewport().get_visible_rect().has_point(pointer)
		pointer_window_rect=Rect2i(get_window().position,get_window().size)

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_ESCAPE:hud.toggle_pause()
		elif event.physical_keycode==KEY_F3:hud.diagnostics.visible=not hud.diagnostics.visible
		elif event.physical_keycode==KEY_TAB:hud.show_map=not hud.show_map
		elif event.physical_keycode==KEY_E and not paused:ability_pressed=true
		elif event.physical_keycode==KEY_M and not paused:mine_pressed=true
		elif event.physical_keycode==KEY_SPACE and not paused:fire_pressed=true
	if event is InputEventMouseButton and event.pressed and not paused:
		if event.button_index==MOUSE_BUTTON_LEFT:fire_pressed=true
		elif event.button_index==MOUSE_BUTTON_WHEEL_UP:span=max(18,span-2)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:span=min(64,span+2)

func consume(message: Dictionary):
	var first=frame.is_empty();player=int(message.localPlayer);solo=message.solo
	var previous=frame
	frame=message.snapshot;received_at=now()
	hud.pickup_guide=message.get("pickupGuide",{})
	if test_resume_sent and test_first_resume_tick<0:test_first_resume_tick=int(frame.tick)
	var old_terrain=terrain;var old_mask=mask
	if message.has("terrain"):terrain=message.terrain
	if message.has("fog"):
		mask=Marshalls.base64_to_raw(message.fog)
		if mask.size()==4096:fog_texture.update(Image.create_from_data(64,64,false,Image.FORMAT_R8,mask))
	if first or message.has("terrain") or message.has("fog"):
		for index in (assets.props.keys() if first else frame_logic.changed_cells(old_terrain,terrain,old_mask,mask)):
			if assets.props.has(index):assets.props[index].visible=mask[index]<255 and terrain[index]==assets.original_terrain[index]
	for model in tanks.values():model.node.hide()
	for state in frame.tanks:
		var id=int(state.id)
		if not tanks.has(id):
			var node=assets.make_tank(int(state.playerIndex),state.tankClass);add_child(node);node.position=point(state.position)
			var protection=assets.ring(0.82,Color(0.25,0.75,0.95));protection.name="protection";protection.position.y=0.06;node.add_child(protection)
			node.get_node("hull").rotation.y=state.bodyAngle;node.get_node("turret").rotation.y=state.turretAngle
			var hull=node.get_node("hull");var turret=node.get_node("turret");var shoes=[]
			for j in 52:shoes.append(hull.get_node("shoe_%d"%j))
			tanks[id]={"node":node,"hull":hull,"turret":turret,"shoes":shoes,"state":state,"left":0.0,"right":0.0,"last_seen_tick":-2}
		var model=tanks[id]
		if not first and focused and not paused and frame_logic.shot_started(model,state,int(previous.get("tick",-1))):
			var a=state.turretAngle;fx.shot(point(state.position,0.72)+Vector3(-sin(a),0,-cos(a))*1.3)
		model.from_position=model.node.position;model.from_angle=model.hull.rotation.y
		model.from_turret=model.turret.rotation.y;model.state=state;model.last_seen_tick=int(frame.tick)
		model.node.visible=state.health>0 and state.respawnTicksRemaining<=0
		model.node.get_node("protection").visible=state.invulnerabilityTicksRemaining>0
		# JSON numbers decode as floats; Swift's dictionary keys are integer strings.
		hud.update_tank_indicator(state,player,frame.reloadProgressByPlayerIndex.get(str(int(state.playerIndex)),0))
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
			var n=assets.cylinder(0.19,0.09,Color(0.40,0.34,0.18));add_child(n);n.position=point(mine.position,0.06);objects[key]={"node":n}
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
			var n=assets.models.pickup(pickup.type);add_child(n);n.position=point(pickup.position)
			var tag=make_tag();tag.text=hud.pickup_guide.get(pickup.type,pickup.type.to_upper());tag.font_size=24;tag.pixel_size=0.0035;tag.position.y=0.85;n.add_child(tag)
			objects[key]={"node":n,"pickup_tag":tag}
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
			var tag=make_tag();tag.position.y=0.7;n.add_child(tag);objects[key]={"node":n,"tag":tag}
		objects[key].tag.text="INCOMING %.1fs"%(strike.delayTicksRemaining/30.0)
	for pillbox in message.pillboxMemory:
		var key="pillbox%d"%int(pillbox.id);active_objects[key]=true
		if not objects.has(key):
			var n=assets.pillbox();add_child(n);n.position=point(pillbox.position)
			var tag=make_tag();tag.position.y=1.5;n.add_child(tag);objects[key]={"node":n,"tag":tag}
		var n=objects[key].node;n.get_node("turret").rotation.y=pillbox.turretAngle
		n.scale.y=0.35 if pillbox.health<=0 else 1.0
		var owner=int(pillbox.ownerPlayerIndex)
		objects[key].tag.text="%s  %d"%["YOUR PILLBOX" if owner==player else ("NEUTRAL" if owner==0 else "P%d PILLBOX"%owner),pillbox.health]
		objects[key].tag.modulate=Color(0.4,0.9,0.7) if owner==player else Color(1,0.8,0.55)
		if pillbox.health<=0:objects[key].tag.text+=" · REBUILDING"
	for key in objects.keys():
		if not active_objects.has(key):objects[key].node.queue_free();objects.erase(key)
	var current_impacts={}
	for impact in frame.impacts:
		var id=int(impact.id);current_impacts[id]=true
		if focused and not paused and not first and not impacts.has(id):fx.blast(point(impact.position,0.4),impact.type in ["explosion","artillery","mineDetonation","nuke"])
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

func make_tag() -> Label3D:
	var tag=Label3D.new();tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED;tag.pixel_size=0.006;tag.font_size=22;tag.no_depth_test=true
	return tag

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
	var forward=-model.node.get_node("turret").global_basis.z.normalized()
	var alignment=rad_to_deg(acos(clampf(forward.dot(Vector3(0.6,0,-0.8)),-1,1)))
	var result={"turret_alignment_degrees":alignment,"tick":frame.tick,"moved_tiles":point(local.position).distance_to(point(test_first.position)),"hull_rotation":abs(angle_difference(test_first.bodyAngle,local.bodyAngle)),"shell_or_impact_seen":test_seen_shell,"mine_used":test_mine,"paused_tick_unchanged":test_pause_tick==test_resume_tick and test_first_resume_tick-test_pause_tick<=2,"resumed_ticks":int(frame.tick)-test_resume_tick,"cursor_error_pixels":error,"terrain_count":terrain.size(),"explored_tiles":mask.count(0)+mask.count(174),"renderer":RenderingServer.get_current_rendering_method(),"headless":(DisplayServer.get_name()=="headless")}
	result.merge({"reload_bar_emptied":test_reload_empty,"reload_bar_partial":test_reload_partial,"reload_bar_ready_again":test_reload_ready,"reload_bar_max_error":test_reload_bar_error})
	result.merge({"listener_distance_from_tank":audio_listener.global_position.distance_to(point(local.position,0.8)),"engine_idle_pitch":test_engine_idle_pitch,"engine_max_pitch":test_engine_max_pitch,"engine_stopped_pitch":fx.engine.pitch_scale,"audio_clips_loaded":fx.clips.size(),"stray_connection_rejected":test_stray_rejected,"heartbeat_pongs":heartbeat_pongs})
	fx.update_distant_engines([{"bearing":0,"intensity":0.25,"load":0.5}],audio_listener.global_position,1.0,true)
	result["distant_engine_playing"]=fx.distant_engines[0].playing
	result["distant_engine_direction_error"]=fx.distant_engines[0].global_position.distance_to(audio_listener.global_position+Vector3(3,0,0))
	fx.suspend()
	result["engines_stopped_on_suspend"]=not fx.engine.playing and fx.distant_engines.all(func(motor):return not motor.playing)
	var file=FileAccess.open(test_output,FileAccess.WRITE);file.store_string(JSON.stringify(result,"  "));file.close();leave()

func leave():
	send({"type":"leave"});RenderingServer.render_loop_enabled=true;get_tree().quit()
