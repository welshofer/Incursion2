extends CanvasLayer
var root: Control
var field_sights: Control
var score: Label
var map_name="RIVER VALLEY"
var match_rules: Dictionary={}
var training_guide: Label
var restart_button: Button
var training_active=false
var training_completed: Array=[]
var training_class="medium"
var training_lane_active=false
var training_step=""
var direction_cues: Control
var health: ProgressBar
var ready_bar: ProgressBar
var tank_status: Label
var gun_status: Label
var equipment: Label
var map: TextureRect
var connection_row: HBoxContainer
var connection_status: Label
var host_leave_button: Button
var settings_path="user://settings.cfg"
var settings_save_error: Error=OK
var settings_notice: HBoxContainer
var retry_settings_button: Button
var discard_settings_button: Button
var settings_dirty=false
var pending_exit: Signal
var map_base: Image
var map_terrain: Array=[]
var map_fog=PackedByteArray()
var map_markers: Dictionary={}
var map_rebuilds=0
var bindings=preload("res://input_bindings.gd").new()
var ui_scale=1.0
var menu_scroll: ScrollContainer
var menu_stack: VBoxContainer
var field_commands: GridContainer
var field_buttons={}
var binding_buttons={}
var waiting_binding=""
var binding_status: Label
var control_hint: Label
var mine_help: Label
var targeting_status: Label
var menu: Control
var diagnostics: Label
var tank_layer: Control
var tank_indicators: Dictionary={}
var pickup_guide: Dictionary={}
var effects_status: Label
var pickup_notice: Label
var pickup_notice_until=0
const TANK_BAR_WIDTH=76.0
var mouse_aim=true
var show_map=true
var reduced=false
var volume=0.7
var engine_volume=0.35
signal pause_changed(value)
signal leave_requested
signal restart_requested
signal field_command_requested(code: int)

func label(text: String, font_size: int=15) -> Label:
	var l=Label.new();l.text=text;l.add_theme_font_size_override("font_size",font_size);return l

func panel() -> PanelContainer:
	var p=PanelContainer.new();var style=StyleBoxFlat.new();style.bg_color=Color(0.035,0.055,0.065,0.95)
	style.set_corner_radius_all(8);style.content_margin_left=16;style.content_margin_right=16
	style.content_margin_top=12;style.content_margin_bottom=12;p.add_theme_stylebox_override("panel",style);return p

