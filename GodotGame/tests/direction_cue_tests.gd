extends SceneTree
var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var viewport=SubViewport.new();viewport.size=Vector2i(1280,720);root.add_child(viewport)
	var camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=36;viewport.add_child(camera);camera.current=true
	var cue=preload("res://direction_cues.gd").new();root.add_child(cue)
	var focus=Vector3(12.5,0,-32.5)
	for offset in [Vector3(20,30,20),Vector3(-20,30,20),Vector3(20,20,-30)]:
		camera.position=focus+offset;camera.look_at(focus)
		for scale_factor in [Vector2.ONE,Vector2(2,2)]:
			cue.update_camera(camera,focus,scale_factor,true)
			var origin=camera.unproject_position(focus)
			check(cue.north.dot((camera.unproject_position(focus+Vector3(0,0,-5))-origin).normalized())>0.999,"North differs from actual projected world north")
			check(cue.east.dot((camera.unproject_position(focus+Vector3(5,0,0))-origin).normalized())>0.999,"East differs from actual projected world east")
			check(cue.lane.size()==2 and (cue.lane[1]-cue.lane[0]).normalized().dot(cue.east)>0.999,"Training lane does not point east")
			check(cue.lane[1].distance_to(camera.unproject_position(Vector3(18.5,0.08,-32.5))/scale_factor)<0.01,"Lane extends into hidden enemy location")
		cue.update_camera(camera,focus,Vector2.ONE,false);check(cue.lane.is_empty(),"Training lane appears in normal matches")
	cue.free();viewport.free()
	print(JSON.stringify({"direction_cue_checks_passed":failures.is_empty(),"failures":failures}));quit(0 if failures.is_empty() else 1)
