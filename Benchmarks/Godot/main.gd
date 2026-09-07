extends Node3D

var nodes: Array[Node3D] = []
var named: Dictionary = {}
var camera := Camera3D.new()
var tanks: Array = []
var shells: Array = []
var blasts: Array = []
var shots: Array = []
var audio: Array = []
var fog_material := StandardMaterial3D.new()
var fog_frames: Array = []
var start_usec: int = 0
var last_blast := -1
var last_fog := -1
var report: FileAccess
var duration := 320.0
var output := "/tmp/incursion2-godot-benchmark"
var effects := true
var background := false
var hidden := false
var capture_done := false
var previous_usec: int = 0
var material_cache: Dictionary = {}

func _ready():
	Engine.max_fps = 60
	if OS.has_environment("INC2_BENCH_SECONDS"): duration = float(OS.get_environment("INC2_BENCH_SECONDS"))
	if OS.has_environment("INC2_BENCH_OUTPUT"): output = OS.get_environment("INC2_BENCH_OUTPUT")
	effects = OS.get_environment("INC2_BENCH_PARTICLES") != "0"
	background = OS.get_environment("INC2_BENCH_BACKGROUND") == "1"
	var width = int(OS.get_environment("INC2_BENCH_WIDTH")) if OS.has_environment("INC2_BENCH_WIDTH") else 2560
	var height = int(OS.get_environment("INC2_BENCH_HEIGHT")) if OS.has_environment("INC2_BENCH_HEIGHT") else 1440
	DisplayServer.window_set_current_screen(DisplayServer.get_primary_screen())
	DisplayServer.window_set_size(Vector2i(width, height))
	get_window().unresizable = true
	DisplayServer.window_move_to_foreground()
	DirAccess.make_dir_recursive_absolute(output)
	var fixture = JSON.parse_string(FileAccess.get_file_as_string("res://fixture/scene.json"))
	var meshes: Array[ArrayMesh] = []
	for spec in fixture.meshes:
		var mesh := ArrayMesh.new()
		for part in spec.parts:
			var arrays: Array = []; arrays.resize(Mesh.ARRAY_MAX)
			var vertices := PackedVector3Array()
			for i in range(0, part.positions.size(), 3): vertices.append(Vector3(part.positions[i], part.positions[i+1], part.positions[i+2]))
			arrays[Mesh.ARRAY_VERTEX] = vertices
			var normals := PackedVector3Array()
			for i in range(0, part.normals.size(), 3): normals.append(Vector3(part.normals[i], part.normals[i+1], part.normals[i+2]))
			if not normals.is_empty(): arrays[Mesh.ARRAY_NORMAL] = normals
			var uv := PackedVector2Array()
			for i in range(0, part.uv.size(), 2): uv.append(Vector2(part.uv[i], part.uv[i+1]))
			if not uv.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = uv
			var indices := PackedInt32Array()
			# RealityKit uses counterclockwise faces; Godot uses clockwise faces.
			for i in range(0, part.indices.size(), 3): indices.append_array([int(part.indices[i]),int(part.indices[i+2]),int(part.indices[i+1])])
			arrays[Mesh.ARRAY_INDEX] = indices
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes.append(mesh)
	for spec in fixture.nodes:
		var node: Node3D
		if spec.has("mesh"):
			var instance := MeshInstance3D.new()
			instance.mesh = meshes[int(spec.mesh)]
			for i in instance.mesh.get_surface_count():
				var material_index = int(fixture.meshes[int(spec.mesh)].parts[i].material)
				instance.set_surface_override_material(i, material(spec.materials[material_index]))
			node = instance
		else: node = Node3D.new()
		var parent_index = int(spec.parent)
		if parent_index < 0: add_child(node)
		else: nodes[parent_index].add_child(node)
		var m = spec.transform
		node.transform = Transform3D(Basis(Vector3(m[0],m[1],m[2]),Vector3(m[4],m[5],m[6]),Vector3(m[8],m[9],m[10])),Vector3(m[12],m[13],m[14]))
		node.name = spec.name if not spec.name.is_empty() else "Part"
		if not spec.name.is_empty(): named[spec.name] = node
		nodes.append(node)
	for i in 32:
		var tank = named["tank_%d" % i]
		var hull = tank.get_node("hull")
		var tread: Array = []
		for j in 52: tread.append(hull.get_node("shoe_%d" % j))
		tanks.append([tank,hull,tank.get_node("turret"),tread])
	for i in 100: shells.append(named["shell_%d" % i])
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 48
	camera.near = 0.1; camera.far = 180
	camera.current = true
	var sun := DirectionalLight3D.new()
	add_child(sun); sun.position = Vector3(9,35,-10); sun.look_at(Vector3(32,0,-32))
	sun.light_color = Color(1,0.91,0.75); sun.light_energy = 1.5
	sun.shadow_enabled = true; sun.directional_shadow_max_distance = 70
	var fill := DirectionalLight3D.new()
	add_child(fill); fill.position = Vector3(10,12,-15); fill.look_at(Vector3.ZERO)
	fill.light_color = Color(0.65,0.78,1); fill.light_energy = 0.15
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color.BLACK
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.6,0.65,0.7)
	environment.environment.ambient_light_energy = 0.5
	add_child(environment)
	for i in 32: fog_frames.append(load("res://fixture/fog_%d.png" % i))
	var fog := MeshInstance3D.new()
	var plane := PlaneMesh.new(); plane.size = Vector2(64,64)
	fog.mesh = plane; fog.position = Vector3(32,1.4,-32)
	fog_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fog_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fog_material.albedo_texture = fog_frames[0]
	fog.material_override = fog_material; fog.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fog)
	if effects: make_effects()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	report = FileAccess.open(output + "/frames.csv",FileAccess.WRITE)
	report.store_line("elapsed_s,interval_ms,update_ms,width_px,height_px,gpu_ms,render_cpu_ms,draw_calls,primitives,video_bytes,active")
	print("BENCHMARK_READY nodes=%d meshes=%d renderer=%s driver=%s" % [nodes.size(),meshes.size(),RenderingServer.get_current_rendering_method(),RenderingServer.get_current_rendering_driver_name()])