func _ready():
	var settings=ConfigFile.new()
	if settings.load(settings_path)==OK:
		mouse_aim=settings.get_value("game","mouse",true);show_map=settings.get_value("game","map",true)
		reduced=settings.get_value("game","reduced",false);volume=settings.get_value("game","volume",0.7)
		engine_volume=settings.get_value("game","engine_volume",0.35)
	ui_scale=clampf(float(settings.get_value("game","hud_scale",1.0)),0.75,1.5)
	bindings.load_settings(settings)
	root=Control.new();root.mouse_default_cursor_shape=Control.CURSOR_CROSS;root.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(root)
	get_viewport().size_changed.connect(resize);resize()
	get_window().close_requested.connect(request_exit)
	tank_layer=Control.new();tank_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE;root.add_child(tank_layer)
	tank_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	connection_row=HBoxContainer.new();root.add_child(connection_row);connection_row.position=Vector2(20,90)
	connection_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	connection_row.add_theme_constant_override("separation",12)
	connection_status=label("",15);connection_row.add_child(connection_status)
	connection_status.add_theme_color_override("font_outline_color",Color.BLACK)
	connection_status.add_theme_constant_override("outline_size",4)
	host_leave_button=Button.new();host_leave_button.text="LEAVE MATCH";connection_row.add_child(host_leave_button);host_leave_button.hide()
	host_leave_button.pressed.connect(request_exit)
	diagnostics=label("",12);root.add_child(diagnostics);diagnostics.position=Vector2(20,110);diagnostics.hide();diagnostics.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var top=panel();root.add_child(top);top.position=Vector2(20,20)
	score=label("INCURSION 2   /   RIVER VALLEY\nConnecting to your match…",18);top.add_child(score)
	pickup_notice=label("",16);root.add_child(pickup_notice)
	pickup_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	pickup_notice.offset_left=-260;pickup_notice.offset_right=260;pickup_notice.offset_top=118
	pickup_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;pickup_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
	pickup_notice.add_theme_color_override("font_outline_color",Color.BLACK);pickup_notice.add_theme_constant_override("outline_size",5)
	pickup_notice.modulate=Color(1,0.86,0.52)
	var bottom=panel();root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT);bottom.offset_left=20;bottom.offset_top=-240
	var v=VBoxContainer.new();v.custom_minimum_size=Vector2(340,0);v.add_theme_constant_override("separation",7);bottom.add_child(v)
	tank_status=label("Preparing tank…",17);v.add_child(tank_status)
	health=ProgressBar.new();style_bar(health,Color(0.32,0.75,0.64));health.show_percentage=false;health.custom_minimum_size.y=12;v.add_child(health)
	gun_status=label("CANNON READY",13);gun_status.modulate=Color(0.95,0.74,0.34);v.add_child(gun_status)
	ready_bar=ProgressBar.new();style_bar(ready_bar,Color(0.94,0.72,0.30));ready_bar.show_percentage=false;ready_bar.custom_minimum_size.y=12;v.add_child(ready_bar)
	targeting_status=label("",11);v.add_child(targeting_status)
	equipment=label("E  ABILITY     M  MINES",12);v.add_child(equipment)
	effects_status=label("",11);effects_status.modulate=Color(0.65,0.87,1);v.add_child(effects_status)
	control_hint=label("",10);v.add_child(control_hint);update_hints()
	map=TextureRect.new();root.add_child(map);map.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	map.offset_left=-180;map.offset_top=-180;map.offset_right=-20;map.offset_bottom=-20
	map.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;map.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;map.mouse_filter=Control.MOUSE_FILTER_IGNORE
	direction_cues=preload("res://direction_cues.gd").new();root.add_child(direction_cues)
	direction_cues.mouse_filter=Control.MOUSE_FILTER_IGNORE;direction_cues.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu=Control.new();root.add_child(menu);menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);menu.hide()
	var shade=ColorRect.new();shade.color=Color(0,0,0,0.7);menu.add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center=CenterContainer.new();menu.add_child(center);center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_scroll=ScrollContainer.new();center.add_child(menu_scroll);menu_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var card=panel();menu_scroll.add_child(card);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var stack=VBoxContainer.new();menu_stack=stack;stack.add_theme_constant_override("separation",12);card.add_child(stack)
	var title=label("THE CROSSING",26)
	title.modulate=Color("f4c373");stack.add_child(title)
	var actions=HBoxContainer.new();stack.add_child(actions)
	var resume=Button.new();resume.text="RESUME";actions.add_child(resume);resume.pressed.connect(toggle_pause)
	var leave=Button.new();leave.text="LOBBY  /  FRIENDS";actions.add_child(leave);leave.pressed.connect(request_exit)
	for button in [resume,leave]:
		button.custom_minimum_size.y=38
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	field_commands=GridContainer.new();field_commands.columns=2;field_commands.hide();stack.add_child(field_commands)
	for code in [KEY_B,KEY_T,KEY_N,KEY_R,KEY_1,KEY_2,KEY_3,KEY_F]:
		var button=Button.new()
		button.custom_minimum_size.y=34
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.pressed.connect(field_command_requested.emit.bind(code))
		field_buttons[code]=button
		field_commands.add_child(button)
	stack.add_child(label("FIELD SETTINGS",17))
	for setting in [["Aim with mouse",mouse_aim,"mouse"],["Show tactical map",show_map,"map"],["Reduce effects",reduced,"reduced"]]:
		var toggle=CheckButton.new();toggle.text=setting[0];toggle.button_pressed=setting[1];stack.add_child(toggle)
		toggle.toggled.connect(func(value):
			if setting[2]=="mouse":
				mouse_aim=value
				update_hints()
			elif setting[2]=="map": show_map=value
			else: reduced=value
			settings_dirty=true
		)
	stack.add_child(label("HUD size",14));var scale_slider=HSlider.new();scale_slider.min_value=0.75;scale_slider.max_value=1.5;scale_slider.step=0.05;scale_slider.value=ui_scale;stack.add_child(scale_slider)
	scale_slider.value_changed.connect(func(value):ui_scale=value;settings_dirty=true;resize())
	stack.add_child(label("Sound volume",14));var slider=HSlider.new();slider.min_value=0;slider.max_value=1;slider.step=0.01;slider.value=volume;stack.add_child(slider)
	slider.value_changed.connect(func(value):volume=value;settings_dirty=true)
	stack.add_child(label("Engine rumble",14));var engine_slider=HSlider.new();engine_slider.min_value=0;engine_slider.max_value=1;engine_slider.step=0.01;engine_slider.value=engine_volume;stack.add_child(engine_slider)
	engine_slider.value_changed.connect(func(value):engine_volume=value;settings_dirty=true)
	mine_help=label("",13);stack.add_child(mine_help);update_hints()
	stack.add_child(label("CONTROLS",20))
	binding_status=label("Choose a control, then press its new key. Escape cancels.",11);binding_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;stack.add_child(binding_status)
	for action in bindings.DEFAULTS:
		var row=HBoxContainer.new();stack.add_child(row)
		var name_label=label(bindings.TITLES[action],13);name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(name_label)
		var button=Button.new();button.text=bindings.title(action);button.custom_minimum_size.x=100;row.add_child(button);binding_buttons[action]=button
		button.pressed.connect(func():waiting_binding=action;binding_status.text="Press a key for "+bindings.TITLES[action]+". Escape cancels.")
	training_guide=label("",13);stack.add_child(training_guide)
	restart_button=Button.new();restart_button.text="RESTART TRAINING";stack.add_child(restart_button);restart_button.hide();restart_button.pressed.connect(request_exit.bind(true))
	var reset=Button.new();reset.text="RESET CONTROLS";stack.add_child(reset);reset.pressed.connect(func():bindings.reset();update_hints();save_settings())
	resize()
	settings_notice=HBoxContainer.new();root.add_child(settings_notice);settings_notice.position=Vector2(20,156)
	var save_message=label("Settings or lobby hints\ncould not be saved.",12);save_message.modulate=Color(1,0.78,0.35);settings_notice.add_child(save_message)
	retry_settings_button=Button.new();retry_settings_button.text="RETRY SAVE";settings_notice.add_child(retry_settings_button)
	retry_settings_button.pressed.connect(func():
		if pending_exit.is_null():save_settings()
		else:request_exit(pending_exit==restart_requested)
	)
	discard_settings_button=Button.new();settings_notice.add_child(discard_settings_button);discard_settings_button.hide()
	discard_settings_button.pressed.connect(func():
		if pending_exit.is_null():return
		var action:=pending_exit
		clear_pending_exit()
		action.emit()
	)
	settings_save_error=bindings.publish_presentation(settings_path,mouse_aim)
	settings_notice.visible=settings_save_error!=OK

