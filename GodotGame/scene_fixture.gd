extends RefCounted

static func numbers(value, stride_size: int, allow_empty: bool=true) -> bool:
	if not value is Array or value.size()%stride_size!=0 or (not allow_empty and value.is_empty()):return false
	for n in value:
		if not (n is float or n is int) or not is_finite(float(n)):return false
	return true

static func integer(value, low: int, high: int) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value==floor(value) and value>=low and value<=high

static func validate(f) -> String:
	if not f is Dictionary or f.get("version")!=1:return "Unsupported battlefield fixture version."
	if f.get("map_width")!=64 or f.get("map_height")!=64:return "Battlefield must be 64 by 64."
	if not f.get("terrain") is Array or f.terrain.size()!=4096:return "Battlefield terrain count is invalid."
	for tile in f.terrain:
		if not tile is String:return "Invalid terrain type."
	if not f.get("meshes") is Array or f.meshes.size()>4096:return "Invalid mesh list."
	if not f.get("nodes") is Array or f.nodes.size()>50000:return "Invalid scene node list."
	for mesh in f.meshes:
		if not mesh is Dictionary or not mesh.get("parts") is Array:return "Missing mesh parts."
		for part in mesh.parts:
			if not part is Dictionary or not numbers(part.get("positions"),3,false):return "Mesh positions must be finite triplets."
			var vertices=part.positions.size()/3
			if vertices>1000000 or not numbers(part.get("normals"),3) or not numbers(part.get("uv"),2):return "Invalid mesh vectors."
			if not part.normals.is_empty() and part.normals.size()!=part.positions.size():return "Normal count does not match positions."
			if not part.uv.is_empty() and part.uv.size()!=vertices*2:return "UV count does not match positions."
			if not numbers(part.get("indices"),3,false):return "Triangle indices must be triplets."
			for index in part.indices:
				if not integer(index,0,vertices-1):return "Triangle index is outside the vertex array."
			if not integer(part.get("material"),0,255):return "Invalid mesh material index."
	for i in f.nodes.size():
		var node=f.nodes[i]
		if not node is Dictionary or not node.get("name") is String:return "Invalid scene node."
		if node.name.begins_with("terrain-"):
			var suffix=node.name.trim_prefix("terrain-")
			if not suffix.is_valid_int() or int(suffix)<0 or int(suffix)>=4096:return "Invalid terrain placement index."
		if not integer(node.get("parent"),-1,i-1):return "A node must reference an earlier parent."
		if not numbers(node.get("transform"),16,false) or node.transform.size()!=16:return "Invalid node transform."
		if node.has("mesh"):
			if not integer(node.mesh,0,f.meshes.size()-1) or not node.get("materials") is Array:return "Invalid mesh reference."
			for part in f.meshes[int(node.mesh)].parts:
				if int(part.material)>=node.materials.size():return "Material reference is outside the material array."
			for m in node.materials:
				if not m is Dictionary or not numbers(m.get("color"),4,false) or m.color.size()!=4:return "Invalid material color."
	return ""
