extends SceneTree
## Disconnected, optional art check. This fixture never runs through the normal match entry point.
const Valley = preload("res://valley.gd")
var field := Valley.new()

func _initialize() -> void:
    _setup.call_deferred()

func _setup() -> void:
    root.add_child(field)
    var choice := OS.get_environment("CROSSING_ANGLE")
    var site := choice.get_slice("-",0)
    if site in ["river","canyon"]:
        var lane := int(choice.get_slice("-",1))
        var grid: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CROSSING_FIXTURES")+"/"+site+".json"))
        field.load_field(site,grid)
        field.update_terrain(grid)
        var route: Dictionary = field.sites[site].routes[lane]
        var offset := Vector2(route.x-32,route.y-32)
        for i in [1,2]:
            field.vehicles[i].position += offset
            field.pose(i)
    else: field.load_field("crossing",[])
    if choice == "trees":
        field.vehicles[1].position = Vector2(-8.51,4.49)
        field.vehicles[2].root.visible = false
        field.pose(1)
        field.pose(2)
        field.magnification = 15.0
    if choice == "detail":
        field.magnification = 9.
    if choice == "east":
        field.magnification = 15.
    var target: Vector2 = field.vehicles[2 if choice=="east" else 1].position
    if choice.get_slice("-",2)=="overview":
        field.magnification=108.
        target = -field.OFFSET
        field.camera.far=137.
        field.camera.near=.01
        field.fog.set_shader_parameter("vignette",.0)
    if OS.has_environment("CROSSING_AT"):
        var arr := OS.get_environment("CROSSING_AT").split(",")
        target = Vector2(float(arr[0])-32,float(arr[1])-32)
        field.magnification=float(arr[2])
    field.follow(target,0.,true)
    # North-up orthophotos are a terrain-only layer for the chart. Dynamic cover
    # and all unit symbols are drawn later from the restricted snapshot.
    if choice.get_slice("-",2)=="atlas":
        for id in field.vehicles:
            field.vehicles[id].root.hide()
            field.pose(id)
        for piece in field.cover.values(): piece.hide()
        field.magnification=64.
        field.follow(-field.OFFSET,0.,true)
        field.camera.look_at_from_position(Vector3(0,45,0),Vector3.ZERO,Vector3.FORWARD)
        field.fog.set_shader_parameter("vignette",0.)
    var study_mask := PackedByteArray()
    for k in range(4096):
        var p := Vector2(k%64-31.5,floori(k/64.)-31.5)
        study_mask.append(0 if p.distance_to(target)<10 or field.magnification>40. or OS.has_environment("CROSSING_CLEAR") else 255)
    if site in ["river","canyon"] and OS.has_environment("CROSSING_SIGHT"):
        study_mask = FileAccess.get_file_as_bytes(OS.get_environment("CROSSING_FIXTURES")+"/"+site+"-"+choice.get_slice("-",1)+".bin")
    field.set_mask(study_mask)
    for n in range(19):
        await RenderingServer.frame_post_draw
    var file := OS.get_environment("CROSSING_STILL")
    if file.is_empty():
        push_error("Choose a path with CROSSING_STILL.")
        quit(1)
        return
    var err := root.get_texture().get_image().save_png(file)
    quit(err)