# The status panel reaches 392 points from the left and 240 from the bottom.
# Leave a clear 144 × 120 area around the tank on at least one axis. In tall
# or wide views the other axis only needs room for the map and status panels.
static func fitted_scale(pixels: Vector2, requested: float) -> float:
	var center_clearance := maxf(pixels.x / 928.0, pixels.y / 600.0)
	var panel_fit := minf(pixels.x / 620.0, pixels.y / 400.0)
	return minf(requested, minf(center_clearance, panel_fit))

func resize():
	var pixels := get_viewport().get_visible_rect().size
	if pixels.x <= 0 or pixels.y <= 0: return
	var preferred := maxf(1.0, DisplayServer.screen_get_scale()) * float(ui_scale)
	var scale_factor := fitted_scale(pixels, preferred)
	root.scale=Vector2.ONE*scale_factor;root.size=pixels/scale_factor
	if menu_scroll!=null:
		menu_scroll.custom_minimum_size=Vector2(minf(480,root.size.x-40),maxf(150,root.size.y-48))
		menu_stack.custom_minimum_size.x=maxf(240,menu_scroll.custom_minimum_size.x-48)

func install_sights(instruments: Control):
	field_sights=instruments
	add_child(instruments)
	move_child(instruments,0)
	instruments.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	score.get_parent().hide()
	health.get_parent().get_parent().hide()
	tank_layer.hide()
	map.hide()
	direction_cues.compass=false
	connection_row.position=Vector2(20,115)
	diagnostics.position=Vector2(20,155)

