extends SceneTree
var failures=[]
func check(value: bool, message: String):
	if not value:failures.append(message);printerr(message)
func _initialize():call_deferred("run")

func press(hud, title: String):
	for button in hud.root.find_children("*","Button",true,false):
		if button.text==title and button.is_visible_in_tree():
			button.pressed.emit()
			return
	check(false,"Missing visible action: "+title)

func check_direct_exit(path: String, action: String):
	var hud=preload("res://hud.gd").new()
	hud.settings_path=path
	root.add_child(hud)
	var events=[]
	hud.leave_requested.connect(func():events.append("leave"))
	hud.restart_requested.connect(func():events.append("restart"))
	hud.update_training({"completed":[]})
	hud.toggle_pause()
	for toggle in hud.menu_stack.find_children("*","CheckButton",false,false):
		toggle.button_pressed=not toggle.button_pressed
	var sliders=hud.menu_stack.find_children("*","HSlider",false,false)
	sliders[0].value=1.25
	sliders[1].value=0.23
	sliders[2].value=0.42
	if action=="close":root.close_requested.emit()
	else:press(hud,action)
	var expected=[] if action=="RESUME" else ["restart" if action=="RESTART TRAINING" else "leave"]
	check(events==expected,"Wrong transition count or destination: "+action)
	var hints=JSON.parse_string(FileAccess.get_file_as_string(path+".controls.json"))
	check(not hints.mouseAim and hints.settingsSHA256==FileAccess.get_sha256(path),"Stale lobby hints: "+action)
	hud.free()
	var fresh=preload("res://hud.gd").new()
	fresh.settings_path=path
	root.add_child(fresh)
	check(not fresh.mouse_aim and not fresh.show_map and fresh.reduced,"Lost checkboxes: "+action)
	check(is_equal_approx(fresh.ui_scale,1.25) and is_equal_approx(fresh.volume,0.23)
		and is_equal_approx(fresh.engine_volume,0.42),"Lost sliders: "+action)
	fresh.free()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path+".controls.json")

func check_failed_exit(path: String, retry: bool, stalled: bool=false):
	var hud=preload("res://hud.gd").new()
	hud.settings_path=path
	root.add_child(hud)
	var events=[]
	hud.leave_requested.connect(func():events.append("leave"))
	hud.restart_requested.connect(func():events.append("restart"))
	if not stalled:hud.update_training({"completed":[]})
	hud.toggle_pause()
	hud.menu_stack.find_children("*","CheckButton",false,false)[0].button_pressed=false
	# Opening the menu wrote a file here, so it cannot be a parent directory.
	hud.settings_path=path.path_join("settings.cfg")
	if stalled:
		press(hud,"RESUME")
		check(hud.settings_dirty and not hud.menu.visible,"Resume did not retain the failed save")
		hud.set_host_stalled(true)
		press(hud,"LEAVE MATCH")
		hud.set_host_stalled(false)
	else:press(hud,"RESTART TRAINING" if retry else "LOBBY  /  FRIENDS")
	check(events.is_empty() and hud.settings_notice.visible,"Failed save silently left the match")
	if retry:
		hud.settings_path=path
		press(hud,"RETRY SAVE")
		check(events==["leave" if stalled else "restart"] and not hud.settings_notice.visible,"Retry took the wrong transition")
		var saved=ConfigFile.new()
		check(saved.load(path)==OK and not saved.get_value("game","mouse",true),"Retry lost the changed aim mode")
	else:
		press(hud,"LEAVE ANYWAY")
		check(events==["leave"] and hud.settings_save_error!=OK,"Could not explicitly leave after a failed save")
	hud.free()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path+".controls.json")

func run():
	for action in ["LOBBY  /  FRIENDS","RESTART TRAINING","close","RESUME"]:
		check_direct_exit(OS.get_cache_dir().path_join("incursion-exit-%d.cfg"%Time.get_ticks_usec()),action)
	for retry in [true,false]:
		check_failed_exit(OS.get_cache_dir().path_join("incursion-failed-exit-%d.cfg"%Time.get_ticks_usec()),retry)
		check_failed_exit(OS.get_cache_dir().path_join("incursion-stalled-exit-%d.cfg"%Time.get_ticks_usec()),retry,true)
	var hud=preload("res://hud.gd").new()
	var game=preload("res://battlefield.gd").new();game.hud=hud
	var path=OS.get_cache_dir().path_join("incursion-settings-test-%d"%Time.get_ticks_usec())
	hud.settings_path=path+".cfg";root.add_child(hud)
	var blocker=FileAccess.open(path,FileAccess.WRITE);blocker.store_string("A file cannot contain a settings file.");blocker.close()
	hud.settings_path=path.path_join("settings.cfg")
	hud.volume=0.23;hud.bindings.rebind("ability",KEY_R)
	check(hud.save_settings()!=OK,"Unwritable settings destination must fail")
	check(hud.settings_notice.visible and hud.retry_settings_button.visible,"Failure must offer persistent retry")
	for tick in 100:
		game.hello_sent=true;game.heartbeat_at=tick
		game.update_connection_status(tick)
	check(hud.connection_status.text.is_empty(),"Heartbeat should be healthy")
	check(hud.settings_notice.visible and hud.settings_save_error!=OK,"Healthy heartbeat erased settings failure")
	game.set_host_stalled(true,1);game.set_host_stalled(false,2)
	check(hud.settings_notice.visible,"Host recovery erased settings failure")
	hud.settings_path=path+".cfg"
	hud.retry_settings_button.pressed.emit()
	check(hud.settings_save_error==OK and not hud.settings_notice.visible,"Successful retry must clear failure")
	var persisted=ConfigFile.new()
	check(persisted.load(hud.settings_path)==OK,"Retry did not write settings")
	check(is_equal_approx(persisted.get_value("game","volume",-1),0.23),"Retry lost current volume")
	check(persisted.get_value("bindings","ability",-1)==KEY_R,"Retry lost remapped control")
	DirAccess.remove_absolute(path);DirAccess.remove_absolute(hud.settings_path)
	DirAccess.remove_absolute(hud.settings_path+".controls.json")
	game.camera.free();game.audio_listener.free();game.free();hud.free()
	print(JSON.stringify({"settings_save_checks_passed":failures.is_empty(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
