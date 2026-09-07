extends RefCounted

var fog_texture: ImageTexture
var templates: Dictionary = {}
var props: Dictionary = {}
var original_terrain: Array = []
var materials: Dictionary = {}
var terrain_shader = preload("res://terrain.gdshader")
var surface_atlas=preload("res://assets/battlefield-materials-v1.png")
var vegetation_mask: ImageTexture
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
	m.set_shader_parameter("surface_atlas",surface_atlas)
	m.set_shader_parameter("vegetation_mask",vegetation_mask)
	m.set_shader_parameter("metal", spec.get("metallic",0))
	m.set_shader_parameter("rough", spec.get("roughness",0.8))
	m.set_shader_parameter("ground_surface",spec.get("ground_texture",false))
	m.set_shader_parameter("fog_mask",fog_texture)
	materials[key]=m
	return m

func load_world(parent: Node3D, fog: ImageTexture) -> bool:
	fog_texture=fog
	models=preload("res://battlefield_models.gd").new(self)
	var fixture = JSON.parse_string(FileAccess.get_file_as_string("res://assets/battlefield.json"))
	var validation=preload("res://scene_fixture.gd").validate(fixture)
	if not validation.is_empty():push_error(validation);return false
	original_terrain=fixture.terrain
	var vegetation=Image.create(64,64,false,Image.FORMAT_R8)
	for i in original_terrain.size():
		vegetation.set_pixel(i%64,i/64,Color.WHITE if original_terrain[i] in ["groundC","forest","mud"] else Color.BLACK)
	vegetation_mask=ImageTexture.create_from_image(vegetation)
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
	var base=cylinder(0.65,0.65,Color(0.42,0.40,0.32));base.position.y=0.32;root.add_child(base)
	var turret=Node3D.new();turret.name="turret";root.add_child(turret)
	var top=cylinder(0.46,0.32,Color(0.25,0.29,0.25));top.position.y=0.73;turret.add_child(top)
	var barrel=box(Vector3(0.13,0.13,0.8),Color(0.18,0.20,0.18));barrel.position=Vector3(0,0.77,-0.65);turret.add_child(barrel)
	return root

func ring(radius: float, color: Color) -> MeshInstance3D:
	var node=MeshInstance3D.new();var mesh=TorusMesh.new()
	mesh.inner_radius=max(0.05,radius-0.04);mesh.outer_radius=radius+0.04
	mesh.rings=64;mesh.ring_segments=6;node.mesh=mesh
	node.material_override=material({"color":[color.r,color.g,color.b,1]})
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