func toggle_pause():
	waiting_binding=""
	menu.visible=not menu.visible;pause_changed.emit(menu.visible)
	if menu.visible:
		menu_scroll.scroll_vertical=0
		update_field_commands()
	save_settings()

func update_field_commands():
	field_commands.visible=field_sights!=null and field_sights.game.solo and not field_sights.game.variant.is_empty()
	if not field_commands.visible:return
	var game=field_sights.game
	var finished=game.duel and game.frame.get("winnerPlayerIndex")!=null
	var actions={
		KEY_B:"FREE DRIVE" if game.duel else "START BATTLE",
		KEY_T:"CHANGE TANK",KEY_N:"NEXT START",
		KEY_R:"SWITCH SIDES" if finished else "RESTART ROUND",
		KEY_1:"RIVER VALLEY",KEY_2:"CANYON PASS",KEY_3:"BRIDGE RANGE",
		KEY_F:"SHOW INSTRUMENTS" if field_sights.hud_hidden else "HIDE INSTRUMENTS"
	}
	for code in field_buttons:
		var hint=bindings.shortcut(code,actions[code])
		field_buttons[code].text=actions[code] if hint.is_empty() else hint

func request_exit(restart: bool=false):
	waiting_binding=""
	var action:=restart_requested if restart else leave_requested
	if settings_dirty and save_settings()!=OK:
		pending_exit=action
		discard_settings_button.text="RESTART ANYWAY" if restart else "LEAVE ANYWAY"
		discard_settings_button.show()
		return
	action.emit()

func clear_pending_exit():
	pending_exit=Signal()
	discard_settings_button.hide()

func save_settings() -> Error:
	# Resume, reset or rebind must not later retry a previously cancelled exit.
	clear_pending_exit()
	var settings=ConfigFile.new();settings.set_value("game","mouse",mouse_aim);settings.set_value("game","map",show_map)
	settings.set_value("game","reduced",reduced);settings.set_value("game","volume",volume)
	settings.set_value("game","engine_volume",engine_volume);settings.set_value("game","hud_scale",ui_scale);bindings.save(settings)
	# Write beside the destination and replace only after a complete successful write.
	var temporary=settings_path+".tmp"
	settings_save_error=settings.save(temporary)
	if settings_save_error==OK:settings_save_error=DirAccess.rename_absolute(temporary,settings_path)
	if settings_save_error!=OK:DirAccess.remove_absolute(temporary)
	if settings_save_error==OK:settings_save_error=bindings.publish_presentation(settings_path,mouse_aim)
	# This notification belongs to settings, independently of connection/host state.
	settings_dirty=settings_save_error!=OK
	settings_notice.visible=settings_dirty
	settings_notice.tooltip_text=error_string(settings_save_error) if settings_save_error!=OK else ""
	return settings_save_error

