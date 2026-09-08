extends Node3D
# Cell proxies preserve the existing terrain/fog invalidation contract. Geometry is
# submitted per 16x16 chunk, and rebuilt once after a batch of visibility changes.
const CHUNK=16
var cells: Dictionary={}
var proxies: Dictionary={}
var chunks: Dictionary={}
var dirty: Dictionary={}
var scheduled=false
var top_material: Material
var side_material: Material

static func classify(terrain: Array) -> Dictionary:
	var result={};var visited={}
	for index in terrain.size():
		if terrain[index]!="rock" or visited.has(index):continue
		var region=[index];visited[index]=true;var cursor=0
		while cursor<region.size():
			var i: int=region[cursor];cursor+=1
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var p=Vector2i(i%64,i/64)+d
				if p.x<0 or p.x>=64 or p.y<0 or p.y>=64:continue
				var n=p.y*64+p.x
				if terrain[n]=="rock" and not visited.has(n):visited[n]=true;region.append(n)
		# Small isolated outcrops retain the authored boulder accents.
		if region.size()>=3:
			for i in region:result[i]=true
	return result

func configure(owner, cliff_cells: Dictionary):
	cells=cliff_cells
	top_material=stone_material(owner.fog_texture,true)
	side_material=stone_material(owner.fog_texture,false)

func stone_material(fog: Texture2D, top: bool) -> ShaderMaterial:
	var material=ShaderMaterial.new();material.shader=preload("res://cliff.gdshader")
	material.set_shader_parameter("fog_mask",fog)
	material.set_shader_parameter("top_surface",top)
	return material

func register(index: int, proxy: Node3D):
	proxies[index]=proxy
	proxy.visibility_changed.connect(invalidate.bind(index))

func invalidate(index: int):
	dirty[Vector2i((index%64)/CHUNK,(index/64)/CHUNK)]=true
	if not scheduled:scheduled=true;call_deferred("flush")

func has_cell(x: int, y: int) -> bool:
	return x>=0 and x<64 and y>=0 and y<64 and cells.has(y*64+x)

func summit(x: int, y: int) -> Vector3:
	# Shared world-space vertices remain identical across chunk seams. A shallow
	# inward bevel never extends rock into a road, bridge or passable cell.
	var inward=Vector2.ZERO;var count=0
	for dy in [-1,0]:
		for dx in [-1,0]:
			if has_cell(x+dx,y+dy):inward+=Vector2(dx+0.5,dy+0.5);count+=1
	if count>=3:inward=Vector2.ZERO
	inward=inward.normalized()*(0.12+0.12*(0.5+0.5*sin(x*1.73+y*0.97)))
	return Vector3(x+inward.x,1.65+0.30*sin(x*0.43+y*0.21)+0.12*cos(y*0.71-x*0.17),-y-inward.y)

static func triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3):
	tool.set_normal((c-a).cross(b-a).normalized())
	for v in [a,b,c]:tool.add_vertex(v)

func build_mesh(chunk: Vector2i) -> ArrayMesh:
	var top=SurfaceTool.new();top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side=SurfaceTool.new();side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tops=0;var sides=0
	for y in range(chunk.y*CHUNK,(chunk.y+1)*CHUNK):
		for x in range(chunk.x*CHUNK,(chunk.x+1)*CHUNK):
			var index=y*64+x
			if not proxies.has(index) or not proxies[index].visible:continue
			var corners=[Vector2i(x,y),Vector2i(x+1,y),Vector2i(x+1,y+1),Vector2i(x,y+1)]
			var p=[]
			for corner in corners:p.append(summit(corner.x,corner.y))
			triangle(top,p[0],p[2],p[1]);triangle(top,p[0],p[3],p[2]);tops+=1
			var neighbors=[Vector2i(x,y-1),Vector2i(x+1,y),Vector2i(x,y+1),Vector2i(x-1,y)]
			for edge in 4:
				if has_cell(neighbors[edge].x,neighbors[edge].y):continue
				var next=(edge+1)%4
				var a=Vector3(corners[edge].x,0.015,-corners[edge].y)
				var b=Vector3(corners[next].x,0.015,-corners[next].y)
				# Broad foot, fractured middle face, lighter cap: continuous strata.
				var middle_a=a.lerp(p[edge],0.15);middle_a.y=p[edge].y*0.48
				var middle_b=b.lerp(p[next],0.15);middle_b.y=p[next].y*0.48
				var rings=[[a,b],[middle_a,middle_b],[p[edge],p[next]]]
				for level in 2:
					triangle(side,rings[level][0],rings[level+1][1],rings[level][1])
					triangle(side,rings[level][0],rings[level+1][0],rings[level+1][1])
					sides+=2
	var mesh=ArrayMesh.new()
	if tops>0:top.commit(mesh);mesh.surface_set_material(0,top_material)
	if sides>0:side.commit(mesh);mesh.surface_set_material(mesh.get_surface_count()-1,side_material)
	mesh.set_meta("top_cells",tops);mesh.set_meta("side_triangles",sides)
	return mesh

func flush():
	scheduled=false
	for chunk in dirty:
		if not chunks.has(chunk):
			var node=MeshInstance3D.new();node.name="cliff-%d-%d"%[chunk.x,chunk.y]
			# Unseen authored relief must not cast shadows across fog boundaries.
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node);chunks[chunk]=node
		var mesh=build_mesh(chunk)
		chunks[chunk].mesh=mesh if mesh.get_surface_count()>0 else null
	dirty.clear()
