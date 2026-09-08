extends RefCounted
# Shared meshes/materials keep repeated scenery eligible for Forward+ instancing.
var palette: WeakRef
var meshes: Dictionary={}
var tank_surface_meshes: Dictionary={}
const STEEL=Color(0.30,0.33,0.34)
const RUBBER=Color(0.07,0.08,0.075)
const STONE=Color(1.15,1.12,1.02)
const IVORY=Color(0.83,0.80,0.65)

func _init(owner):palette=weakref(owner)

func part(mesh: Mesh, color: Color, kind: int=3, metal: float=0.0) -> MeshInstance3D:
	var node=MeshInstance3D.new();node.mesh=mesh
	node.material_override=palette.get_ref().material({"color":[color.r,color.g,color.b,1],"surface_kind":kind,"metallic":metal,"roughness":0.72})
	return node

func triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3):
	tool.set_normal((c-a).cross(b-a).normalized())
	for vertex in [a,b,c]:tool.add_vertex(vertex)

func armor(size: Vector3, bevel: float=0.04, variant: int=-1) -> ArrayMesh:
	var key="armor%s/%s/%d"%[size,bevel,variant]
	if meshes.has(key):return meshes[key]
	var tool=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings=[];var half=size*0.5;var edge=minf(bevel,minf(half.x,minf(half.y,half.z))*0.8)
	for level in 4:
		var inset=edge if level in [0,3] else 0.0
		var x=half.x-inset;var z=half.z-inset;var cut=minf(x,z)*0.27
		var y=[-half.y,-half.y+edge,half.y-edge,half.y][level]
		var ring=[]
		var outline=[Vector2(-x+cut,-z),Vector2(x-cut,-z),Vector2(x,-z+cut),Vector2(x,z-cut),Vector2(x-cut,z),Vector2(-x+cut,z),Vector2(-x,z-cut),Vector2(-x,-z+cut)]
		for i in 8:
			var p=outline[i]
			var wobble=1.0 if variant<0 else 0.80+0.19*sin(i*3.9+variant*5.3+level*1.7)
			ring.append(Vector3(p.x*wobble,y+(0.0 if variant<0 else sin(i*4.1+variant)*size.y*0.14),p.y*wobble))
		rings.append(ring)
	for i in 8:
		var j=(i+1)%8
		triangle(tool,Vector3(0,half.y,0),rings[3][i],rings[3][j])
		triangle(tool,Vector3(0,-half.y,0),rings[0][j],rings[0][i])
		for level in 3:
			triangle(tool,rings[level][i],rings[level][j],rings[level+1][j])
			triangle(tool,rings[level][i],rings[level+1][j],rings[level+1][i])
	var mesh=tool.commit();meshes[key]=mesh;return mesh

func block(parent: Node3D, size: Vector3, position: Vector3, color: Color, kind: int=3, bevel: float=0.035) -> MeshInstance3D:
	var node=part(armor(size,bevel),color,kind,0.25 if kind==3 else 0.0)
	node.position=position;parent.add_child(node);return node

func round_part(parent: Node3D, radius: float, height: float, position: Vector3, color: Color, kind: int=3) -> MeshInstance3D:
	var key="round%f/%f"%[radius,height]
	if not meshes.has(key):
		var mesh=CylinderMesh.new();mesh.top_radius=radius;mesh.bottom_radius=radius;mesh.height=height;mesh.radial_segments=16;meshes[key]=mesh
	var node=part(meshes[key],color,kind,0.4 if kind==3 else 0);node.position=position;parent.add_child(node);return node