func update_frame(snapshot: Dictionary, player: int, terrain: Array, fog: PackedByteArray):
	if field_sights==null:
		var seconds=max(0,int(snapshot.matchTimerSeconds));var standings=""
		for s in snapshot.scores: standings+="   %s %d" % ["YOU" if int(s.playerIndex)==player else "P%d"%int(s.playerIndex),s.kills]
		score.text="INCURSION 2  /  %s        %02d:%02d\nFIRST TO %d %s" % [map_name,seconds/60,seconds%60,int(match_rules.get("killTarget",10)),standings]
		if training_active:score.text="TRAINING RANGE  /  NO TIME LIMIT\n"+training_guide.text.split("\n")[0]
	for tank in snapshot.tanks:
		if int(tank.playerIndex)!=player:continue
		var alive=preload("res://frame_logic.gd").is_alive(tank)
		# Both HUDs read the host reload fraction and current effect text.
		ready_bar.max_value=1;ready_bar.value=snapshot.reloadProgressByPlayerIndex.get(str(player),1) if alive else 0
		var buffs=[]
		for effect in [["PROTECTED",tank.invulnerabilityTicksRemaining],["SPEED",tank.speedBoostTicksRemaining],["FIREPOWER",tank.attackBoostTicksRemaining]]:
			# A single active tick rounds to zero at tenths precision.
			if effect[1]>0:buffs.append("%s %.1fs"%[effect[0],maxf(.1,effect[1]/30.0)])
		effects_status.text=" · ".join(buffs);effects_status.visible=not buffs.is_empty()
		if field_sights!=null:continue
		var names={"light":"SCOUT","medium":"VANGUARD","heavy":"JUGGERNAUT"}
		tank_status.text="%s     %d / %d" % [names[tank.tankClass],tank.health,tank.maxHealth]
		if tank.respawnTicksRemaining>0:tank_status.text="BACK IN %ds"%int(ceil(tank.respawnTicksRemaining/30.0))
		if not alive and tank.respawnTicksRemaining<=0:tank_status.text="TANK DESTROYED"
		health.max_value=tank.maxHealth;health.value=tank.health
		gun_status.text="● CANNON READY" if tank.reloadTicksRemaining<=0 else "RELOADING    %.1fs"%(tank.reloadTicksRemaining/30.0)
		if not alive:gun_status.text="CANNON UNAVAILABLE"
		equipment.text="%s  %s %s     %s  MINES %d" % [bindings.title("ability"),{"light":"SMOKE","medium":"RADAR","heavy":"ARTILLERY"}[tank.tankClass],"READY" if tank.abilityCooldownTicksRemaining<=0 else "%ds"%int(ceil(tank.abilityCooldownTicksRemaining/30.0)),bindings.title("mine"),tank.minesRemaining]
		if not alive:equipment.text="ABILITY UNAVAILABLE · MINES UNAVAILABLE"
	if field_sights!=null:return
	map.visible=show_map
	if not show_map or terrain.size()!=4096 or fog.size()!=4096:return
	if map_base==null or map_terrain!=terrain or map_fog!=fog:
		map_terrain=terrain.duplicate();map_fog=fog.duplicate();map_rebuilds+=1
		map_base=Image.create(64,64,false,Image.FORMAT_RGB8);map_base.fill(Color(0.01,0.02,0.03))
		for i in 4096:
			if fog[i]==255:continue
			var color=Color(0.16,0.38,0.36) if terrain[i]=="water" else Color(0.39,0.44,0.27)
			if terrain[i] in ["rock","wall","barricade"]:color=Color(0.58,0.57,0.49)
			map_base.set_pixel(i%64,63-i/64,color*(0.4 if fog[i]>0 else 1.0))
		if map.texture==null:map.texture=ImageTexture.create_from_image(map_base)
		else:map.texture.update(map_base)
	for marker in map_markers.values():marker.hide()
	for t in snapshot.tanks:
		if t.health<=0:continue
		var id=int(t.id)
		if not map_markers.has(id):
			var marker=ColorRect.new();marker.size=Vector2(4,4);marker.mouse_filter=Control.MOUSE_FILTER_IGNORE;map.add_child(marker);map_markers[id]=marker
		var marker=map_markers[id];marker.show()
		marker.color=Color.WHITE if int(t.playerIndex)==player else Color(1,0.25,0.18)
		marker.position=Vector2(clampf(t.position.x,0,63)/64.0,1-clampf(t.position.y,0,63)/64.0)*map.size-Vector2(2,2)

func style_bar(bar: ProgressBar, color: Color):
	bar.fill_mode=ProgressBar.FILL_BEGIN_TO_END
	bar.layout_direction=Control.LAYOUT_DIRECTION_LTR
	bar.size_flags_horizontal=Control.SIZE_FILL
	bar.step=0.001
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var background=StyleBoxFlat.new();background.bg_color=Color(0.13,0.18,0.20);background.set_corner_radius_all(4)
	var fill=StyleBoxFlat.new();fill.bg_color=color;fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background",background);bar.add_theme_stylebox_override("fill",fill)

