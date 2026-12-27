extends Node3D
## Orthographic presentation only. Coordinates in this file are relative to Swift tile (32, 32).

const Fields = preload("res://fields.gd")
const ELEVATION := deg_to_rad(47.0)
const BEARING := deg_to_rad(27.0)
const OFFSET := Vector2(1.25, -0.91)
const CATALOG := {"Deck":1, "Masonry":2, "Boulder":2, "Waterline":2, "Ochre":3, "Wood":4,
    "Straw":4, "Leaf":5, "Meadow":6, "Tracks":7, "Trunk":8,"Sandstone":9,"Needles":5}
const ORIGIN := Vector2(32, 32)

var match_mode := false
var camera := Camera3D.new()
var focus := Vector2.ZERO
var span := 24.0
var magnification := 24.0
var fog := ShaderMaterial.new()
var atlas: Texture2D = preload("res://assets/terrain-albedo-v2.png")
var panels: Texture2D = preload("res://assets/armor-surface-atlas-v1.png")
var fog_texture: ImageTexture
var cover := {}
var finishes := {}
var vehicles := {}
var sites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://fields.json"))
var large: Fields
var range_scene: Node3D
var field_kit: PackedScene
# Only local sessions with a field switcher reserve static scenery. No
# vehicles, fog, pickups or team state belong to these reusable resources.
var bridge_model: PackedScene
var prepare_surface := false
var standby := {}
var geometry_key := 0
var setup_ms := {}
var stage := ""
var cutaways: Array[ShaderMaterial] = []
var _painted_cutaways: Dictionary[int, int] = {}
var _cutaway_centers: Dictionary[int, Vector3] = {}
var _cutaway_bores: Dictionary[int, Vector2] = {}
var _painted_damage: Dictionary[int, float] = {}
var _painted_phase: Dictionary[int, float] = {}
var terrain := []
var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://layout.json"))

static func space(v: Vector2, h := 0.0) -> Vector3:
    return Vector3(v.x, h, -v.y)

func _ready() -> void:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("192631")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("a6bdd4")
    env.ambient_light_energy = 1.07
    env.tonemap_mode = Environment.TONE_MAPPER_ACES
    env.tonemap_exposure = .838
    env.tonemap_white = 5.6
    env.ssao_enabled = true
    env.ssao_radius = .52
    env.ssao_intensity = 2.25
    env.ssao_power = 1.58
    env.ssao_detail = 1.06
    env.ssao_light_affect = .46
    env.adjustment_enabled = true
    env.adjustment_saturation = .956
    env.adjustment_contrast = .934
    world.environment = env
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.light_color = Color("ffd597")
    sun.light_energy = 1.62
    sun.light_angular_distance = 0.0
    sun.shadow_enabled = true
    sun.shadow_bias = .024
    sun.shadow_normal_bias = .58
    sun.shadow_blur = 1.58
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.directional_shadow_max_distance = 76.0
    add_child(sun)
    sun.look_at_from_position(Vector3(-16.7, 9.6, -.92), Vector3.ZERO, Vector3.UP)
    var fill := DirectionalLight3D.new()
    fill.light_color = Color("cbdbff")
    fill.light_energy = .184
    fill.light_specular = .88
    add_child(fill)
    fill.look_at_from_position(Vector3(-8, 11, -10),Vector3.ZERO,Vector3.UP)
    camera.keep_aspect = Camera3D.KEEP_WIDTH
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.near = 1.0
    camera.far = 75.0
    add_child(camera)
    camera.current = true
    if match_mode:
        sites["training"] = {"title":"Training Ground", "routes":[], "landmarks":[]}
    else:
        for i in range(4):
            var spec: Dictionary = layout.tanks[i%2]
            var vehicle := make_vehicle(i+1,spec.model)
            vehicle.root.visible = i < 2
            add_child(vehicle.root)
            vehicle.position = Vector2(spec.x, spec.y)
            vehicle.hull_angle = spec.hull
            vehicle.turret_angle = spec.turret
            vehicles[i+1] = vehicle
            pose(i+1)
    var curtain := MeshInstance3D.new()
    var quad := QuadMesh.new()
    quad.size = Vector2(2.,2.)
    curtain.mesh = quad
    curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    curtain.extra_cull_margin = 390.
    fog.shader = preload("res://shaders/mist.gdshader")
    fog.set_shader_parameter("field_origin",Vector2(global_position.x,-global_position.z))
    fog.render_priority = 120
    curtain.material_override = fog
    add_child(curtain)
    if not match_mode: follow(vehicles[1].position, 0.0, true)

func make_vehicle(id: int, model: String) -> Dictionary:
    var chassis: Node3D = load("res://models/%s.glb" % model).instantiate()
    _dress(chassis,id)
    return {
        "root":chassis, "hull":chassis.find_child("Hull*", true, false),
        "turret":chassis.find_child("Turret*", true, false),
        "gun":chassis.find_child("Recoil*", true, false),
        "length":{"scout":1.32,"vanguard":1.65,"juggernaut":1.511}[model],
        "shot":0.0, "damage":0.0, "phase":0.0
    }


