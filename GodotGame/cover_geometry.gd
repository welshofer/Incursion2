extends "res://cliff_geometry.gd"
# Reuse chunk invalidation and cell visibility proxies, never simulation collision.
# Each authored cell keeps the original 0.30m cover height and nearly full footprint.
func configure(owner, terrain_cells: Dictionary):
	cells=terrain_cells
	top_material=ShaderMaterial.new();top_material.shader=preload("res://cover.gdshader")
	top_material.set_shader_parameter("fog_mask",owner.fog_texture)

static func classify_cover(terrain: Array) -> Dictionary:
	var result={}
	for i in terrain.size():
		if terrain[i]=="barricade":result[i]=true
	return result

func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color):
	tool.set_color(color)
	triangle(tool,a,b,c);triangle(tool,a,c,d)

func build_mesh(chunk: Vector2i) -> ArrayMesh:
	var tool=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count=0
	for y in range(chunk.y*CHUNK,(chunk.y+1)*CHUNK):
		for x in range(chunk.x*CHUNK,(chunk.x+1)*CHUNK):
			var index=y*64+x
			if not proxies.has(index) or not proxies[index].visible:continue
			count+=1
			var left=has_cell(x-1,y);var right=has_cell(x+1,y)
			var north=has_cell(x,y-1);var south=has_cell(x,y+1)
			var x0=x+(0.0 if left else 0.025);var x1=x+1-(0.0 if right else 0.025)
			var z0=-y-(0.0 if north else 0.075);var z1=-y-1+(0.0 if south else 0.075)
			var base=[Vector3(x0,0.015,z0),Vector3(x1,0.015,z0),Vector3(x1,0.015,z1),Vector3(x0,0.015,z1)]
			var shoulder=[];var cap=[]
			# Joined ends stay flush. Only exposed edges get the heavy cast bevel.
			var offsets=[Vector3(0 if left else 0.065,0,-0.065 if not north else 0),Vector3(0 if right else -0.065,0,-0.065 if not north else 0),Vector3(0 if right else -0.065,0,0.065 if not south else 0),Vector3(0 if left else 0.065,0,0.065 if not south else 0)]
			for j in 4:
				shoulder.append(base[j]+Vector3(0,0.21,0))
				cap.append(base[j]+offsets[j]+Vector3(0,0.285,0))
			var tone=Color(0.40,0.385,0.33)*(1.0+0.045*((x+y)%3-1))
			quad(tool,cap[0],cap[3],cap[2],cap[1],tone*1.12)
			var joined=[north,right,south,left]
			for j in 4:
				if joined[j]:continue
				var k=(j+1)%4
				quad(tool,base[j],shoulder[j],shoulder[k],base[k],tone*0.75)
				quad(tool,shoulder[j],cap[j],cap[k],shoulder[k],tone)
			# Recess-coloured expansion joints are broad, stable geometry, not noisy texels.
			# Keep them on the top; the structural base is continuous at every cell seam.
			if left:
				quad(tool,Vector3(x+0.009,0.3005,cap[0].z),Vector3(x+0.009,0.3005,cap[3].z),Vector3(x+0.029,0.3005,cap[3].z),Vector3(x+0.029,0.3005,cap[0].z),tone*0.48)
			if north:
				quad(tool,Vector3(cap[0].x,0.3005,-y-0.009),Vector3(cap[0].x,0.3005,-y-0.029),Vector3(cap[1].x,0.3005,-y-0.029),Vector3(cap[1].x,0.3005,-y-0.009),tone*0.48)
			# Two sparse, cast-in repair patches give limited variation without clutter.
			if (x+y)%3==0:
				quad(tool,Vector3(x+0.20,0.301,-y-0.27),Vector3(x+0.24,0.301,-y-0.43),Vector3(x+0.52,0.301,-y-0.46),Vector3(x+0.47,0.301,-y-0.30),tone*0.91)
	var mesh=ArrayMesh.new()
	if count>0:tool.commit(mesh);mesh.surface_set_material(0,top_material)
	mesh.set_meta("cover_cells",count)
	return mesh