func show_pickup(kind: String, event: Dictionary):
	var message=""
	match kind:
		"health":message="REPAIR  +%d HEALTH"%event.healthRestored if event.healthRestored>0 else "REPAIR  ·  HEALTH ALREADY FULL"
		"ammo":message="AMMO  ·  RELOAD −%.1fs"%(event.reloadTicksRemoved/30.0) if event.reloadTicksRemoved>0 else "AMMO  ·  CANNON ALREADY READY"
		"shield":message="SHIELD  ·  PROTECTED FOR %.1fs"%(event.durationTicks/30.0)
		"speed":message="SPEED BOOST  ·  %.1fs"%(event.durationTicks/30.0)
		"attackBoost":message="FIREPOWER BOOST  ·  %.1fs"%(event.durationTicks/30.0)
		"nuke":message="AREA BLAST TRIGGERED"
	if pickup_notice_until>Time.get_ticks_msec() and pickup_notice.text.count("\n")<2:pickup_notice.text+="\n"+message
	else:pickup_notice.text=message
	pickup_notice_until=Time.get_ticks_msec()+4000

func _process(_delta):
	if pickup_notice!=null:pickup_notice.visible=Time.get_ticks_msec()<pickup_notice_until

func update_tank_indicator(tank: Dictionary, player: int, reload_progress: float):
	var id=int(tank.id)
	if not tank_indicators.has(id):
		var stack=VBoxContainer.new();stack.custom_minimum_size.x=TANK_BAR_WIDTH
		stack.mouse_filter=Control.MOUSE_FILTER_IGNORE;stack.add_theme_constant_override("separation",3)
		tank_layer.add_child(stack)
		var title=label("",11);title.mouse_filter=Control.MOUSE_FILTER_IGNORE
		title.add_theme_color_override("font_outline_color",Color.BLACK);title.add_theme_constant_override("outline_size",4)
		stack.add_child(title)
		var bars=[]
		for color in [Color(0.32,0.85,0.65),Color(0.98,0.76,0.30)]:
			var bar=ProgressBar.new();style_bar(bar,color);bar.show_percentage=false
			bar.custom_minimum_size=Vector2(TANK_BAR_WIDTH,6);bar.max_value=1
			stack.add_child(bar);bars.append(bar)
		tank_indicators[id]={"stack":stack,"title":title,"health":bars[0],"ready":bars[1]}
	var indicator=tank_indicators[id]
	indicator.title.text="%s  %d"%["YOU" if int(tank.playerIndex)==player else "P%d"%int(tank.playerIndex),tank.health]
	indicator.health.value=clampf(float(tank.health)/maxf(1,tank.maxHealth),0,1)
	indicator.ready.visible=int(tank.playerIndex)==player
	indicator.ready.value=clampf(reload_progress,0,1) if preload("res://frame_logic.gd").is_alive(tank) else 0

func position_tank_indicators(models: Dictionary, camera: Camera3D):
	for id in tank_indicators:
		var indicator=tank_indicators[id].stack
		if not models.has(id) or not models[id].node.visible:
			indicator.hide();continue
		var world_position=models[id].node.global_position+Vector3(0,1.45,0)
		var screen_position=camera.unproject_position(world_position)/root.scale
		indicator.visible=not camera.is_position_behind(world_position) and Rect2(Vector2.ZERO,root.size).has_point(screen_position)
		# Screen-space controls stay horizontal and legible at every camera zoom.
		indicator.position=(screen_position-Vector2(indicator.size.x/2,indicator.size.y)).round()

func update_hints():
	if mine_help!=null:
		mine_help.text="Destroy a turret to capture it. It rebuilds and fights for you.\n%s drops a mine behind you. Move clear before it arms.\nDrive over crates for power-ups. Online matches stay live."%bindings.title("mine")
	if control_hint!=null:
		var aim="MOUSE" if mouse_aim else "%s %s"%[bindings.title("turret_left"),bindings.title("turret_right")]
		control_hint.text="%s %s DRIVE · %s %s TURN · %s AIM\nCLICK / %s FIRE · %s INSPECT · ESC MENU"%[bindings.title("drive_forward"),bindings.title("drive_back"),bindings.title("turn_left"),bindings.title("turn_right"),aim,bindings.title("fire"),bindings.title("inspect")]
	for action in binding_buttons:binding_buttons[action].text=bindings.title(action)
	if menu!=null and menu.visible:update_field_commands()
	if training_active:refresh_training_guide()

