extends SceneTree
var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var helper=preload("res://cover_geometry.gd")
	var terrain=[];terrain.resize(4096);terrain.fill("road")
	for i in [1295,1296,1297,63,64]:terrain[i]="barricade"
	var cover=helper.new();root.add_child(cover);cover.cells=helper.classify_cover(terrain)
	check(not cover.has_cell(64,0),"Adjacency wrapped a map row")
	for index in cover.cells:
		var proxy=Node3D.new();cover.add_child(proxy);cover.register(index,proxy)
	var seam=[]
	for chunk in [Vector2i(0,1),Vector2i(1,1)]:
		var mesh=cover.build_mesh(chunk);var points=[]
		check(mesh.get_surface_count()==1,"Cover is not batched to one surface")
		for v in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			check(v.x>=15 and v.x<=18 and v.z>=-21 and v.z<=-20 and v.y>=0 and v.y<=0.302,"Cover escaped collision cell or height envelope")
			if is_equal_approx(v.x,16) and not points.has(v):points.append(v)
		seam.append(points)
	for point in seam[0]:check(seam[1].has(point),"Connected cover has a chunk-boundary crack")
	check(seam[0].size()>=4,"Connected edge missing")
	var isolated=cover.build_mesh(Vector2i(3,0)).surface_get_arrays(0)
	for j in isolated[Mesh.ARRAY_VERTEX].size():
		var normal=isolated[Mesh.ARRAY_NORMAL][j];var vertex=isolated[Mesh.ARRAY_VERTEX][j]
		if abs(normal.y)<0.99:check(normal.dot(Vector3(vertex.x-63.5,0,vertex.z+0.5))>0,"Concrete side or bevel faces inward")
	cover.free()
	var world=Node3D.new();root.add_child(world)
	var assets=preload("res://scene_assets.gd").new()
	var fog=Image.create(64,64,false,Image.FORMAT_R8);fog.fill(Color.BLACK)
	check(assets.load_world(world,ImageTexture.create_from_image(fog),"canyon_pass"),"Map failed")
	cover=world.get_node("cover")
	await process_frame
	for node in cover.chunks.values():check(node.mesh==null,"Hidden cover leaked")
	for index in cover.cells:assets.props[index].show()
	await process_frame
	var count=0
	for node in cover.chunks.values():
		if node.mesh!=null:count+=node.mesh.get_meta("cover_cells")
		check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Hidden shadows leaked")
	check(count==24 and cover.chunks.size()<=16,"Cover count or batching regressed")
	assets.props[cover.cells.keys()[0]].hide()
	await process_frame
	var remaining=0
	for node in cover.chunks.values():
		if node.mesh!=null:remaining+=node.mesh.get_meta("cover_cells")
	check(remaining==23,"Single-cell fog invalidation failed")
	world.free()
	print(JSON.stringify({"cover_checks_passed":failures.is_empty(),"cells":count,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
