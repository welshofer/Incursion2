extends SceneTree
# Run with Forward+/Metal after author_models.gd; never with --headless.
const OUTPUT="res://../Resources/Sprites/TankArena/Previews"
const CLASSES=["light","medium","heavy"]
const SIZE=Vector2i(512,312)
func _initialize():call_deferred("run")
func run():
	if DisplayServer.get_name()=="headless":
		printerr("Tank preview export requires Metal rendering; omit --headless.");quit(1);return
	root.size=SIZE
	var viewport=SubViewport.new();viewport.size=SIZE;viewport.transparent_bg=true
	viewport.msaa_3d=Viewport.MSAA_4X;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world=Node3D.new();viewport.add_child(world)
	var environment=WorldEnvironment.new();environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color(0,0,0,0)
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color(0.6,0.65,0.7);environment.environment.ambient_light_energy=0.5;world.add_child(environment)
	var sun=DirectionalLight3D.new();world.add_child(sun);sun.position=Vector3(9,35,-10);sun.look_at(Vector3(32,0,-32))
	sun.light_color=Color(1,0.91,0.75);sun.light_energy=1.5;sun.shadow_enabled=true
	var fill=DirectionalLight3D.new();world.add_child(fill);fill.position=Vector3(10,12,-15);fill.look_at(Vector3.ZERO)
	fill.light_color=Color(0.65,0.78,1);fill.light_energy=0.15
	var camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.size=2.1;world.add_child(camera);camera.position=Vector3(3.5,5,-6);camera.look_at(Vector3(0,0.5,-0.25));camera.current=true
	var assets=preload("res://scene_assets.gd").new()
	var fog=Image.create(64,64,false,Image.FORMAT_R8);fog.fill(Color.BLACK);assets.fog_texture=ImageTexture.create_from_image(fog)
	assets.models=preload("res://battlefield_models.gd").new(assets)
	var manifest={"version":1,"renderer":RenderingServer.get_current_rendering_method(),"size":[SIZE.x,SIZE.y],"camera_span":camera.size,"background":"transparent","team":1,"inputs":{},"portraits":{}}
	var inputs=["terrain.gdshader","scene_assets.gd","battlefield_models.gd","assets/armor-surface-atlas-v1.png","assets/armor-surface-atlas-v1.png.import","tools/author_tank_previews.gd"]
	for kind in CLASSES:inputs.append("assets/models/%s.scn"%kind)
	for path in inputs:manifest.inputs[path]=FileAccess.get_sha256("res://"+path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	for kind in CLASSES:
		var tank=assets.make_tank(1,kind);world.add_child(tank)
		# The baked resources contain movable shoes at their origin. Place them at
		# the battlefield's zero-travel rest pose before photographing the model.
		for j in 52:
			var angle=(j%26)/26.0*TAU
			var shoe=tank.get_node("hull/shoe_%d"%j)
			shoe.position=Vector3(-0.5 if j<26 else 0.5,0.22+cos(angle)*0.17,sin(angle)*0.68);shoe.rotation.x=-angle
		for i in 8:await process_frame
		await RenderingServer.frame_post_draw
		var image=viewport.get_texture().get_image()
		var occupied=image.get_used_rect()
		if occupied.size.x<80 or occupied.size.y<80 or occupied.position.x<8 or occupied.position.y<8 or occupied.end.x>SIZE.x-8 or occupied.end.y>SIZE.y-8:
			printerr("Preview is empty or clips the tank/barrel: ",kind," ",occupied);quit(1);return
		var path=OUTPUT.path_join(kind+".png")
		if image.save_png(path)!=OK:printerr("Could not save "+path);quit(1);return
		manifest.portraits[kind]={"sha256":FileAccess.get_sha256(path),"occupied_pixels":[occupied.position.x,occupied.position.y,occupied.size.x,occupied.size.y]}
		tank.free()
	var file=FileAccess.open(OUTPUT.path_join("manifest.json"),FileAccess.WRITE)
	if file==null:printerr("Could not write preview manifest");quit(1);return
	file.store_string(JSON.stringify(manifest,"\t")+"\n");file.close()
	print(JSON.stringify(manifest));print("Exported three cached lobby portraits from the actual battlefield models.");quit()