func authored_tank(player: int, tank_class: String) -> Node3D:
	var root=Node3D.new();var hull=Node3D.new();hull.name="hull";root.add_child(hull)
	var turret=Node3D.new();turret.name="turret";root.add_child(turret)
	var color=[Color(0.28,0.49,0.90),Color(0.80,0.23,0.13),Color(0.40,0.59,0.17),Color(0.95,0.64,0.15)][(player-1)%4]
	var shade=color*0.65
	var width=0.9 if tank_class=="light" else (1.15 if tank_class=="heavy" else 1.0)
	hull.scale=Vector3(width,1,width);turret.scale=hull.scale
	block(hull,Vector3(0.87,0.23,1.28),Vector3(0,0.27,0),STEEL)
	if tank_class=="light":
		var wedge=block(hull,Vector3(0.79,0.16,1.25),Vector3(0,0.40,-0.025),color,3,0.065);wedge.rotation.x=-0.06
	elif tank_class=="heavy":
		block(hull,Vector3(0.95,0.28,1.30),Vector3(0,0.44,-0.015),shade,3,0.08)
		for side in [-1,1]:block(hull,Vector3(0.21,0.13,0.65),Vector3(side*0.39,0.56,-0.16),color,3,0.045)
	else:
		block(hull,Vector3(0.85,0.24,1.16),Vector3(0,0.44,-0.015),color,3,0.10)
	var front=block(hull,Vector3(0.82,0.13,0.43),Vector3(0,0.39,-0.58),shade,3,0.055);front.rotation.x=-0.28
	for side in [-1,1]:
		block(hull,Vector3(0.24,0.32,1.41),Vector3(side*0.5,0.22,0),RUBBER,-1,0.065)
		for wheel in 6:
			var z=wheel*0.215-0.54
			var tire=round_part(hull,0.13,0.24,Vector3(side*0.51,0.23,z),STEEL);tire.rotation.z=PI/2
			var hub=round_part(hull,0.068,0.025,Vector3(side*0.642,0.23,z),shade);hub.rotation.z=PI/2
		for tread in 26:
			var shoe=block(hull,Vector3(0.27,0.045,0.075),Vector3.ZERO,STEEL,3,0.005)
			shoe.name="shoe_%d"%(tread+(26 if side>0 else 0))
		block(hull,Vector3(0.26,0.075,1.39),Vector3(side*0.5,0.49,0),shade,3,0.02)
		for plate in 4:
			block(hull,Vector3(0.055,0.18,0.265),Vector3(side*0.637,0.40,plate*0.30-0.44),color,3,0.018)
			block(hull,Vector3(0.022,0.03,0.075),Vector3(side*0.671,0.44,plate*0.30-0.44),STEEL,3,0.004)
		block(hull,Vector3(0.055,0.008,0.28),Vector3(side*0.29,0.566,-0.34),IVORY,-1,0.002)
		block(hull,Vector3(0.085,0.07,0.08),Vector3(side*0.34,0.41,-0.73),STEEL)
		block(hull,Vector3(0.058,0.04,0.01),Vector3(side*0.34,0.415,-0.774),IVORY,-1,0.004)
		# Rear stowage and towing eyes break up the toy-like single-color hull.
		block(hull,Vector3(0.23,0.13,0.24),Vector3(side*0.29,0.57,0.49),Color(0.49,0.48,0.34),3,0.018)
	for i in 7:block(hull,Vector3(0.37,0.014,0.022),Vector3(0,0.567,0.22+i*0.044),RUBBER,-1,0.003)
	round_part(turret,0.32,0.08,Vector3(0,0.575,0),STEEL)
	if tank_class=="light":
		# Scout: narrow remote turret, long forward wedge, exposed running gear.
		block(turret,Vector3(0.40,0.20,0.82),Vector3(0,0.68,-0.05),color,3,0.065)
		block(turret,Vector3(0.31,0.12,0.34),Vector3(0,0.69,0.38),shade,3,0.04)
		block(turret,Vector3(0.18,0.13,0.16),Vector3(0.21,0.82,0.13),STEEL)
	elif tank_class=="heavy":
		# Juggernaut: broad faceted cheeks, deep bustle and layered reactive armor.
		block(turret,Vector3(0.88,0.29,0.86),Vector3(0,0.75,0.07),shade,3,0.08)
		block(turret,Vector3(0.78,0.22,0.39),Vector3(0,0.73,0.54),color,3,0.035)
		for side in [-1,1]:
			var cheek=block(turret,Vector3(0.30,0.24,0.57),Vector3(side*0.33,0.74,-0.24),color,3,0.065);cheek.rotation.y=side*-0.30
			for plate in 3:
				block(turret,Vector3(0.14,0.085,0.15),Vector3(side*0.33,0.89,-0.34+plate*0.18),shade,3,0.015)
			block(hull,Vector3(0.08,0.27,1.30),Vector3(side*0.665,0.36,0),shade,3,0.025)
	else:
		# Vanguard: angular manned turret and balanced forward cheeks/bustle.
		block(turret,Vector3(0.70,0.25,0.68),Vector3(0,0.71,-0.015),color,3,0.095)
		block(turret,Vector3(0.50,0.15,0.32),Vector3(0,0.705,0.40),shade,3,0.045)
		for side in [-1,1]:
			var cheek=block(turret,Vector3(0.19,0.19,0.46),Vector3(side*0.29,0.70,-0.16),shade,3,0.045);cheek.rotation.y=side*-0.20
	for side in [-1,1]:block(turret,Vector3(0.065,0.008,0.20),Vector3(side*0.16,0.91 if tank_class=="heavy" else 0.838,-0.13),IVORY,-1,0.003)
	round_part(turret,0.14,0.035,Vector3(-0.105,0.855,0.10),STEEL)
	round_part(turret,0.113,0.025,Vector3(-0.105,0.883,0.10),shade)
	block(turret,Vector3(0.065,0.025,0.018),Vector3(-0.105,0.906,0.10),STEEL,3,0.004)
	block(turret,Vector3(0.10,0.065,0.12),Vector3(0.17,0.86,-0.12),STEEL)
	block(turret,Vector3(0.075,0.026,0.009),Vector3(0.17,0.872,-0.184),Color(0.22,0.43,0.40),-1,0.002)
	var recoil=Node3D.new();recoil.name="recoil";turret.add_child(recoil)
	for spec in [[0.105,0.24,-0.39],[0.056,0.87,-0.85],[0.085,0.16,-1.27],[0.071,0.055,-0.78]]:
		var barrel=round_part(recoil,spec[0],spec[1],Vector3(0,0.72,spec[2]),STEEL);barrel.rotation.x=PI/2
	var bore=round_part(recoil,0.055,0.008,Vector3(0,0.72,-1.353),RUBBER,-1);bore.rotation.x=PI/2
	block(turret,Vector3(0.012,0.42,0.012),Vector3(0.22,1.04,0.22),STEEL,-1,0.002)
	apply_authored_armor(root,0 if tank_class!="medium" else 3)
	return root

