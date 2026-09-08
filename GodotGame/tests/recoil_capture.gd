extends SceneTree
func _initialize():call_deferred("run")
func run():
	root.size=Vector2i(1200,650)
	var world=Node3D.new();root.add_child(world)
	var environment=WorldEnvironment.new();environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color(0.16,0.19,0.20)
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color.WHITE;environment.environment.ambient_light_energy=0.7;world.add_child(environment)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-55,-25,0);world.add_child(light)
	var camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=5.5
	world.add_child(camera);camera.position=Vector3(3,6,-9);camera.look_at(Vector3(0,0.5,0));camera.current=true
	var assets=preload("res://scene_assets.gd").new()
	var image=Image.create(64,64,false,Image.FORMAT_R8);image.fill(Color.BLACK);assets.fog_texture=ImageTexture.create_from_image(image)
	assets.models=preload("res://battlefield_models.gd").new(assets)
	var battlefield=preload("res://battlefield.gd").new()
	var models=[]
	for i in 3:
		var kind=["light","medium","heavy"][i]
		var tank=assets.make_tank(1,kind);world.add_child(tank);tank.position.x=(i-1)*2.6
		models.append({"recoil":tank.get_node("turret/recoil"),"recoil_age":0.0,"state":{"tankClass":kind}})
	for phase in ["rest","recoil","settled"]:
		if phase!="rest":
			for model in models:battlefield.advance_recoil(model,0.045 if phase=="recoil" else 0.8)
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		var result=root.get_texture().get_image().save_png("res://../Benchmarks/.verification/attr-2/%s.png"%phase)
		if result!=OK:quit(1);return
	battlefield.camera.free();battlefield.audio_listener.free();battlefield.free()
	print("Saved Metal rest, recoil and settled captures for all three classes.");quit()
