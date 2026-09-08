extends SceneTree
var failures=[]
func check(value: bool, message: String):
	if not value:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var path=OS.get_cache_dir().path_join("incursion-controls-%d.cfg"%Time.get_ticks_usec())
	var hud=preload("res://hud.gd").new();hud.settings_path=path;root.add_child(hud)
	check(hud.bindings.rebind("ability",KEY_R)=="","Rebind failed")
	hud.mouse_aim=false
	check(hud.save_settings()==OK,"Save failed")
	var settings=ConfigFile.new();check(settings.load(path)==OK,"Reload failed")
	var next_match=preload("res://input_bindings.gd").new();next_match.load_settings(settings)
	var event=InputEventKey.new();event.physical_keycode=KEY_R;event.pressed=true
	check(next_match.event_is(event,"ability"),"Displayed R does not activate ability in next match")
	var old_event=InputEventKey.new();old_event.physical_keycode=KEY_E;old_event.pressed=true
	check(not next_match.event_is(old_event,"ability"),"Old key remains active")
	var presentation=JSON.parse_string(FileAccess.get_file_as_string(path+".controls.json"))
	check(presentation.titles.ability==next_match.title("ability") and presentation.titles.ability=="R","Presentation differs from effective mapping")
	check(not presentation.mouseAim and presentation.settingsSHA256==FileAccess.get_sha256(path),"Presentation identity or aim mode wrong")
	# A failed sidecar replacement is a persistent, retryable settings error.
	DirAccess.remove_absolute(path+".controls.json");DirAccess.make_dir_absolute(path+".controls.json")
	check(hud.save_settings()!=OK and hud.settings_notice.visible,"Export failure hidden")
	DirAccess.remove_absolute(path+".controls.json");hud.retry_settings_button.pressed.emit()
	check(hud.settings_save_error==OK and not hud.settings_notice.visible,"Export retry failed")
	hud.bindings.reset();check(hud.save_settings()==OK,"Reset save failed")
	settings.load(path);next_match.load_settings(settings)
	presentation=JSON.parse_string(FileAccess.get_file_as_string(path+".controls.json"))
	check(next_match.event_is(old_event,"ability") and presentation.titles.ability==next_match.title("ability"),"Reset hints or next-match action stale")
	DirAccess.remove_absolute(path);DirAccess.remove_absolute(path+".controls.json");hud.free()
	print(JSON.stringify({"control_preferences_checks_passed":failures.is_empty(),"failures":failures}));quit(0 if failures.is_empty() else 1)
