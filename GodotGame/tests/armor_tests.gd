extends SceneTree
var failures=[]
var textured_surfaces=0
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func triangles_by_assembly(node: Node, result: Dictionary, assembly: String="root"):
	if node.name in ["hull","turret","recoil"]:assembly=str(node.name)
	if node is MeshInstance3D:
		for i in node.mesh.get_surface_count():
			var arrays=node.mesh.surface_get_arrays(i)
			var count=arrays[Mesh.ARRAY_VERTEX].size() if arrays[Mesh.ARRAY_INDEX]==null else arrays[Mesh.ARRAY_INDEX].size()
			result[assembly]=result.get(assembly,0)+count/3
	for child in node.get_children():triangles_by_assembly(child,result,assembly)
func inspect(node: Node, variants: Dictionary, team: Color):
	if node is MeshInstance3D:
		for i in node.mesh.get_surface_count():
			var mat=node.material_override if node.material_override!=null else node.get_surface_override_material(i)
			if mat.get_shader_parameter("surface_kind")!=5:continue
			textured_surfaces+=1
			var variant=int(mat.get_shader_parameter("armor_variant"));variants[variant]=true
			check(mat.get_shader_parameter("armor_atlas")!=null,"Missing tank atlas binding")
			var arrays=node.mesh.surface_get_arrays(i)
			var coords=arrays[Mesh.ARRAY_TEX_UV]
			check(coords!=null and coords.size()==arrays[Mesh.ARRAY_VERTEX].size(),"Baked armor lost UVs")
			if coords!=null:
				var low=Vector2.ONE;var high=Vector2.ZERO
				for uv in coords:
					check(uv.is_finite() and uv.x>=0 and uv.x<=1 and uv.y>=0 and uv.y<=1,"Panel UV outside quadrant")
					low=low.min(uv);high=high.max(uv)
				check((high-low).length()>0.5,"Collapsed panel coordinates")
			if variant in [0,3]:
				var paint=mat.get_shader_parameter("paint")
				# Stowage is neutral; other painted armor must retain each team's hue.
				if not is_equal_approx(paint.r,0.49):
					check(abs(paint.g/paint.r-team.g/team.r)<0.002 and abs(paint.b/paint.r-team.b/team.r)<0.002,"Team paint hue changed")
	for child in node.get_children():inspect(child,variants,team)
func _initialize():call_deferred("run")
func run():
	var assets=preload("res://scene_assets.gd").new()
	var fog=Image.create(64,64,false,Image.FORMAT_R8);fog.fill(Color.BLACK);assets.fog_texture=ImageTexture.create_from_image(fog)
	assets.models=preload("res://battlefield_models.gd").new(assets)
	var atlas=assets.armor_atlas
	check(atlas.get_width()==1254 and atlas.get_height()==1254,"Unexpected texture budget increase")
	var colors=[Color(0.28,0.49,0.90),Color(0.80,0.23,0.13),Color(0.40,0.59,0.17),Color(0.95,0.64,0.15)]
	var triangle_counts={}
	for kind in ["light","medium","heavy"]:
		var authored=assets.models.authored_tank(1,kind);var expected={};triangles_by_assembly(authored,expected);authored.free()
		for player in range(1,5):
			var tank=assets.make_tank(player,kind);var actual={};triangles_by_assembly(tank,actual)
			check(actual==expected,"Baking dropped geometry for "+kind+": "+str(actual)+" vs "+str(expected))
			check(tank.get_node("turret/recoil").get_child_count()==2,"Recoil batching changed")
			var variants={};inspect(tank,variants,colors[player-1])
			check(variants.size()==4,"Missing armor/steel/rubber variants for "+kind)
			triangle_counts[kind]=actual;tank.free()
	var prop=assets.models.pickup("ammo")
	check(prop.get_child(0).material_override.get_shader_parameter("surface_kind")==3,"Non-tank prop material changed");prop.free()
	print(JSON.stringify({"armor_checks_passed":failures.is_empty(),"classes":3,"teams":4,"textured_surfaces":textured_surfaces,"triangles":triangle_counts,"atlas_size":[atlas.get_width(),atlas.get_height()],"failures":failures}))
	quit(0 if failures.is_empty() else 1)