# Bake face-local panel coordinates before static mesh batching. The same armor
# mesh can be reused on both sides without world-space seams sliding during recoil.
func tank_surface_mesh(source: Mesh) -> ArrayMesh:
	var key=source.get_instance_id()
	if tank_surface_meshes.has(key):return tank_surface_meshes[key]
	var mesh=ArrayMesh.new()
	var bounds=source.get_aabb()
	var size=bounds.size.max(Vector3.ONE*0.001)
	for surface_index in source.get_surface_count():
		var arrays=source.surface_get_arrays(surface_index).duplicate(true)
		var uv=PackedVector2Array()
		for i in arrays[Mesh.ARRAY_VERTEX].size():
			var p=(arrays[Mesh.ARRAY_VERTEX][i]-bounds.position)/size
			var n=arrays[Mesh.ARRAY_NORMAL][i].abs()
			if n.y>=n.x and n.y>=n.z:uv.append(Vector2(p.x,p.z))
			elif n.x>=n.z:uv.append(Vector2(p.z,p.y))
			else:uv.append(Vector2(p.x,p.y))
		arrays[Mesh.ARRAY_TEX_UV]=uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	tank_surface_meshes[key]=mesh
	return mesh

func apply_authored_armor(node: Node, paint_variant: int):
	if node is MeshInstance3D:
		var spec=node.material_override.get_meta("material_spec").duplicate(true)
		var c=spec.color
		var color=Color(c[0],c[1],c[2],c[3])
		# Keep ivory identification stripes, lamps and optics as flat clean accents.
		if int(spec.surface_kind)==3 or color.is_equal_approx(RUBBER):
			spec.surface_kind=5
			spec.armor_variant=2 if color.is_equal_approx(RUBBER) else (1 if color.is_equal_approx(STEEL) else paint_variant)
			# Preserve the existing material groups: the baker keeps indexed
			# cylinders separate from non-indexed plate meshes.
			spec.metallic=float(spec.metallic)*(0.72 if spec.armor_variant in [0,3] else 1.0)
			node.mesh=tank_surface_mesh(node.mesh)
			node.material_override=palette.get_ref().material(spec)
	for child in node.get_children():
		apply_authored_armor(child,3-paint_variant if child.name=="turret" else paint_variant)

