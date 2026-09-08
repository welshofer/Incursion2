extends SceneTree
# Bake authored class geometry once; gameplay instantiates model resources.
func _initialize():call_deferred("run")

func own(node: Node, top: Node):
	for child in node.get_children():child.owner=top;own(child,top)

func run():
	var assets=preload("res://scene_assets.gd").new()
	var image=Image.create(64,64,false,Image.FORMAT_R8);image.fill(Color.BLACK)
	assets.fog_texture=ImageTexture.create_from_image(image)
	assets.original_terrain.resize(4096);assets.original_terrain.fill("road");assets.create_vegetation_mask()
	var models=preload("res://battlefield_models.gd").new(assets)
	for kind in ["light","medium","heavy","pillbox","pillbox_damaged"]:
		var tank=models.authored_pillbox(kind=="pillbox_damaged") if kind.begins_with("pillbox") else models.authored_tank(1,kind)
		# Merge static armor by material inside each independently rotating assembly.
		var assemblies=tank.get_children()
		var recoil=tank.get_node_or_null("turret/recoil")
		if recoil!=null:assemblies.append(recoil)
		for assembly in assemblies:
			var groups={}
			for part in assembly.get_children():
				if not part is MeshInstance3D or str(part.name).begins_with("shoe_"):continue
				var spec=part.material_override.get_meta("material_spec")
				var key=JSON.stringify(spec)
				if not groups.has(key):
					var tool=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
					groups[key]={"tool":tool,"spec":spec}
				groups[key].tool.append_from(part.mesh,0,part.transform)
				assembly.remove_child(part);part.free()
			for key in groups:
				var group=groups[key];var mesh=group.tool.commit();var material=StandardMaterial3D.new()
				material.set_meta("material_spec",group.spec);mesh.surface_set_material(0,material)
				var part=MeshInstance3D.new();part.mesh=mesh;assembly.add_child(part)
			for part in assembly.get_children():
				if part is MeshInstance3D and str(part.name).begins_with("shoe_"):
					var material=StandardMaterial3D.new();material.set_meta("material_spec",part.material_override.get_meta("material_spec"));part.material_override=material
		own(tank,tank)
		var scene=PackedScene.new();scene.pack(tank)
		var result=ResourceSaver.save(scene,"res://assets/models/%s.scn"%kind)
		if result!=OK:push_error("Could not save "+kind);quit(1);return
		tank.free()
	print("Authored Scout, Vanguard and Juggernaut model resources.");quit()
