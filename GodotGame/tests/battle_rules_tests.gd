extends SceneTree
var failures=[]
func check(value: bool, message: String):
	if not value:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var path=OS.get_cache_dir().path_join("incursion-rules-%d.cfg"%Time.get_ticks_usec())
	var hud=preload("res://hud.gd").new();hud.settings_path=path;root.add_child(hud)
	for rules in [{"killTarget":10,"timeLimitSeconds":720},{"killTarget":50,"timeLimitSeconds":1800}]:
		hud.match_rules=rules
		hud.update_frame({"matchTimerSeconds":rules.timeLimitSeconds,"scores":[],"tanks":[]},1,[],PackedByteArray())
		check(hud.score.text.contains("FIRST TO %d"%rules.killTarget),"HUD has wrong kill target")
		check(hud.score.text.contains("%02d:00"%(rules.timeLimitSeconds/60)),"HUD has wrong round timer")
	hud.training_active=true
	hud.update_frame({"matchTimerSeconds":86400,"scores":[],"tanks":[]},1,[],PackedByteArray())
	check(hud.score.text.contains("NO TIME LIMIT") and not hud.score.text.contains("FIRST TO"),"Training must stay exempt")
	hud.free();DirAccess.remove_absolute(path+".controls.json")
	print(JSON.stringify({"battle_rules_checks_passed":failures.is_empty(),"failures":failures}));quit(0 if failures.is_empty() else 1)