func rock(seed: int) -> Node3D:
	var root=Node3D.new()
	for i in 3:
		var node=part(armor(Vector3(0.80,0.65,0.73),0.20,(seed+i)%4),STONE,2)
		node.position=Vector3(sin(seed+i*3.1)*0.22,0.25-i*0.04,cos(seed+i*2.7)*0.22)
		node.rotation.y=seed+i*2.4;node.scale=Vector3.ONE*(1.0-i*0.19);root.add_child(node)
	return root

func masonry(seed: int) -> Node3D:
	var root=Node3D.new()
	for row in 3:
		for i in 3:
			var stone=part(armor(Vector3(0.315,0.215,0.96),0.035,(seed+i+row)%4),STONE*(0.87+0.055*((seed+i+row)%4)),2)
			stone.position=Vector3(i*0.325-0.325,0.115+row*0.218,0);root.add_child(stone)
	return root

func crown(variant: int) -> ArrayMesh:
	var key="leaves%d"%variant
	if meshes.has(key):return meshes[key]
	var tool=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng=RandomNumberGenerator.new();rng.seed=619+variant
	for i in 180:
		var azimuth=rng.randf()*TAU;var vertical=rng.randf_range(-0.8,1)
		var spread=sqrt(1-vertical*vertical)*rng.randf_range(0.45,1)
		var center=Vector3(cos(azimuth)*spread,vertical*0.58,sin(azimuth)*spread)
		var axis=Vector3(cos(azimuth+0.8),rng.randf_range(-0.6,0.6),sin(azimuth+0.8)).normalized()*rng.randf_range(0.12,0.22)
		var cross_axis=Vector3(-axis.z,0.06,axis.x)*0.55
		var a=center-axis;var b=center+cross_axis;var c=center+axis;var d=center-cross_axis
		for vertices in [[a,b,c],[a,c,d],[c,b,a],[d,c,a]]:triangle(tool,vertices[0],vertices[1],vertices[2])
	var mesh=tool.commit();meshes[key]=mesh;return mesh

func tree(seed: int) -> Node3D:
	var root=Node3D.new()
	var trunk=round_part(root,0.065,1.18,Vector3(0,0.59,0),Color(0.32,0.24,0.16),2)
	trunk.rotation.z=sin(seed)*0.09
	for i in 3:
		var leaves=part(crown((seed+i)%3),Color(0.46+0.05*i,0.60+0.055*i,0.21),1)
		leaves.position=Vector3(sin(seed+i*2.4)*0.22,0.94+i*0.20,cos(seed+i*2.4)*0.22)
		leaves.scale=Vector3.ONE*(0.53-i*0.055);leaves.rotation.y=seed*0.71+i;root.add_child(leaves)
	return root

func pickup(kind: String) -> Node3D:
	var colors={"health":Color(0.25,0.65,0.27),"ammo":Color(0.92,0.61,0.15),"shield":Color(0.12,0.64,0.76),"speed":Color(0.18,0.39,0.86),"attackBoost":Color(0.88,0.24,0.12),"nuke":Color(0.58,0.26,0.75)}
	var root=Node3D.new();var color=colors.get(kind,IVORY)
	block(root,Vector3(0.69,0.24,0.61),Vector3(0,0.16,0),STEEL,3,0.045)
	block(root,Vector3(0.63,0.055,0.55),Vector3(0,0.303,0),color,3,0.025)
	for side in [-1,1]:
		block(root,Vector3(0.025,0.16,0.44),Vector3(side*0.351,0.20,0),color,3,0.008)
		block(root,Vector3(0.09,0.10,0.025),Vector3(side*0.23,0.23,-0.32),IVORY,3,0.008)
	match kind:
		"health":
			block(root,Vector3(0.10,0.014,0.35),Vector3(0,0.341,0),IVORY,-1,0.008)
			block(root,Vector3(0.35,0.014,0.10),Vector3(0,0.341,0),IVORY,-1,0.008)
		"ammo":
			for x in [-0.15,0.0,0.15]:
				var shell=round_part(root,0.04,0.30,Vector3(x,0.37,0),IVORY);shell.rotation.x=PI/2
		"shield":
			var shield=block(root,Vector3(0.30,0.018,0.32),Vector3(0,0.341,0),IVORY,-1,0.008);shield.rotation.y=PI/4
			block(root,Vector3(0.10,0.02,0.15),Vector3(0,0.36,-0.045),color,-1,0.008)
		"speed":
			for z in [-0.11,0.11]:
				for side in [-1,1]:
					var stripe=block(root,Vector3(0.07,0.018,0.22),Vector3(side*0.07,0.345,z),IVORY,-1,0.005);stripe.rotation.y=side*-0.65
		"attackBoost":
			round_part(root,0.115,0.015,Vector3(0,0.345,0),IVORY,-1)
			round_part(root,0.07,0.018,Vector3(0,0.357,0),color,-1)
			block(root,Vector3(0.035,0.025,0.36),Vector3(0,0.366,0),IVORY,-1,0.004)
			block(root,Vector3(0.36,0.025,0.035),Vector3(0,0.366,0),IVORY,-1,0.004)
		"nuke":
			round_part(root,0.04,0.015,Vector3(0,0.345,0),IVORY,-1)
			for i in 3:
				var a=i*TAU/3;var blade=block(root,Vector3(0.14,0.015,0.15),Vector3(sin(a)*0.13,0.345,cos(a)*0.13),IVORY,-1,0.006);blade.rotation.y=a
	return root

