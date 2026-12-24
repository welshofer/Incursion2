extends SceneTree
var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var path=OS.get_cache_dir().path_join("incursion-life-%d.cfg"%Time.get_ticks_usec())
	var hud=preload("res://hud.gd").new();hud.settings_path=path;root.add_child(hud)
	var viewport=SubViewport.new();viewport.size=Vector2i(1280,720);root.add_child(viewport)
	var battlefield=preload("res://battlefield.gd").new();battlefield.hud=hud
	viewport.add_child(battlefield.camera);battlefield.camera.position=Vector3(4,15,4);battlefield.camera.look_at(Vector3.ZERO);battlefield.camera.current=true
	battlefield.artillery_preview=Node3D.new();viewport.add_child(battlefield.artillery_preview)
	battlefield.pointer_valid=true;battlefield.pointer=Vector2(640,360)
	var live={"id":1,"playerIndex":1,"position":{"x":0,"y":0},"turretAngle":0.0,"tankClass":"heavy","health":100,"maxHealth":100,"respawnTicksRemaining":0,"reloadTicksRemaining":0,"abilityCooldownTicksRemaining":0,"minesRemaining":3,"invulnerabilityTicksRemaining":0,"speedBoostTicksRemaining":0,"attackBoostTicksRemaining":0}
	for life in [[0,90],[0,0],[100,1],[100,0]]:
		var tank=live.duplicate(true);tank.health=life[0];tank.respawnTicksRemaining=life[1]
		var snapshot={"matchTimerSeconds":720,"scores":[],"tanks":[tank],"reloadProgressByPlayerIndex":{"1":1.0}}
		hud.update_frame(snapshot,1,[],PackedByteArray());hud.update_tank_indicator(tank,1,1.0)
		battlefield.tanks={1:{"state":tank}};battlefield.frame=snapshot
		battlefield.artillery_aim=true;battlefield.fire_pressed=true;battlefield.ability_pressed=true
		battlefield.update_targeting(Vector3(0,0,-2))
		var alive=life==[100,0]
		check((hud.ready_bar.value==1)==alive,"Loaded cannon bar ignores life state")
		check((hud.tank_indicators[1].ready.value==1)==alive,"Tank readiness bar ignores life state")
		check(hud.gun_status.text.contains("READY")==alive,"Cannon status ignores life state")
		check(hud.equipment.text.contains("READY")==alive,"Ability status ignores life state")
		check(battlefield.artillery_preview.visible==alive,"Artillery did not follow death/first-live snapshot")
		if not alive:
			check(hud.targeting_status.text.contains("UNAVAILABLE") and not battlefield.artillery_preview.visible,"Dead targeting/preview still ready")
			battlefield.confirm_artillery();check(not battlefield.ability_pressed,"Destroyed tank queued artillery")
	# Ordinary cannon tracking should not project or recolor the inactive ring.
	battlefield.artillery_aim=false
	var ring=battlefield.artillery_preview
	ring.position=Vector3(3,4,5)
	ring.scale=Vector3(2,2,2)
	var dormant=ring.transform
	battlefield.artillery_material.albedo_color=Color.CYAN
	battlefield.update_targeting(Vector3(0,0,-2))
	check(not ring.visible and ring.transform==dormant and battlefield.artillery_material.albedo_color==Color.CYAN,"Cannon aim updated the inactive ring")
	battlefield.artillery_aim=true
	battlefield.update_targeting(Vector3(0,0,-2))
	check(ring.visible and ring.transform!=dormant and battlefield.artillery_material.albedo_color==hud.targeting_status.modulate,"Artillery failed to refresh its preview on entry")
	battlefield.camera.free();battlefield.audio_listener.free();battlefield.free();viewport.free();hud.free()
	DirAccess.remove_absolute(path+".controls.json")
	print(JSON.stringify({"life_state_checks_passed":failures.is_empty(),"failures":failures}));quit(0 if failures.is_empty() else 1)