func material(spec: Dictionary) -> StandardMaterial3D:
	var key = JSON.stringify(spec)
	if material_cache.has(key): return material_cache[key]
	var m := StandardMaterial3D.new()
	var c = spec.color
	m.albedo_color = Color(c[0],c[1],c[2],c[3])
	m.metallic = spec.get("metallic",0)
	m.roughness = spec.get("roughness",0.8)
	if spec.get("ground_texture",false): m.albedo_texture = load("res://fixture/ground.png")
	if spec.get("unlit",false):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material_cache[key] = m
	return m

func _process(delta):
	if start_usec == 0:
		if DisplayServer.window_is_focused():
			start_usec = Time.get_ticks_usec()
			print("BENCHMARK_FOREGROUND_START")
		return
	var begin = Time.get_ticks_usec()
	var actual_delta = (begin-previous_usec)/1000000.0 if previous_usec > 0 else delta
	previous_usec = begin
	var t = (begin-start_usec)/1000000.0
	for i in 32:
		var tank = tanks[i]
		tank[0].position = Vector3(18+(i%8)*4+sin(t*0.18+i)*1.5,0,-22-floori(i/8.0)*6+cos(t*0.18+i)*1.5)
		tank[1].rotation.y = -t*0.18-i
		tank[2].rotation.y = sin(t*0.2+i)*1.5
		for j in 52:
			var side = -1.0 if j < 26 else 1.0
			var angle = ((j%26)/26.0+t*0.27/2.8)*TAU
			tank[3][j].position = Vector3(side*0.5,0.22+cos(angle)*0.17,sin(angle)*0.68)
			tank[3][j].rotation.x = -angle
	for i in 100:
		var phase = fmod(t*0.3+i/100.0,1)
		shells[i].position = Vector3(17+phase*31,0.72,-20-(i%10)*2.5)
	var target = Vector3(32+sin(t*0.04)*2,0,-32+cos(t*0.04)*2)
	var elevation = deg_to_rad(35)
	camera.position = target+Vector3(sin(PI/4),0,cos(PI/4))*cos(elevation)*35+Vector3(0,sin(elevation)*35,0)
	camera.look_at(target)
	var fi = int(t*10)%32
	if fi != last_fog: last_fog = fi; fog_material.albedo_texture = fog_frames[fi]
	var bi = int(t*4)
	if effects and bi != last_blast:
		last_blast = bi
		var pair = blasts[bi%16]
		var at = Vector3(20+(bi*7%25),0.8,-23-(bi*11%20))
		for p in pair: p.position = at; p.restart(); p.emitting = true
		var shot = shots[bi%16]
		shot.position = tanks[bi%32][0].position+Vector3(0,0.72,-1.3)
		shot.restart(); shot.emitting = true
		var voice = audio[bi%32]
		voice.position = at
		voice.stream = load("res://fixture/explosion.wav") if bi%2 == 0 else load("res://fixture/shot.wav")
		voice.play()
	if background and t > duration-30 and not hidden:
		hidden = true; get_window().mode = Window.MODE_MINIMIZED
	var viewport = get_viewport().get_viewport_rid()
	var size = get_viewport().get_visible_rect().size
	report.store_line("%f,%f,%f,%d,%d,%f,%f,%d,%d,%d,%d" % [t,actual_delta*1000,(Time.get_ticks_usec()-begin)/1000.0,size.x,size.y,
		RenderingServer.viewport_get_measured_render_time_gpu(viewport),RenderingServer.viewport_get_measured_render_time_cpu(viewport),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),int(DisplayServer.window_is_focused())])
	if t > 12 and not capture_done:
		capture_done = true; save_validation()
	if t >= duration:
		report.close(); print("BENCHMARK_DONE seconds=%f" % t); get_tree().quit()