func next_field_asset(code: String) -> String:
    if stage==code: return ""
    if code=="crossing": return "" if bridge_model else "res://models/crossing.glb"
    if standby.has(code): return ""
    return "res://models/field-kit.glb" if not field_kit else ""

func load_field(code: String, grid: Array, prepared: PackedScene = null, reuse := "off") -> void:
    var start := Time.get_ticks_usec()
    setup_ms = {"preload_ms":0., "instantiate_ms":0., "material_ms":0., "geometry_ms":0., "reused":false}
    if reuse=="off":
        bridge_model = null
        prepare_surface = false
    elif not bridge_model:
        # Resolve the large import during initial deployment, before driving.
        bridge_model = prepared if code=="crossing" and prepared else load("res://models/crossing.glb")
        prepare_surface = code!="crossing" and DisplayServer.get_name()!="headless"
        setup_ms.preload_ms = (Time.get_ticks_usec()-start)*.001
    if reuse!="routes":
        for entry in standby.values(): entry.scene.queue_free()
        standby.clear()
    if stage==code: return
    fog.set_shader_parameter("high_ground",code!="crossing")
    if large:
        large.hide()
        if reuse=="routes" and stage in ["river","canyon"]:
            standby[stage] = {"scene":large, "key":geometry_key}
        else:
            large.queue_free()
        large = null
    stage = code
    if range_scene:
        range_scene.hide()
        range_scene.queue_free()
        range_scene = null
    cover = {}
    if code == "crossing":
        field_kit = null
        var bridge: PackedScene = bridge_model if bridge_model else prepared
        if not bridge: bridge = load("res://models/crossing.glb")
        var creation := Time.get_ticks_usec()
        range_scene = bridge.instantiate()
        add_child(range_scene)
        var dressing := Time.get_ticks_usec()
        setup_ms.instantiate_ms = (dressing-creation)*.001
        _dress(range_scene,0)
        setup_ms.material_ms = (Time.get_ticks_usec()-dressing)*.001
        for item in range_scene.find_children("Cover_*","Node3D",true,false):
            cover[int(item.name.get_slice("_",1))] = item
    else:
        geometry_key = hash(grid)
        if standby.has(code):
            var entry: Dictionary = standby[code]
            standby.erase(code)
            if entry.key==geometry_key:
                large = entry.scene
                large.show()
                setup_ms.reused = true
            else:
                entry.scene.queue_free()
        if not large:
            if not field_kit:
                field_kit = prepared if prepared else load("res://models/field-kit.glb")
            var creation := Time.get_ticks_usec()
            var kit: Node3D = field_kit.instantiate()
            var dressing := Time.get_ticks_usec()
            setup_ms.instantiate_ms = (dressing-creation)*.001
            _dress(kit,0)
            var building := Time.get_ticks_usec()
            setup_ms.material_ms = (building-dressing)*.001
            large = Fields.new()
            add_child(large)
            large.build(kit,sites[code],grid,code=="canyon")
            kit.free()
            setup_ms.geometry_ms = (Time.get_ticks_usec()-building)*.001
        cover = large.cover
        update_terrain(grid)
    for id in vehicles: pose(id)
    setup_ms.total_ms = (Time.get_ticks_usec()-start)*.001

func on_soil(p: Vector3) -> bool:
    if not large: return absf(p.x)>=2.61
    var index := floori(32.-p.z)*64+floori(32.+p.x)
    return index>=0 and index<terrain.size() and terrain[index] not in ["water","bridge","rock"]

func _dress(asset: Node3D, identity: int) -> void:
    for m: MeshInstance3D in asset.find_children("*", "MeshInstance3D", true, false):
        var imported: StandardMaterial3D = m.mesh.surface_get_material(0)
        var tag := imported.resource_name
        if m.name.begins_with("Branchwork"): tag = "Trunk"
        var key := str(identity) + tag
        if not finishes.has(key):
            var mat := ShaderMaterial.new()
            if tag == "River":
                mat.shader = preload("res://shaders/river.gdshader")
            elif tag == "Spray":
                mat.shader = preload("res://shaders/foam.gdshader")
                mat.render_priority = 1
            elif tag == "Soil":
                mat.shader = preload("res://shaders/ground.gdshader")
                mat.set_shader_parameter("earth",atlas)
                mat.set_shader_parameter("bump",preload("res://assets/terrain-normal-v2.png"))
            else:
                mat.shader = preload("res://shaders/patina.gdshader")
                mat.set_shader_parameter("earth",atlas)
                mat.set_shader_parameter("steel",panels)
                mat.set_shader_parameter("metal",imported.metallic)
                mat.set_shader_parameter("rough",imported.roughness)
                mat.set_shader_parameter("finish",CATALOG.get(tag,0))
                mat.set_shader_parameter("armor",identity != 0)
                if tag == "Enamel": mat.set_shader_parameter("livery",identity)
                if identity==0 and tag in ["Leaf","Trunk","Needles","Sandstone","Boulder","Masonry","Wood","Foundry","Canvas","Straw"]:
                    mat.set_shader_parameter("cutaway",true)
                    cutaways.append(mat)
            finishes[key] = mat
            # A different chassis may add a previously unused finish.
            if identity!=0:
                _painted_damage.erase(identity)
                _painted_phase.erase(identity)
        m.material_override = finishes[key]
        if tag in ["Meadow", "River", "Spray", "Ruts", "Tar", "Ochre", "Soil"]:
            m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func pose(id: int) -> void:
    var vehicle: Dictionary = vehicles[id]
    vehicle.root.position = space(vehicle.position, .018)
    vehicle.hull.rotation.y = vehicle.hull_angle
    vehicle.turret.rotation.y = vehicle.turret_angle
    vehicle.gun.position.z = .184 * vehicle.shot
    paint_vehicle(id,vehicle)

