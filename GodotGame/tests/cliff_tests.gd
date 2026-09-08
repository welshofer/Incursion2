extends SceneTree
var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var helper=preload("res://cliff_geometry.gd")
	var terrain=[];terrain.resize(4096);terrain.fill("road")
	for i in [0,1,63,64,65,127,128]:terrain[i]="rock"
	var classified=helper.classify(terrain)
	check(classified.size()==5 and not classified.has(63) and not classified.has(127),"Regions wrapped across row boundary or isolated pair lost")
	# A straight ridge straddles the chunk seam, with road on both sides.
	var synthetic=helper.new();root.add_child(synthetic)
	synthetic.cells={15+20*64:true,16+20*64:true,17+20*64:true}
	for index in synthetic.cells:
		var proxy=Node3D.new();synthetic.add_child(proxy);synthetic.register(index,proxy)
	var seam_vertices=[]
	for chunk in [Vector2i(0,1),Vector2i(1,1)]:
		var mesh=synthetic.build_mesh(chunk);var seam=[]
		for surface in mesh.get_surface_count():
			var arrays=mesh.surface_get_arrays(surface)
			for i in arrays[Mesh.ARRAY_VERTEX].size():
				var v=arrays[Mesh.ARRAY_VERTEX][i];var n=arrays[Mesh.ARRAY_NORMAL][i]
				check(v.x>=15 and v.x<=18 and v.z>=-21 and v.z<=-20,"Geometry entered a passable road")
				if surface==0 and is_equal_approx(v.x,16) and not seam.has(v):seam.append(v)
				if surface==1:
					check(n.dot(Vector3(v.x-16.5,0,v.z+20.5))>0,"Cliff face normal points inward")
		seam_vertices.append(seam)
	check(seam_vertices[0].size()==2 and seam_vertices[1].size()==2,"Chunk seam coverage missing")
	for v in seam_vertices[0]:check(seam_vertices[1].has(v),"Chunk boundary crack")
	synthetic.free()
	for map_name in ["canyon_pass","training_ground"]:
		var world=Node3D.new();root.add_child(world)
		var assets=preload("res://scene_assets.gd").new()
		var fog=Image.create(64,64,false,Image.FORMAT_R8);fog.fill(Color.BLACK)
		check(assets.load_world(world,ImageTexture.create_from_image(fog),map_name),"Map load failed")
		var cliffs=world.get_node("cliffs")
		await process_frame
		for chunk in cliffs.chunks.values():check(chunk.mesh==null,"Unrevealed cliff geometry leaked")
		for proxy in assets.props.values():proxy.show()
		await process_frame
		var count=0;var surfaces=0
		for chunk in cliffs.chunks.values():
			if chunk.mesh==null:continue
			count+=chunk.mesh.get_meta("top_cells");surfaces+=chunk.mesh.get_surface_count()
			check(chunk.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Cliffs cast fog-leaking shadows")
			for surface in chunk.mesh.get_surface_count():
				for v in chunk.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					check(v.y>=0 and v.y<2.1,"Cliff height outside envelope")
		check(count==cliffs.cells.size(),"Top coverage differs from classified rock")
		check(cliffs.chunks.size()<=16 and surfaces<=32,"Per-cell cliff draw submission regression")
		if not cliffs.cells.is_empty():
			var index=cliffs.cells.keys()[0];assets.props[index].hide()
			await process_frame
			var remaining=0
			for chunk in cliffs.chunks.values():
				if chunk.mesh!=null:remaining+=chunk.mesh.get_meta("top_cells")
			check(remaining==count-1,"Fog/terrain cell invalidation removed wrong coverage")
		print("%s: %d cliff cells, %d chunks, %d surfaces"%[map_name,count,cliffs.chunks.size(),surfaces])
		world.free()
	print(JSON.stringify({"cliff_checks_passed":failures.is_empty(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
