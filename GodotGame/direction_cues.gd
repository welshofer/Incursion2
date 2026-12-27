extends Control
# HUD-only navigation hints. Inputs contain camera orientation and a public range
# starting point, never a target tank, enemy position or private snapshot data.
var training_map=JSON.parse_string(FileAccess.get_file_as_string("res://maps/training_ground.json"))
var compass=true
var north=Vector2.UP
var east=Vector2.RIGHT
var lane=PackedVector2Array()
var show_direction=false

func update_camera(camera: Camera3D, focus: Vector3, scale_factor: Vector2, training: bool):
	var origin=camera.unproject_position(focus)
	north=(camera.unproject_position(focus+Vector3(0,0,-1))-origin).normalized()
	east=(camera.unproject_position(focus+Vector3(1,0,0))-origin).normalized()
	lane.clear()
	if training:
		var start=training_map.spawnPoints[0]
		var from=Vector3(start.x,0.08,-start.y)
		var to=from+Vector3(6,0,0) # Mark the visible firing lane, not the hidden target.
		if not camera.is_position_behind(from) and not camera.is_position_behind(to):
			lane=PackedVector2Array([camera.unproject_position(from)/scale_factor,camera.unproject_position(to)/scale_factor])
	queue_redraw()

func arrow(from: Vector2, to: Vector2, color: Color):
	draw_line(from,to,color,2,true)
	var direction=(to-from).normalized();var side=Vector2(-direction.y,direction.x)
	draw_colored_polygon(PackedVector2Array([to,to-direction*8+side*4,to-direction*8-side*4]),color)

func _draw():
	var font=ThemeDB.fallback_font
	var center=Vector2(size.x-78,78)
	for axis in [[north,"N",Color(0.83,0.91,0.94)],[east,"E",Color(1,0.8,0.35)]]:
		if not compass:break
		arrow(center,center+axis[0]*30,axis[2])
		draw_string(font,center+axis[0]*45+Vector2(-4,5),axis[1],HORIZONTAL_ALIGNMENT_LEFT,-1,14,axis[2])
	if lane.size()==2:
		var marker=lane[0].clamp(Vector2(62,112),size-Vector2(62,116))
		var ink=Color("ffcf68")
		if marker.distance_to(lane[0])>1:
			arrow(marker,marker+marker.direction_to(lane[0])*24,ink)
			draw_string(font,marker+Vector2(-26,22),"RETURN",HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
		elif show_direction:
			arrow(marker,lane[1],ink)
			draw_string(font,marker+Vector2(-46,25),"FIRE THIS WAY",HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
		draw_circle(marker,8,Color("101d24"),false,4,true)
		draw_circle(marker,8,ink,false,2,true)
