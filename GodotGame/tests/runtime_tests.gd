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
	var bindings=preload("res://input_bindings.gd").new();bindings.reset()
	check(not bindings.rebind("mine",KEY_W).is_empty(),"Conflicting key binding accepted")
	check(bindings.rebind("mine",KEY_N).is_empty(),"Valid key binding rejected")
	var config=ConfigFile.new();bindings.save(config)
	var restored=preload("res://input_bindings.gd").new();restored.load_settings(config)
	check(restored.keys.mine==KEY_N,"Bindings did not survive settings reload")
	check(not restored.rebind("mine",KEY_ESCAPE).is_empty(),"Reserved menu key rebound")
	bindings.reset()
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
	hud.update_training({"completed":[]})
	check(hud.restart_button.visible,"Training restart unavailable")
	check(hud.training_guide.text.contains("Drive away"),"First training lesson missing")
	hud.update_training({"completed":["drive","aim","reload","mine","capture","blind"]})
	check(not hud.training_guide.text.begins_with("TRAINING COMPLETE"),"Core actions alone must not finish ability training")
	hud.update_training({"completed":["drive","aim","reload","mine","capture","blind","radar","abilityCooldown"]})
	check(hud.training_step=="blocked" and hud.training_guide.text.contains("red diamond"),"Missing range exercise")
	hud.update_training({"completed":["drive","aim","reload","mine","capture","blind","radar","abilityCooldown","blocked","front","rear"]})
	check(hud.training_guide.text.begins_with("TRAINING COMPLETE"),"Training completion missing")
	hud.free()
	for map_name in ["canyon_pass","training_ground"]:
		var world=Node3D.new();root.add_child(world)
		var assets=preload("res://scene_assets.gd").new()
		var image=Image.create(64,64,false,Image.FORMAT_R8);image.fill(Color.BLACK)
		check(assets.load_world(world,ImageTexture.create_from_image(image),map_name),"Map failed to render: "+map_name)
		var source=JSON.parse_string(FileAccess.get_file_as_string("res://maps/%s.json"%map_name))
		check(assets.original_terrain==source.terrain,"Rendered map differs from source: "+map_name)
		var ground=assets.material({"color":[1,1,1,1],"ground_texture":true})
		check(assets.terrain_mask!=null and ground.get_shader_parameter("terrain_mask")==assets.terrain_mask,"Reference ground mask missing")
		for layer in ["albedo","normal","roughness"]:
			check(ground.get_shader_parameter("terrain_"+layer)!=null,"Reference ground missing "+layer)
		var rock=assets.material({"color":[1,1,1,1],"surface_kind":3})
		check(rock.get_shader_parameter("surface_atlas")!=null,"Reference prop atlas missing")
		for index in assets.props:
			check(assets.props[index].position.distance_to(Vector3(index%64+0.5,assets.props[index].position.y,-(index/64+0.5)))<0.001,"Prop offset does not match cell")
		for kind in ["light","medium","heavy"]:
			var authored=assets.make_tank(1,kind);world.add_child(authored)
			for part in authored.get_node("hull").get_children():
				if part is MeshInstance3D:check(part.get_active_material(0) is ShaderMaterial,"Unresolved authored tank material: "+kind+"/"+str(part.name))
			check(authored.get_node("hull").has_node("shoe_51"),"Animated tread attachment missing")
		world.free()
	print(JSON.stringify({"runtime_checks_passed":failures.is_empty(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
