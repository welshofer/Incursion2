extends RefCounted

var fog_texture: ImageTexture
var templates: Dictionary = {}
var props: Dictionary = {}
var original_terrain: Array = []
var materials: Dictionary = {}
var terrain_shader = preload("res://terrain.gdshader")
var armor_atlas=preload("res://assets/armor-surface-atlas-v1.png")
var vegetation_mask: ImageTexture
var terrain_mask: ImageTexture
var models

func material(spec: Dictionary) -> ShaderMaterial:
	var key = JSON.stringify(spec)
	if materials.has(key): return materials[key]
	var m = ShaderMaterial.new()
	m.shader = terrain_shader
	var c = spec.color
	var color=Color(c[0],c[1],c[2],c[3])
	var kind=int(spec.get("surface_kind",-1))
	if spec.get("ground_texture",false):
		kind=1 if c[1]>c[0]*1.05 or c[0]>c[1]*1.2 else 0
		color=Color(1.1,1.12,1.15)
	elif c[0]<0.12 and c[1]>0.25 and spec.get("metallic",0)>0.3:kind=4
	m.set_shader_parameter("paint",color)
	m.set_shader_parameter("surface_kind",kind)
	# Crossing uses this palette for solid effects. Only reference worlds need the maps.
	if spec.get("ground_texture",false):
		m.set_shader_parameter("vegetation_mask",vegetation_mask)
		m.set_shader_parameter("terrain_mask",terrain_mask)
		m.set_shader_parameter("terrain_albedo",load("res://assets/terrain-albedo-v2.png"))
		m.set_shader_parameter("terrain_normal",load("res://assets/terrain-normal-v2.png"))
		m.set_shader_parameter("terrain_roughness",load("res://assets/terrain-roughness-v2.png"))
	elif kind in [0,1,2,3]:
		m.set_shader_parameter("surface_atlas",load("res://assets/battlefield-materials-v1.png"))
	elif kind==5:
		m.set_shader_parameter("armor_atlas",armor_atlas)
		m.set_shader_parameter("armor_variant",int(spec.get("armor_variant",0)))
	m.set_meta("material_spec",spec)
	m.set_shader_parameter("metal", spec.get("metallic",0))
	m.set_shader_parameter("rough", spec.get("roughness",0.8))
	m.set_shader_parameter("ground_surface",spec.get("ground_texture",false))
	m.set_shader_parameter("fog_mask",fog_texture)
	materials[key]=m
	return m

func load_world(parent: Node3D, fog: ImageTexture, map_name: String="river_valley") -> bool:
	fog_texture=fog
	models=preload("res://battlefield_models.gd").new(self)
	if map_name!="river_valley":return preload("res://grid_world.gd").load_map(self,parent,map_name)
	var fixture = JSON.parse_string(FileAccess.get_file_as_string("res://assets/battlefield.json"))
	var validation=preload("res://scene_fixture.gd").validate(fixture)
	if not validation.is_empty():push_error(validation);return false
	original_terrain=fixture.terrain
	create_vegetation_mask()
	# Classify entire prototype branches before allocating any meshes or nodes.
	var dispositions=[];var used_meshes={}
	for spec in fixture.nodes:
		var parent_index=int(spec.parent)
		var disposition="keep"
		if spec.name.begins_with("tank_") or (parent_index>=0 and dispositions[parent_index]!="keep"):disposition="skip"
		elif spec.name.begins_with("terrain-") and original_terrain[int(spec.name.trim_prefix("terrain-"))] in ["rock","wall","forest"]:disposition="replace"
		dispositions.append(disposition)
		if disposition=="keep" and spec.has("mesh"):used_meshes[int(spec.mesh)]=true
	var meshes: Array = []
	for spec in fixture.meshes:
		if not used_meshes.has(meshes.size()):meshes.append(null);continue
		var mesh = ArrayMesh.new()
		for part in spec.parts:
			var arrays: Array = []; arrays.resize(Mesh.ARRAY_MAX)
			var vertices = PackedVector3Array(); var normals = PackedVector3Array(); var uv = PackedVector2Array()
			for i in range(0,part.positions.size(),3): vertices.append(Vector3(part.positions[i],part.positions[i+1],part.positions[i+2]))
			for i in range(0,part.normals.size(),3): normals.append(Vector3(part.normals[i],part.normals[i+1],part.normals[i+2]))
			for i in range(0,part.uv.size(),2): uv.append(Vector2(part.uv[i],part.uv[i+1]))
			arrays[Mesh.ARRAY_VERTEX]=vertices
			if not normals.is_empty(): arrays[Mesh.ARRAY_NORMAL]=normals
			if not uv.is_empty(): arrays[Mesh.ARRAY_TEX_UV]=uv
			var indices = PackedInt32Array()
			for i in range(0,part.indices.size(),3): indices.append_array([int(part.indices[i]),int(part.indices[i+2]),int(part.indices[i+1])])
			arrays[Mesh.ARRAY_INDEX]=indices
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		meshes.append(mesh)
	var nodes: Array = []
	for spec in fixture.nodes:
		var disposition=dispositions[nodes.size()]
		if disposition=="skip":nodes.append(null);continue
		var node: Node3D
		if disposition=="replace":
			var index=int(spec.name.trim_prefix("terrain-"))
			match original_terrain[index]:
				"rock":node=models.rock(index)
				"wall":node=models.masonry(index)
				"forest":node=models.tree(index)
		elif spec.has("mesh"):
			var instance = MeshInstance3D.new()
			instance.mesh=meshes[int(spec.mesh)]
			for i in instance.mesh.get_surface_count():
				instance.set_surface_override_material(i,material(spec.materials[int(fixture.meshes[int(spec.mesh)].parts[i].material)]))
			node=instance
		else: node=Node3D.new()
		if int(spec.parent)<0: parent.add_child(node)
		else: nodes[int(spec.parent)].add_child(node)
		var m=spec.transform
		node.transform=Transform3D(Basis(Vector3(m[0],m[1],m[2]),Vector3(m[4],m[5],m[6]),Vector3(m[8],m[9],m[10])),Vector3(m[12],m[13],m[14]))
		node.name=spec.name if not spec.name.is_empty() else "Part"
		if spec.name.begins_with("terrain-"):
			props[int(spec.name.trim_prefix("terrain-"))]=node; node.hide()
		nodes.append(node)
	return true

