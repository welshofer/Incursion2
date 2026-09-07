extends SceneTree

var failures=[]
func check(condition: bool, message: String):
	if not condition:failures.append(message);printerr(message)

func _initialize():call_deferred("run")

func run():
	var schema=preload("res://scene_fixture.gd")
	var fixture=JSON.parse_string(FileAccess.get_file_as_string("res://assets/battlefield.json"))
	check(schema.validate(fixture).is_empty(),"Valid fixture rejected")
	for mutation in ["positions","index","parent","material"]:
		var malformed=fixture.duplicate(true)
		match mutation:
			"positions":malformed.meshes[0].parts[0].positions.pop_back()
			"index":malformed.meshes[0].parts[0].indices[0]=999999999
			"parent":malformed.nodes[0].parent=1
			"material":malformed.nodes[2].materials=[]
		check(not schema.validate(malformed).is_empty(),"Malformed fixture accepted: "+mutation)
	var logic=preload("res://frame_logic.gd")
	var model={"last_seen_tick":30,"state":{"reloadTicksRemaining":0}}
	var tank={"reloadTicksRemaining":100,"health":100,"respawnTicksRemaining":0}
	check(logic.shot_started(model,tank,30),"Consecutive firing snapshot lost")
	check(not logic.shot_started(model,tank,32),"Fog reappearance emitted phantom shot")
	check(logic.changed_cells(["road","wall"],["road","road"],PackedByteArray([0,174]),PackedByteArray([0,174]))==[1],"Terrain invalidation incorrect")
	check(logic.changed_cells(["road","wall"],["road","wall"],PackedByteArray([0,174]),PackedByteArray([0,174])).is_empty(),"Unchanged scenery invalidated")
	var hud=preload("res://hud.gd").new();root.add_child(hud);hud.show_map=true
	var snapshot={"matchTimerSeconds":100,"scores":[],"tanks":[]}
	var fog=PackedByteArray();fog.resize(4096);fog.fill(0)
	hud.update_frame(snapshot,1,fixture.terrain,fog)
	check(hud.map_rebuilds==1,"Initial map not built")
	hud.update_frame(snapshot,1,fixture.terrain,fog)
	check(hud.map_rebuilds==1,"Stationary map rebuilt")
	hud.show_map=false;fog[0]=174;hud.update_frame(snapshot,1,fixture.terrain,fog)
	check(hud.map_rebuilds==1,"Hidden map rebuilt")
	hud.show_map=true;hud.update_frame(snapshot,1,fixture.terrain,fog)
	check(hud.map_rebuilds==2,"Map did not catch up after reveal")
	hud.free()
	print(JSON.stringify({"runtime_checks_passed":failures.is_empty(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
