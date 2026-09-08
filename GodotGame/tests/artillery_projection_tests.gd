extends SceneTree

var failures=[]
var cases=0
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	# A real viewport/world/camera exercises Godot's independent world-to-screen
	# projection, not a duplicate of battlefield's screen-ray intersection formula.
	var viewport=SubViewport.new();viewport.own_world_3d=true;root.add_child(viewport)
	var world=Node3D.new();viewport.add_child(world)
	var battlefield=preload("res://battlefield.gd").new()
	world.add_child(battlefield.camera)
	var camera=battlefield.camera
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.near=0.1;camera.far=180;camera.current=true
	var hud=preload("res://hud.gd").new();root.add_child(hud);battlefield.hud=hud
	battlefield.artillery_preview=Node3D.new();world.add_child(battlefield.artillery_preview)
	battlefield.pointer_valid=true;battlefield.artillery_range=8.0
	for window_size in [Vector2i(1280,720),Vector2i(900,900),Vector2i(1920,1080),Vector2i(720,1100)]:
		viewport.size=window_size
		for zoom in [18.0,36.0,64.0]:
			camera.size=zoom
			for focus in [Vector3(8,0,-8),Vector3(32,0,-32),Vector3(56,0,-56)]:
				for angles in [Vector2(45,35),Vector2(-30,55),Vector2(120,20)]:
					var elevation=deg_to_rad(angles.y);var azimuth=deg_to_rad(angles.x)
					camera.position=focus+Vector3(sin(azimuth)*cos(elevation),sin(elevation),cos(azimuth)*cos(elevation))*35
					camera.look_at(focus)
					for offset in [Vector3.ZERO,Vector3(2,0,-1),Vector3(-2,0,1)]:
						var ground=focus+offset
						battlefield.pointer=camera.unproject_position(ground)
						var recovered=battlefield.aim_point(battlefield.pointer,0.0)
						check(recovered.distance_to(ground)<0.001,"Ground projection drift: %s %s %s %s"%[window_size,zoom,focus,angles])
						var gun=ground+Vector3(0,0.72,0)
						check(battlefield.aim_point(camera.unproject_position(gun)).distance_to(gun)<0.001,"Cannon plane changed")
						# Place tank just inside/outside the range in the direction of
						# the old gun-plane offset; the former bug flips these decisions.
						var horizontal=Vector3(sin(azimuth),0,cos(azimuth))
						for distance in [7.9,8.1]:
							var tank_position=ground-horizontal*distance
							var state={"playerIndex":1,"health":100,"respawnTicksRemaining":0,"position":{"x":tank_position.x,"y":-tank_position.z},"turretAngle":0.0,"reloadTicksRemaining":0}
							battlefield.frame={"tanks":[state]};battlefield.tanks={1:{"state":state}}
							battlefield.artillery_aim=true;battlefield.ability_pressed=false;battlefield.requested_target=null
							battlefield.update_targeting(battlefield.aim_point(battlefield.pointer))
							check((battlefield.artillery_preview.position-Vector3(0,0.04,0)).distance_to(ground)<0.001,"Preview misses cursor ground point")
							check(hud.targeting_status.text.contains("CLICK TO CONFIRM")== (distance<8),"Preview range differs from ground range")
							battlefield.confirm_artillery()
							check(battlefield.ability_pressed==(distance<8),"Confirmation range differs from ground range")
							if distance<8:
								check(Vector2(battlefield.requested_target.x,battlefield.requested_target.y).distance_to(Vector2(ground.x,-ground.z))<0.001,"Confirmed target differs from preview")
						cases+=1
	battlefield.audio_listener.free();battlefield.free();hud.free();viewport.free()
	print(JSON.stringify({"artillery_projection_checks_passed":failures.is_empty(),"camera_cases":cases,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