func make_tank(player: int, tank_class: String) -> Node3D:
	return models.tank(player,tank_class)

func box(size: Vector3, color: Color) -> MeshInstance3D:
	var node=MeshInstance3D.new();var mesh=BoxMesh.new();mesh.size=size;node.mesh=mesh
	node.material_override=material({"color":[color.r,color.g,color.b,1]})
	return node

func cylinder(radius: float, height: float, color: Color) -> MeshInstance3D:
	var node=MeshInstance3D.new();var mesh=CylinderMesh.new()
	mesh.top_radius=radius;mesh.bottom_radius=radius;mesh.height=height;mesh.radial_segments=20
	node.mesh=mesh;node.material_override=material({"color":[color.r,color.g,color.b,1]})
	return node

func pillbox() -> Node3D:
	var root=Node3D.new()
	for kind in ["pillbox","pillbox_damaged"]:
		var model=(load("res://assets/models/%s.scn"%kind) as PackedScene).instantiate()
		model.name="intact" if kind=="pillbox" else "damaged";root.add_child(model);models.apply_materials(model,1)
	var marker=ring(0.71,Color(0.8,0.7,0.4));marker.name="ownership";marker.position.y=0.035;root.add_child(marker)
	return root

func ring(radius: float, color: Color) -> MeshInstance3D:
	var node=MeshInstance3D.new();var mesh=TorusMesh.new()
	mesh.inner_radius=max(0.05,radius-0.04);mesh.outer_radius=radius+0.04
	mesh.rings=64;mesh.ring_segments=6;node.mesh=mesh
	node.material_override=material({"color":[color.r,color.g,color.b,1]})
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func create_vegetation_mask():
	var vegetation=Image.create(64,64,false,Image.FORMAT_R8)
	for i in original_terrain.size():
		vegetation.set_pixel(i%64,i/64,Color.WHITE if original_terrain[i] in ["groundC","forest","mud"] else Color.BLACK)
	vegetation_mask=ImageTexture.create_from_image(vegetation)

	var blend=Image.create(64,64,false,Image.FORMAT_RGBA8)
	for i in original_terrain.size():
		var cell=original_terrain[i];var wet=0.55 if cell=="mud" else 0.0
		var x=i%64;var y=i/64
		for dy in range(-2,3):
			for dx in range(-2,3):
				var nx=x+dx;var ny=y+dy
				if nx>=0 and nx<64 and ny>=0 and ny<64 and original_terrain[ny*64+nx]=="water":wet=maxf(wet,1.0-Vector2(dx,dy).length()/3.0)
		blend.set_pixel(x,y,Color(1.0 if cell in ["road","bridge"] else 0.0,1.0 if cell in ["groundC","forest"] else (0.4 if cell=="groundA" else 0.0),wet,1))
	terrain_mask=ImageTexture.create_from_image(blend)
