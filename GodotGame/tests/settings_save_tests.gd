extends SceneTree
var failures=[]
func check(value: bool, message: String):
	if not value:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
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