func particle(count: int, life: float, speed: float, size: float, gravity: float, texture: Texture2D) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count; p.lifetime = life; p.one_shot = true; p.explosiveness = 1
	p.emitting = false; p.local_coords = false; p.fixed_fps = 60
	p.visibility_aabb = AABB(Vector3(-10,-5,-10),Vector3(20,20,20))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP; process.spread = 90
	process.initial_velocity_min = speed*0.6; process.initial_velocity_max = speed*1.4
	process.gravity = Vector3(0,gravity,0)
	process.scale_min = size; process.scale_max = size
	var curve := Curve.new(); curve.add_point(Vector2(0,1)); curve.add_point(Vector2(1,0.2 if gravity<0 else 2))
	var curve_tex := CurveTexture.new(); curve_tex.curve = curve; process.scale_curve = curve_tex
	var gradient := Gradient.new(); gradient.set_color(0,Color.WHITE); gradient.set_color(1,Color(1,1,1,0))
	var ramp := GradientTexture1D.new(); ramp.gradient = gradient; process.color_ramp = ramp
	p.process_material = process
	var quad := QuadMesh.new(); quad.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.albedo_texture = texture
	quad.material = m; p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func make_effects():
	var spark = load("res://fixture/spark.png"); var smoke = load("res://fixture/smoke.png")
	for i in 16:
		blasts.append([particle(256,1.2,3,0.15,-3,spark),particle(96,3,0.7,0.7,0.1,smoke)])
		shots.append(particle(32,0.25,2,0.12,0,spark))
	for i in 32:
		var voice := AudioStreamPlayer3D.new()
		voice.volume_db = -18.4; voice.max_distance = 40
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		add_child(voice); audio.append(voice)

func save_validation():
	var size = get_viewport().get_visible_rect().size
	var maximum_error = 0.0
	for point in [Vector2(80,120),size*0.5,size-Vector2(100,150)]:
		var origin = camera.project_ray_origin(point)
		var direction = camera.project_ray_normal(point)
		var target = origin+direction*((0.72-origin.y)/direction.y)
		maximum_error = max(maximum_error,camera.unproject_position(target).distance_to(point))
	var f = FileAccess.open(output+"/validation.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"viewport": [size.x,size.y],"camera_width": camera.size,"cursor_error_pixels":maximum_error,"tank_count":32,"tread_links":1664,"projectiles":100,"explosions_per_second":4,"burst_particles":384,"driver":RenderingServer.get_current_rendering_driver_name(),"renderer":RenderingServer.get_current_rendering_method()},"  "))
	f.close()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output+"/scene.png")
