extends SceneTree
class TrainingBattlefield extends "res://battlefield.gd":
	var messages=[]
	func send(message: Dictionary):messages.append(message)
var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")

func check_aim_lesson(hud):
	hud.update_training({"completed":["drive"]},"heavy")
	hud.toggle_pause()
	var mouse: CheckButton
	var controls=hud.menu_stack.find_children("*","CheckButton",false,false)
	for toggle in controls:
		if toggle.text=="Aim with mouse":mouse=toggle
	if mouse==null:
		check(false,"Missing aim mode toggle")
		return
	mouse.button_pressed=false
	var original=hud.training_guide.text.get_slice("\n",0)
	check(original.contains(hud.bindings.title("turret_left")) and original.contains(hud.bindings.title("turret_right")),"Toggling aim mode left stale guidance")
	for action in ["turret_left","turret_right"]:
		hud.binding_buttons[action].pressed.emit()
		var event=InputEventKey.new()
		event.physical_keycode=KEY_J if action=="turret_left" else KEY_L
		event.pressed=true
		hud._input(event)
	var keys=hud.training_guide.text.get_slice("\n",0)
	check(hud.bindings.keys.turret_left==KEY_J and hud.bindings.keys.turret_right==KEY_L,"Rebind did not apply")
	check(keys.contains(hud.bindings.title("turret_left")) and keys.contains(hud.bindings.title("turret_right")) and not keys.contains("mouse"),"Aim step ignored the remapped turret")
	check(hud.training_guide.text.count(keys)==2,"Aim step and Escape list disagree")
	for button in hud.menu_stack.find_children("*","Button",false,false):
		if button.text=="RESET CONTROLS":button.pressed.emit()
	var defaults=hud.training_guide.text.get_slice("\n",0)
	check(defaults!=keys and defaults==original,"Reset left stale turret keys")
	mouse.button_pressed=true
	check(hud.training_guide.text.count("Move the mouse to turn the turret.")==2,"Mouse guidance not restored")
	check(hud.training_step=="aim" and hud.training_guide.text.contains("1 / 14 completed"),"Editing controls changed class or lesson progress")
	hud.toggle_pause()

func run():
	var path=OS.get_cache_dir().path_join("incursion-ability-%d.cfg"%Time.get_ticks_usec())
	var hud=preload("res://hud.gd").new();hud.settings_path=path;root.add_child(hud)
	check_aim_lesson(hud)
	var viewport=SubViewport.new();viewport.size=Vector2i(1280,720);root.add_child(viewport)
	var game=TrainingBattlefield.new();game.hud=hud
	viewport.add_child(game.camera);game.camera.position=Vector3(12,15,-28);game.camera.look_at(Vector3(12,0,-32));game.camera.current=true
	game.artillery_preview=Node3D.new();viewport.add_child(game.artillery_preview)
	game.pointer_valid=true;game.pointer=Vector2(640,360)
	var tank={"id":1,"playerIndex":1,"position":{"x":12,"y":32},"turretAngle":0.0,"tankClass":"heavy","health":100,"respawnTicksRemaining":0,"reloadTicksRemaining":0,"abilityCooldownTicksRemaining":0}
	game.frame={"tanks":[tank]};game.tanks={1:{"state":tank}}
	hud.update_training({"completed":[]},"heavy")
	check(hud.training_guide.text.contains("right-click") and hud.training_guide.text.contains("4–8"),"Missing safe artillery instructions")
	var ability=InputEventKey.new();ability.physical_keycode=hud.bindings.keys.ability;ability.pressed=true
	game._unhandled_input(ability);game.update_targeting(Vector3(12,0,-32))
	check(game.artillery_preview.visible and game.messages.size()==1 and game.messages[0].lessonAction=="artilleryPreview","Actual preview not recorded")
	var cancel=InputEventKey.new();cancel.physical_keycode=KEY_ESCAPE;cancel.pressed=true
	game._unhandled_input(cancel)
	check(not game.artillery_aim and not game.ability_pressed and game.messages[-1].lessonAction=="artilleryCancel","Cancel queued a strike or missed lesson")
	game._unhandled_input(ability);game.update_targeting(Vector3(12,0,-32))
	var click=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_LEFT;click.pressed=true
	game._unhandled_input(click)
	check(game.ability_pressed and game.requested_target!=null and not game.artillery_aim,"Preview click did not queue real confirmation")
	check(game.messages.all(func(message):return message.lessonAction!="artilleryConfirm"),"Renderer claimed authoritative strike completion")
	game.ability_pressed=false;game.artillery_aim=false;game.messages.clear();hud.update_training(null)
	game._unhandled_input(ability);game.update_targeting(Vector3(12,0,-32));game._unhandled_input(cancel)
	check(game.messages.is_empty(),"Normal match sent lesson telemetry")
	for kind in ["light","medium"]:
		hud.update_training({"completed":[]},kind)
		check(hud.training_guide.text.contains("countdown") and hud.training_guide.text.contains("11 completed"),"Class lesson count/cooldown absent")
	game.camera.free();game.audio_listener.free();game.free();viewport.free();hud.free()
	DirAccess.remove_absolute(path);DirAccess.remove_absolute(path+".controls.json")
	print(JSON.stringify({"ability_training_checks_passed":failures.is_empty(),"failures":failures}));quit(0 if failures.is_empty() else 1)
