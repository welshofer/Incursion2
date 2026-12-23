extends SceneTree
## Check actual panel rectangles for a Retina-sized window and smaller displays.
const HUD = preload("res://hud.gd")
var failures := []
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		printerr(message)

func run() -> void:
	var viewport := SubViewport.new()
	root.add_child(viewport)
	var hud := HUD.new()
	var path := OS.get_cache_dir().path_join("incursion-hud-%d.cfg" % Time.get_ticks_usec())
	hud.settings_path = path
	viewport.add_child(hud)
	var status := hud.health.get_parent().get_parent() as Control
	var score := hud.score.get_parent() as Control
	var screen := maxf(1.0, DisplayServer.screen_get_scale())
	for pixels in [Vector2i(1280,800), Vector2i(960,540), Vector2i(720,1100),
			Vector2i(1920,1080), Vector2i(2560,1600), Vector2i(3440,1440)]:
		viewport.size = pixels
		for requested in [0.75, 1.0, 1.5, 2.0, 3.0]:
			# Explicitly exercise 1× and 2× display factors on headless CI.
			hud.ui_scale = requested / screen
			hud.resize()
			await process_frame
			var scale_factor := hud.root.scale.x
			var center := Vector2(pixels) * 0.5
			var safe := Rect2(center - Vector2(68,56) * scale_factor, Vector2(136,112) * scale_factor)
			var label := "%s at %.2f" % [pixels, requested]
			for panel in [status, score, hud.map]:
				check(not panel.get_global_rect().intersects(safe), "HUD covers player at " + label)
			check(not hud.map.get_global_rect().intersects(status.get_global_rect()), "Map touches status at " + label)
			check(is_equal_approx(hud.ui_scale, requested / screen), "Preference overwritten at " + label)
			check(hud.root.scale.is_equal_approx(Vector2.ONE * scale_factor), "Uneven scale at " + label)
			check((hud.root.size * scale_factor).is_equal_approx(Vector2(pixels)), "Wrong HUD bounds at " + label)
			if pixels == Vector2i(2560,1600) and requested <= 2.0:
				check(is_equal_approx(scale_factor, requested), "Default window changed at " + label)
	# Restore the selected size automatically after growing the same window.
	hud.ui_scale = 2.0 / screen
	viewport.size = Vector2i(1280,800)
	await process_frame
	check(hud.root.scale.x < 2.0, "Retina window failed to fit the HUD")
	viewport.size = Vector2i(2560,1600)
	await process_frame
	check(is_equal_approx(hud.root.scale.x, 2.0), "Growing window failed to restore preferred HUD size")
	viewport.free()
	DirAccess.remove_absolute(path + ".controls.json")
	print(JSON.stringify({"compact_hud_checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
