extends SceneTree
# Actual Forward+/Metal comparison fixture: unchanged match lighting, all classes/teams.
func _initialize():call_deferred("run")
func run():
	root.size=Vector2i(1600,1000)
	var tag="after"
	var args=OS.get_cmdline_user_args()
	if not args.is_empty():tag=args[0]
	var world=Node3D.new();root.add_child(world)
	var environment=WorldEnvironment.new();environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color(0.16,0.19,0.20)
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color(0.6,0.65,0.7);environment.environment.ambient_light_energy=0.5;world.add_child(environment)
	var sun=DirectionalLight3D.new();world.add_child(sun);sun.position=Vector3(9,35,-10);sun.look_at(Vector3(32,0,-32))
	sun.light_color=Color(1,0.91,0.75);sun.light_energy=1.5;sun.shadow_enabled=true;sun.directional_shadow_max_distance=70
	var fill=DirectionalLight3D.new();world.add_child(fill);fill.position=Vector3(10,12,-15);fill.look_at(Vector3.ZERO)
	fill.light_color=Color(0.65,0.78,1);fill.light_energy=0.15
	var camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.keep_aspect=Camera3D.KEEP_WIDTH
	world.add_child(camera);camera.position=Vector3(0,14,9);camera.look_at(Vector3.ZERO);camera.current=true
	var assets=preload("res://scene_assets.gd").new()
	var fog=Image.create(64,64,false,Image.FORMAT_R8);fog.fill(Color.BLACK);assets.fog_texture=ImageTexture.create_from_image(fog)
	assets.models=preload("res://battlefield_models.gd").new(assets)
	var tanks=[]
	var floor_mesh=MeshInstance3D.new();var plane=PlaneMesh.new();plane.size=Vector2(50,50);floor_mesh.mesh=plane
	var floor_material=StandardMaterial3D.new();floor_material.albedo_color=Color(0.22,0.24,0.20);floor_material.roughness=1.0;floor_mesh.material_override=floor_material;world.add_child(floor_mesh)
	for player in range(1,5):
		for i in 3:
			var kind=["light","medium","heavy"][i]
			var tank=load(args[1].path_join(kind+".scn")).instantiate() if args.size()>1 else assets.make_tank(player,kind)
			if args.size()>1:assets.models.apply_materials(tank,player)
			world.add_child(tank)
			tanks.append(tank)
			tank.position=Vector3((i-1)*3.3,0,(player-2.5)*2.8);tank.rotation.y=0.35
	for span in [36.0,18.0,6.0]:
		if span==6.0:
			for tank in tanks:tank.visible=tank==tanks[5]
			camera.position=Vector3(3.3,14,7.25);camera.look_at(Vector3(3.3,0,-1.75))
		camera.size=span
		for i in 8:await process_frame
		await RenderingServer.frame_post_draw
		var path="res://../Benchmarks/.verification/attr-4/%s-%s.png"%[tag,"normal" if span==36.0 else ("close" if span==18.0 else "detail")]
		if root.get_texture().get_image().save_png(path)!=OK:quit(1);return
	print("Saved actual Forward+ captures for all 3 classes and 4 teams at normal span 36, close span 18 and material detail span 6: "+tag)
	quit()
