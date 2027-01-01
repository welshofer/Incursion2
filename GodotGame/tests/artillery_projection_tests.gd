extends SceneTree

var failures=[]
var cases=0
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")

func check_edges(game):
	# A vertical ray through the viewport center keeps exact 0 and 64 edges representable.
	game.camera.basis=Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP)
	var tints={}
	for target in [Vector2(-0.5,8.5),Vector2(0,8.5),Vector2(0.5,8.5),Vector2(64,8.5),
			Vector2(8.5,0),Vector2(8.5,64),Vector2(8.5,-0.5),Vector2(8.5,63.5)]:
		var ground=Vector3(target.x,0,-target.y)
		game.camera.position=ground+Vector3.UP*20
		game.pointer=game.camera.unproject_position(ground)
		var tank=target.clamp(Vector2(6.5,6.5),Vector2(57.5,57.5))
		var state={"playerIndex":1,"health":160,"respawnTicksRemaining":0,"position":{"x":tank.x,"y":tank.y}}
		game.frame={"tanks":[state]};game.tanks={1:{"state":state}}
		var inside=target.x>=0 and target.x<64 and target.y>=0 and target.y<64
		for valid_pointer in [false,true]:
			game.clear_actions()
			game.pointer_valid=valid_pointer
			game.artillery_aim=true
			game.update_targeting(game.aim_point(game.pointer))
			var allowed=inside and valid_pointer
			var status=game.hud.targeting_status.text
			check(status.contains("CLICK TO CONFIRM")==allowed,"Wrong confirmation hint at "+str(target))
			check(game.artillery_preview.visible==valid_pointer,"Invalid cursor left an active ring")
			if valid_pointer:tints[inside]=game.artillery_material.albedo_color
			if valid_pointer and not inside:
				check(status.contains("OUTSIDE"),"Off-field target needs its own reason")
			game.confirm_artillery()
			check(game.artillery_aim!=allowed,"Rejected target did not retain aim at "+str(target))
			check(game.feedback.queue.size()==int(allowed),"Wrong queued strike count at "+str(target))
			if allowed and not game.feedback.queue.is_empty():
				var tap=game.feedback.queue[0]
				check(tap.kind=="ability" and Vector2(tap.target.x,tap.target.y).is_equal_approx(target),"Strike moved from the displayed ground point")
	check(tints[true]!=tints[false],"Off-field and eligible rings have the same tint")
	game.clear_actions()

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
			check_edges(battlefield)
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
							battlefield.clear_actions()
							battlefield.artillery_aim=true
							battlefield.update_targeting(battlefield.aim_point(battlefield.pointer))
							check((battlefield.artillery_preview.position-Vector3(0,0.04,0)).distance_to(ground)<0.001,"Preview misses cursor ground point")
							check(hud.targeting_status.text.contains("CLICK TO CONFIRM")== (distance<8),"Preview range differs from ground range")
							if distance>8:check(hud.targeting_status.text.contains("OUT OF RANGE"),"Distant target mislabeled")
							battlefield.confirm_artillery()
							check(battlefield.feedback.queue.size()==int(distance<8),"Incorrect number of strikes queued")
							check(battlefield.ability_pressed==(distance<8),"Confirmation range differs from ground range")
							if distance<8:
								check(Vector2(battlefield.requested_target.x,battlefield.requested_target.y).distance_to(Vector2(ground.x,-ground.z))<0.001,"Confirmed target differs from preview")
						cases+=1
	battlefield.audio_listener.free();battlefield.free();hud.free();viewport.free()
	print(JSON.stringify({"artillery_projection_checks_passed":failures.is_empty(),"camera_cases":cases,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
