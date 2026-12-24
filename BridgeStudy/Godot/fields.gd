extends Node3D
## Build geometry once from the remembered Swift grid. Gameplay never reads this scene.
const FIELD_SHADER = preload("res://shaders/field.gdshader")
const WATER_SHADER = preload("res://shaders/river.gdshader")
const STRIDE := 64
const CENTER := Vector2(32,32)
const AXES := [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const BLOCK := 5.0
var data: Dictionary
var canyon: bool
var river: bool
var tiles: Array
var specimens := {}
var placements := {}
var batches := {}
var shafts := []
var cover := {}
var occupied := {}
var rng := RandomNumberGenerator.new()
var sector := Vector2i(-999,-999)
var radius := 0
var position_count := 0

func build(assets: Node3D, definition: Dictionary, ground: Array, desert: bool) -> void:
    var start := Time.get_ticks_msec()
    data = definition
    canyon = desert
    river = not canyon and not data.routes.is_empty()
    tiles = ground.duplicate()
    rng.seed = 214910 if desert else 23462
    for a in assets.find_children("*","Node3D",true,false):
        if a.get_parent().name == &"Landscape":
            specimens[String(a.name)] = a
    assert(specimens.has("Span"),"Field kit import failed")
    _surface()
    for building in data.landmarks:
        var base := Vector2i(int(building.x),int(building.y))
        for k in [0,1,64,65]: occupied[base.y*64+base.x+k] = true
        var model := _unique(building.model,Vector2(base)+Vector2.ONE-CENTER,building.turn*PI*.5)
        var shaft := model.find_child("Windshaft*",true,false)
        if shaft: shafts.append(shaft)
    for route in data.routes:
        var at := Vector2(route.x,route.y)-CENTER
        if not canyon: _place(route.span,at)
        if route.get("rails",false):
            for i in range(4): _place("Tramline",at+Vector2((i-1.5)*13.5,.531))
        else: _place("Ruts",at)
    for y in range(64):
        for x in range(64):
            _cell(x,y)
    _assemble()
    if OS.has_environment("CROSSING_DIAGNOSTICS"):
        print(data.title," · ",Time.get_ticks_msec()-start," ms · ",position_count,
            " static placements · ",batches.size()," prop types · ",cover.size()," pieces of cover")
    # Only construction uses the starting grid and landmark exclusions.
    # Later cover changes use Valley's live terrain and the nodes in cover.
    tiles = []
    occupied = {}
    specimens = {}

func animate(dt: float) -> void:
    for shaft in shafts: shaft.rotate_object_local(Vector3.BACK,dt*.194)

func _surface() -> void:
    var stamp := Image.create(64,64,false,Image.FORMAT_RGBA8)
    var geo := SurfaceTool.new()
    geo.begin(Mesh.PRIMITIVE_TRIANGLES)
    geo.set_normal(Vector3.UP)
    for y in range(64):
        var start := -1
        for x in range(65):
            var t := _tile(x,y) if x < 64 else "water"
            if x<64:
                stamp.set_pixel(x,y,Color(float(t=="road" or t=="bridge"),float(t=="mud"),
                    float(t=="groundA" or t=="wall"),float(t=="forest")))
            if river and y>0 and y<63: continue
            if t != "water" and t != "bridge":
                if start == -1: start = x
            elif start >= 0:
                var a := Vector3(start-32,-.002,32-y)
                var b := Vector3(x-32,-.002,32-y)
                for v in [a,a+Vector3.FORWARD,b,b,a+Vector3.FORWARD,b+Vector3.FORWARD]:
                    geo.add_vertex(v)
                start = -1
    if river: _quays(geo)
    var top := MeshInstance3D.new()
    top.mesh = geo.commit()
    var material := ShaderMaterial.new()
    material.shader = FIELD_SHADER
    material.set_shader_parameter("terrain",ImageTexture.create_from_image(stamp))
    material.set_shader_parameter("earth",preload("res://assets/terrain-albedo-v2.png"))
    material.set_shader_parameter("bump",preload("res://assets/terrain-normal-v2.png"))
    material.set_shader_parameter("canyon",canyon)
    top.material_override = material
    top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(top)
    var water := ShaderMaterial.new()
    water.shader = WATER_SHADER
    water.set_shader_parameter("open_water",true)
    water.set_shader_parameter("still_water",not river)
    _plane(-.474,water)
    var bed := StandardMaterial3D.new()
    bed.albedo_color = Color("625641")
    bed.roughness = .94
    _plane(-.817,bed)

# Chamfer each one-cell step at a bend, with land and masonry on the same
# polyline. The bevel never strays more than 0.19 tile from a collision edge.
func _quays(geo: SurfaceTool) -> void:
    var left := PackedInt32Array()
    left.resize(64)
    for y in range(1,63):
        for x in range(27,35):
            if _tile(x,y) in ["water","bridge"]:
                left[y] = x
                break
    left[0] = left[1]
    left[63] = left[62]
    for y in range(1,63):
        var x := float(left[y])
        var path := PackedVector2Array()
        if left[y-1]!=left[y]:
            path.append(Vector2((x+left[y-1])*.5,y))
            path.append(Vector2(x,y+.19))
        else: path.append(Vector2(x,y))
        if left[y+1]!=left[y]:
            path.append(Vector2(x,y+.81))
            path.append(Vector2((x+left[y+1])*.5,y+1))
        else: path.append(Vector2(x,y+1))
        for j in range(1,path.size()):
            var a := path[j-1]-CENTER
            var b := path[j]-CENTER
            for side in range(2):
                var delta := b-a
                var u := Vector3(a.x+4.*side,-.002,-a.y)
                var v := Vector3(b.x+4.*side,-.002,-b.y)
                var edge := 32. if side else -32.
                var e := Vector3(edge,-.002,-a.y)
                var f := Vector3(edge,-.002,-b.y)
                for point in [u,v,f,f,e,u]: geo.add_vertex(point)
                if _tile(left[y],y)=="bridge": continue
                var middle := (a+b)*.5+Vector2.RIGHT*(4.*side)
                _place(_variant("Quay"),middle,atan2(-delta.x,delta.y)+side*PI,1.,1.,delta.length()+.012)
    for y in [1,63]:
        for col in range(4):
            _place(_variant("Quay"),Vector2(left[y]+col+.5,y)-CENTER,PI*.5 if y==1 else -PI*.5)

func _plane(height: float, mat: Material) -> void:
    var node := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(64,64)
    node.mesh = plane
    node.position.y = height
    node.material_override = mat
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(node)

func _tile(x: int, y: int) -> String:
    if x<0 or x>=64 or y<0 or y>=64: return ""
    return tiles[y*64+x]

func _rand(a: float,b: float) -> float:
    return rng.randf_range(a,b)

func _jitter(r: float) -> Vector2:
    return Vector2(_rand(-r,r),_rand(-r,r))

func _variant(base: String) -> String:
    return base+str(rng.randi_range(0,3))

func _unique(key: String, p: Vector2, yaw: float) -> Node3D:
    var instance: Node3D = specimens[key].duplicate()
    instance.transform = Transform3D(Basis(Vector3.UP,yaw),Vector3(p.x,0,-p.y))
    add_child(instance)
    return instance

func _place(key: String,p: Vector2,turn := 0.,scale_xz := 1.,height := -1.,depth := -1.) -> void:
    var cell := Vector2i((p/BLOCK).floor())
    if not placements.has(cell): placements[cell] = {}
    var group: Dictionary = placements[cell]
    if not group.has(key): group[key] = []
    var basis := Basis(Vector3.UP,turn) * Basis.from_scale(Vector3(scale_xz,
        scale_xz if height<0 else height,scale_xz if depth<0 else depth))
    group[key].append(Transform3D(basis,Vector3(p.x,0,-p.y)))
    position_count += 1

func _cell(x: int,y: int) -> void:
    var i := y*64+x
    var point := Vector2(x-31.5,y-31.5)
    var t: String = tiles[i]
    var angle := _rand(0,TAU)
    match t:
        "water":
            var banks := 0
            for j in range(4):
                var shift: Vector2i = AXES[j]
                if _tile(x-shift.x,y-shift.y) in ["water","bridge"]: continue
                if not river: _place(_variant("Shore"),point-Vector2(shift)*.5,j*PI*.5)
                banks += 1
            if banks==0 and rng.randf()<.171: _place(_variant("Eddy"),point)
            return
        "bridge": return
        "road":
            if rng.randf()<.281: _place(_variant("Crack"),point+_jitter(.24),angle,_rand(.61,1.29))
            return
        "rock":
            if occupied.has(i): return
            var edge := x==0 or y==0 or x==63 or y==63
            var inner := 0
            for axis in AXES:
                if _tile(x+axis.x,y+axis.y)=="rock": inner += 1
            var size := _rand(.727,1.095)+.061*inner
            if canyon and x>=28 and x<=34: size *= 1.28
            if edge: size = _rand(.816,1.19)
            _place(_variant("Cliff" if canyon else "Granite"),point+_jitter(.072),
                rng.randi_range(0,3)*PI*.5+_rand(-.13,.13),_rand(.901,1.051),size)
            if not edge and rng.randf()<.47:
                _place(_variant("Talus" if canyon else "Verge"),point+_jitter(.685),angle)
            return
        "wall","barricade":
            var key: String
            if t=="wall":
                var a := 1 if _tile(x+1,y)==t else (-1 if _tile(x-1,y)==t else 0)
                var b := 1 if _tile(x,y+1)==t else (-1 if _tile(x,y-1)==t else 0)
                if a!=0 and b!=0:
                    key = "Corner"+str(rng.randi_range(0,1))
                    angle = atan2(b,a)-PI*.25
                else:
                    key = _variant("Wall")
                    angle = PI*.5 if b else 0.
            else:
                key = "Crate" if rng.randf()<.46 else ("Drums" if canyon else "Bale")
                if not canyon and x==35 and y in [28,29,34,35]: key="Bale"
                if not canyon and y==35 and x in [23,24]: key="Crate"
                angle = rng.randi_range(0,3)*PI*.5+_rand(-.054,.054)
            cover[i] = _unique(key,point,angle)
        "forest":
            var count := 0
            for axis in AXES:
                if _tile(x+axis.x,y+axis.y)=="forest": count+=1
            var tall := count<2 or (x+y)%2==0 or rng.randf()<.13
            var s := _rand(.833,1.211) if tall else _rand(.365,.673)
            _place(_variant("Juniper" if canyon else "Oak"),point+_jitter(.205),angle,s)
        "groundA":
            if rng.randf()<.14: _place(_variant("Crack"),point,angle)
            if rng.randf()<.16: _place(_variant("Talus" if canyon else "Verge"),point,angle,.633)
            return
        "mud":
            if rng.randf()<.88: return
    if canyon and rng.randf()<.076:
        _place("Agave",point+_jitter(.32),angle,_rand(.49,1.18))
    if rng.randf() < (.516 if canyon else .909):
        _place(_variant("Straw" if canyon else "Flowers"),point+_jitter(.39),angle,_rand(.675,1.289))
    if rng.randf()<.262:
        _place(_variant("Talus" if canyon else "Verge"),point+_jitter(.386),angle,_rand(.61,1.39))

# One draw per material and mesh. Refill the nearby instances only on crossing a
# five-tile boundary. The farthest corners of the camera are inside the margin.
func _assemble() -> void:
    var counts := {}
    for piece in placements.values():
        for key in piece: counts[key] = counts.get(key,0)+piece[key].size()
    for key in counts:
        var arrays := []
        for src: MeshInstance3D in specimens[key].find_children("*","MeshInstance3D",true,false):
            var node := MultiMeshInstance3D.new()
            var mm := MultiMesh.new()
            mm.transform_format = MultiMesh.TRANSFORM_3D
            mm.mesh = src.mesh
            mm.instance_count = counts[key]
            mm.visible_instance_count = 0
            node.multimesh = mm
            node.material_override = src.material_override
            node.cast_shadow = src.cast_shadow
            add_child(node)
            arrays.append(mm)
        batches[key] = arrays

func center_on(p: Vector2,span: float,aspect: float) -> void:
    var anchor := Vector2i((p/BLOCK).floor())
    var reach := ceili((span*.5*sqrt(1.+pow(1./(.732*aspect),2.))+2.8)/BLOCK)
    if sector==anchor and radius==reach: return
    sector = anchor
    radius = reach
    var local := {}
    for key in placements:
        if abs(key.x-anchor.x)>reach or abs(key.y-anchor.y)>reach: continue
        var region: Dictionary = placements[key]
        for label in region:
            if not local.has(label): local[label] = []
            local[label].append_array(region[label])
    for label in batches:
        var transforms: Array = local.get(label,[])
        for mm: MultiMesh in batches[label]:
            for i in range(transforms.size()):
                mm.set_instance_transform(i,transforms[i])
            mm.visible_instance_count = transforms.size()