func _input(event):
	if waiting_binding.is_empty() or not event is InputEventKey or not event.pressed or event.echo:return
	get_viewport().set_input_as_handled()
	if event.physical_keycode==KEY_ESCAPE:waiting_binding="";binding_status.text="Binding cancelled.";return
	if event.ctrl_pressed or event.meta_pressed or event.alt_pressed:binding_status.text="Use a single key without Command, Control or Option.";return
	var problem=bindings.rebind(waiting_binding,event.physical_keycode)
	if not problem.is_empty():binding_status.text=problem;return
	waiting_binding="";update_hints()
	binding_status.text="Control saved." if save_settings()==OK else "Control active for this match. Retry saving below."

func update_training(progress,tank_class: String="medium"):
	training_active=progress is Dictionary
	training_completed=progress.get("completed",[]) if training_active else []
	training_class=tank_class
	restart_button.visible=training_active
	refresh_training_guide()

# Bindings can change while the paused simulation is not sending new lesson frames.
func refresh_training_guide():
	training_step=""
	training_lane_active=false
	if not training_active:training_guide.text="";return
	var done=training_completed
	var lessons={
		"drive":"Drive away from the start using your drive keys.",
		"aim":"Move the mouse to turn the turret." if mouse_aim else "Use %s and %s to turn the turret."%[bindings.title("turret_left"),bindings.title("turret_right")],
		"blocked":"Aim past the rocks west of the gold marker. Fire when the red diamond marks cover.",
		"reload":"Fire once and watch the lower bar refill.",
		"front":"From the gold marker, hit the marked Vanguard head-on. The nose has the thickest armor.",
		"rear":"Fire at the other Vanguard from behind. Compare the damage to the front hit.",
		"mine":"Drop a mine with "+bindings.title("mine")+".",
		"capture":"Destroy the nearby pillbox to capture it.",
		"blind":"Return to the gold firing-lane marker and fire along its arrow into fog."
	}
	var ability_key=bindings.title("ability")
	match training_class:
		"light":lessons["smoke"]="Press %s to release smoke around your tank. Watch the cloud obscure sight, then fade."%ability_key
		"medium":lessons["radar"]="Drive east a few tiles from the gold marker, then press %s. Watch radar reveal the stationary target within 15 tiles."%ability_key
		"heavy":
			lessons["artilleryPreview"]="Point at open ground nearby and press %s to preview artillery. The gold circle shows the blast area."%ability_key
			lessons["artilleryCancel"]="Cancel the preview with Escape or right-click. No shot or cooldown is spent."
			lessons["artilleryConfirm"]="Press %s again, aim at open ground 4–8 tiles away, then click to confirm. Watch the delayed blast; stay outside the circle."%ability_key
			lessons["artillery"]="Launch a valid artillery strike and watch the marked blast area."
	lessons["abilityCooldown"]="Watch your ability countdown reach READY before using it again."
	var lines=PackedStringArray()
	for key in lessons:
		if not key in done:
			training_step=key
			training_lane_active=key in ["blocked","front","rear","blind","radar"]
			direction_cues.show_direction=key=="blind"
			lines.append(lessons[key])
			break
	if lines.is_empty():lines.append("TRAINING COMPLETE · Explore, practice, or restart from this menu.")
	var completed_count=0
	for key in lessons:
		if key in done:completed_count+=1
	lines.append("%d / %d completed · Targets never fire back."%[completed_count,lessons.size()])
	for key in lessons:lines.append(("✓ " if key in done else "○ ")+lessons[key])
	training_guide.text="\n".join(lines)

func set_host_stalled(stalled: bool):
	connection_status.text="Waiting for host… Reconnecting automatically." if stalled else ""
	host_leave_button.visible=stalled

func update_direction_cues(camera: Camera3D, focus: Vector3):
	direction_cues.visible=not menu.visible and (field_sights==null or (training_lane_active and not field_sights.game.map_open))
	if direction_cues.visible:
		direction_cues.update_camera(camera,focus,root.scale,training_lane_active)
	elif not direction_cues.lane.is_empty():
		direction_cues.lane.clear()