func paint_vehicle(id: int, vehicle: Dictionary) -> void:
    var anchor: String = ["blue","red","gold","green"][id-1]
    var position3: Vector3 = vehicle.root.global_position if vehicle.root.visible else Vector3(90,0,90)
    var tip: Vector3 = -vehicle.turret.global_basis.z * vehicle.length
    var bore := Vector2(tip.x-.134,tip.z-.266)
    # _dress only appends. For a stationary channel, start at the first
    # material that has never received this player's pose.
    var count := cutaways.size()
    var sent: int = _painted_cutaways.get(id,0)
    var center_start := sent if _cutaway_centers.get(id)==position3 else 0
    var bore_start := sent if _cutaway_bores.get(id)==bore else 0
    if center_start<count:
        _cutaway_centers[id]=position3
        for i in range(center_start,count):
            cutaways[i].set_shader_parameter(anchor,position3)
    if bore_start<count:
        _cutaway_bores[id]=bore
        var parameter := anchor+"_bore"
        for i in range(bore_start,count):
            cutaways[i].set_shader_parameter(parameter,bore)
    if sent!=count: _painted_cutaways[id]=count
    # An idle hull can still take a hit. Tread scroll also continues
    # independently of both the damage pulse and the foliage cutaways.
    var damage: float = vehicle.damage
    if _painted_damage.get(id)!=damage:
        _painted_damage[id]=damage
        var prefix := str(id)
        for finish in ["Foundry","Enamel","Tracks"]:
            var mat: ShaderMaterial = finishes.get(prefix+finish)
            if mat: mat.set_shader_parameter("hit",damage)
    var phase: float = vehicle.phase
    if _painted_phase.get(id)!=phase:
        _painted_phase[id]=phase
        var tracks: ShaderMaterial = finishes.get(str(id)+"Tracks")
        if tracks: tracks.set_shader_parameter("tread_phase",phase)

func follow(at: Vector2, dt: float, instant := false) -> void:
    var blend := 1.0 if instant else 1.0 - exp(-dt*8.5)
    span = lerpf(span,magnification,blend)
    focus = focus.lerp(at+OFFSET,blend)
    if large:
        var viewport := get_viewport().get_visible_rect().size
        large.center_on(focus,span,viewport.x/maxf(viewport.y,1.))
        large.animate(dt)
    var axis := Vector3(sin(BEARING)*cos(ELEVATION),sin(ELEVATION),cos(BEARING)*cos(ELEVATION))
    camera.size = span
    var center := to_global(space(focus))
    camera.look_at_from_position(center + axis*40,center,Vector3.UP)
    if prepare_surface:
        # Compile the bridge's three additional surfaces on the opening
        # draw, below the solid riverbed. Discard the instance that frame.
        prepare_surface = false
        var preview: Node3D = bridge_model.instantiate()
        preview.position = to_local(center-axis*12.)
        preview.scale = Vector3.ONE*.02
        _dress(preview,0)
        add_child(preview)
        RenderingServer.frame_post_draw.connect(preview.queue_free,CONNECT_ONE_SHOT)


func set_mask(data: PackedByteArray) -> void:
    if data.size()!=4096:
        return
    var img := Image.create_from_data(64,64,false,Image.FORMAT_R8,data)
    if not fog_texture:
        fog_texture = ImageTexture.create_from_image(img)
        fog.set_shader_parameter("memory",fog_texture)
    else:
        fog_texture.update(img)
    # Terrain effects still sample this texture when the mist can skip it.
    fog.set_shader_parameter("all_clear",data.count(0)==4096)

func update_terrain(grid: Array) -> void:
    if grid.size() != 4096: return
    terrain = grid
    for index in cover:
        cover[index].visible = grid[index] in ["barricade","wall"]

func screen(pos: Vector2, height := .0) -> Vector2:
    return camera.unproject_position(to_global(space(pos,height)))

func ground(mouse: Vector2) -> Vector2:
    var origin := camera.project_ray_origin(mouse)
    var ray := camera.project_ray_normal(mouse)
    var p := to_local(origin - ray * (origin.y / ray.y))
    return Vector2(p.x,-p.z)
