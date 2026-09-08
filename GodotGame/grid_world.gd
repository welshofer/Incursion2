extends RefCounted
# Render exactly the same authored cells loaded by the Swift simulation.
static func load_map(owner, parent: Node3D, map_name: String) -> bool:
	if map_name not in ["canyon_pass","training_ground"]:return false
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://maps/%s.json"%map_name))
	var kinds=["groundA","groundB","groundC","road","bridge","water","rock","wall","forest","mud","barricade"]
	if not data is Dictionary or data.get("width")!=64 or data.get("height")!=64 or not data.get("terrain") is Array or data.terrain.size()!=4096:return false
	for cell in data.terrain:
		if not cell in kinds:return false
	owner.original_terrain=data.terrain
	owner.create_vegetation_mask()
	# One mesh per 16x16 chunk/material keeps terrain draw submission bounded.
	for cy in 4:
		for cx in 4:
			for wet in [false,true]:
				var tool=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES);var count=0
				for y in range(cy*16,cy*16+16):
					for x in range(cx*16,cx*16+16):
						if (data.terrain[y*64+x]=="water")!=wet:continue
						var h=-0.10 if wet else 0.0
						var a=Vector3(x,h,-y);var b=Vector3(x+1,h,-y);var c=Vector3(x+1,h,-y-1);var d=Vector3(x,h,-y-1)
						owner.models.triangle(tool,a,c,b);owner.models.triangle(tool,a,d,c);count+=1
				if count>0:
					var node=MeshInstance3D.new();node.mesh=tool.commit()
					node.material_override=owner.material({"color":[0.055,0.3,0.3,1] if wet else [1,1,1,1],"surface_kind":4 if wet else 0,"ground_texture":not wet,"metallic":0.35 if wet else 0})
					node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node)
	var cliffs=preload("res://cliff_geometry.gd").new()
	cliffs.name="cliffs";parent.add_child(cliffs)
	cliffs.configure(owner,cliffs.classify(data.terrain))
	var cover=preload("res://cover_geometry.gd").new()
	cover.name="cover";parent.add_child(cover)
	cover.configure(owner,cover.classify_cover(data.terrain))
	for i in 4096:
		var node: Node3D
		match data.terrain[i]:
			"rock":
				if cliffs.cells.has(i):
					node=Node3D.new();cliffs.register(i,node)
				else:node=owner.models.rock(i)
			"wall":node=owner.models.masonry(i)
			"forest":node=owner.models.tree(i)
			"barricade":
				node=Node3D.new();cover.register(i,node)
		if node!=null:
			node.position+=Vector3(i%64+0.5,0,-(i/64+0.5));node.name="terrain-%d"%i
			parent.add_child(node);owner.props[i]=node;node.hide()
	return true