func tank(player: int, tank_class: String) -> Node3D:
	var scene=load("res://assets/models/%s.scn"%tank_class) as PackedScene
	var root=scene.instantiate()
	apply_materials(root,player)
	return root

func apply_materials(node: Node, player: int):
	if node is MeshInstance3D:
		for i in node.mesh.get_surface_count():
			var source=node.material_override
			if source==null:source=node.get_surface_override_material(i)
			if source==null:source=node.mesh.surface_get_material(i)
			if source!=null and source.has_meta("material_spec"):
				var spec=source.get_meta("material_spec").duplicate(true)
				var c=spec.color
				var factor=float(c[0])/0.28
				if abs(float(c[1])-0.49*factor)<0.002 and abs(float(c[2])-0.90*factor)<0.002:
					var team=[Color(0.28,0.49,0.90),Color(0.80,0.23,0.13),Color(0.40,0.59,0.17),Color(0.95,0.64,0.15)][(player-1)%4]*factor
					spec.color=[team.r,team.g,team.b,1]
				if node.material_override!=null:node.material_override=palette.get_ref().material(spec)
				else:node.set_surface_override_material(i,palette.get_ref().material(spec))
	for child in node.get_children():apply_materials(child,player)

func authored_pillbox(damaged: bool=false) -> Node3D:
	var root=Node3D.new();var base=Node3D.new();base.name="foundation";root.add_child(base)
	var turret=Node3D.new();turret.name="turret";root.add_child(turret)
	block(base,Vector3(1.24,0.18,1.24),Vector3(0,0.10,0),STONE*0.85,2,0.07)
	block(base,Vector3(1.10,0.44,1.06),Vector3(0,0.38,0),STONE,2,0.10)
	for side in [-1,1]:
		block(base,Vector3(0.16,0.55,0.38),Vector3(side*0.47,0.31,0.35),STONE*0.88,2,0.03)
		block(base,Vector3(0.012,0.075,0.38),Vector3(side*0.556,0.44,-0.12),RUBBER,-1,0.003)
		for bolt in [-1,1]:round_part(base,0.035,0.025,Vector3(side*0.45,0.64,bolt*0.4),STEEL)
	block(base,Vector3(1.22,0.13,1.18),Vector3(0,0.63,0),STONE*0.8,2,0.035)
	block(base,Vector3(0.39,0.35,0.02),Vector3(0,0.31,0.544),STEEL,3,0.02)
	if damaged:
		for i in 7:
			var debris=block(base,Vector3(0.27,0.19,0.26),Vector3(sin(i*2.3)*0.49,0.79,cos(i*2.3)*0.41),STONE*0.5,2,0.045);debris.rotation=Vector3(i*0.4,i*1.6,0.3)
	else:
		round_part(turret,0.38,0.12,Vector3(0,0.76,0),STEEL)
		block(turret,Vector3(0.61,0.24,0.62),Vector3(0,0.89,0),Color(0.3,0.34,0.27),3,0.065)
		var barrel=round_part(turret,0.064,0.84,Vector3(0,0.89,-0.61),STEEL);barrel.rotation.x=PI/2
		var bore=round_part(turret,0.049,0.008,Vector3(0,0.89,-1.034),RUBBER,-1);bore.rotation.x=PI/2
	return root
