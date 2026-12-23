extends Node3D
## The renderer reacts to visible snapshots only. No damage or contact queries are local.
const Valley = preload("res://valley.gd")

var field: Valley
var audio := {}
var engine: AudioStreamPlayer
var chains: AudioStreamPlayer
var muted := false
var decals := MultiMesh.new()
var cursor := 0
var trail := Vector2.INF
var shells := {}
var impacts := {}
var bursts: Array[Dictionary] = []
var soot := QuadMesh.new()
var tracer := BoxMesh.new()
var dust_cooldown := 0.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
    rng.seed = 16415
    var vapor := ShaderMaterial.new()
    vapor.shader = preload("res://shaders/vapor.gdshader")
    soot.material = vapor
    var shine := StandardMaterial3D.new()
    shine.albedo_color = Color("ffdc84")
    shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    shine.emission_enabled = true
    shine.emission = Color("ff982e")
    shine.emission_energy_multiplier = 3.
    tracer.material = shine
    var tread := BoxMesh.new()
    var earth := StandardMaterial3D.new()
    earth.albedo_color = Color("53412f")
    earth.roughness = .99
    tread.material = earth
    tread.size = Vector3(.21,.003,.052)
    var node := MultiMeshInstance3D.new()
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    decals.transform_format = MultiMesh.TRANSFORM_3D
    decals.mesh = tread
    decals.instance_count = 360
    decals.visible_instance_count = 0
    node.multimesh = decals
    add_child(node)
    for key in ["reload-ready","explosion","impact-steel","impact-stone","shot-medium","shot-heavy","tracks-loop","diesel-loop"]:
        audio[key] = load("res://assets/audio/"+key+".wav")
    engine = _loop("diesel-loop")
    chains = _loop("tracks-loop")

func _loop(name_key: String) -> AudioStreamPlayer:
    var sound := AudioStreamPlayer.new()
    var track: AudioStreamWAV = audio[name_key].duplicate()
    track.loop_mode = AudioStreamWAV.LOOP_FORWARD
    track.loop_begin = 0
    track.loop_end = int(track.get_length() * track.mix_rate)
    sound.stream = track
    sound.volume_db = -70
    add_child(sound)
    sound.play()
    return sound

func set_muted(value: bool) -> void:
    muted = value
    for child in get_children():
        if child is AudioStreamPlayer:
            child.stream_paused = value

func play(key: String, db: float) -> void:
    if muted: return
    var sound := AudioStreamPlayer.new()
    sound.stream = audio[key]
    sound.volume_db = db
    add_child(sound)
    sound.finished.connect(sound.queue_free)
    sound.play()

func clear() -> void:
    for shell in shells.values(): shell.node.queue_free()
    shells.clear()
    impacts.clear()
    for part in bursts: part.node.queue_free()
    bursts.clear()
    decals.visible_instance_count = 0
    trail = Vector2.INF
    cursor = 0
    for v in field.vehicles.values():
        v.shot = 0.
        v.damage = 0.

func _mesh(mesh: Mesh, p: Vector3) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    item.mesh = mesh
    item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    item.position = p
    add_child(item)
    return item

func _puff(p: Vector3, velocity: Vector3, life: float, width: float, color: Color) -> void:
    var cloud := _mesh(soot,p)
    cloud.set_instance_shader_parameter("seed",rng.randf()*46.)
    cloud.set_instance_shader_parameter("shade",color)
    cloud.scale = Vector3.ONE*width*.34
    bursts.append({"node":cloud,"velocity":velocity,"life":life,"age":0.,"width":width,"color":color,"kind":"smoke"})

func _flash(p: Vector3, full: bool) -> void:
    var light := OmniLight3D.new()
    light.position = p
    light.light_color = Color("ffae43")
    light.omni_range = 3.66 if full else 1.99
    light.light_energy = 9.
    add_child(light)
    bursts.append({"node":light,"life":.164,"age":0.,"kind":"lamp"})
    _puff(p,Vector3.UP*.11,.145,2.14 if full else 1.48,Color(2.,1.15,.5,1.0))
    for i in range(21 if full else 12):
        var v := Vector3(rng.randf_range(-1.,1.),rng.randf_range(.35,1.7),rng.randf_range(-1.,1.))*rng.randf_range(1.2,3.1)
        var spark := _mesh(tracer,p)
        spark.look_at(p+v)
        spark.scale = Vector3(.018,.013,.157)
        bursts.append({"node":spark,"velocity":v,"age":0.,"life":rng.randf_range(.11,.54),"kind":"spark"})

func cannon(id: int) -> void:
    var v: Dictionary = field.vehicles[id]
    var ahead := Vector3.FORWARD.rotated(Vector3.UP,v.turret_angle)
    var muzzle: Vector3 = v.root.position+Vector3.UP*.785+v.length*ahead
    v.shot = 1.
    play("shot-medium" if id%2==1 else "shot-heavy",-5.)
    _flash(muzzle,false)
    for j in range(7):
        var velocity := ahead*rng.randf_range(.49,1.68)+Vector3.UP*.49
        velocity += Vector3(rng.randf_range(-.31,.31),.18,rng.randf_range(-.34,.34))
        _puff(muzzle,velocity,rng.randf_range(.54,1.49),rng.randf_range(.65,1.11),Color(.72,.671,.57,.48))

func tracks(model: int, pos: Vector2, angle: float, speed: float) -> void:
    if absf(speed) < .018: return
    if trail == Vector2.INF or trail.distance_to(pos) > .9:
        trail = pos
        return
    if trail.distance_to(pos) < .097: return
    trail = pos
    var span := .443 if model==1 else .505
    var base := Valley.space(pos)
    var aft := Vector3.BACK.rotated(Vector3.UP,angle)*signf(speed)*(.721 if model==1 else .829)
    for side in [-1.,1.]:
        var foot: Vector3 = base+aft+Vector3.RIGHT.rotated(Vector3.UP,angle)*span*side
        if not field.on_soil(foot): continue
        var transform3 := Transform3D(Basis(Vector3.UP,angle),foot+Vector3.UP*.004)
        decals.set_instance_transform(cursor,transform3)
        cursor = (cursor+1)%decals.instance_count
        decals.visible_instance_count = mini(decals.instance_count,decals.visible_instance_count+1)
        if dust_cooldown <= .0:
            _puff(foot,Vector3(.061,.204,-.048),.71,.67,Color(.719,.539,.321,.238))
            dust_cooldown = .112

func ingest(state: Dictionary, mask: PackedByteArray) -> void:
    var live := {}
    for item in state.projectiles:
        var id := int(item.id)
        var p := Vector3(item.position.x-32,.737,32-item.position.y)
        var dir := Vector3(item.velocity.x,0,-item.velocity.y)
        if not _allowed(p,mask): continue
        if not shells.has(id):
            var slug := _mesh(tracer,p)
            slug.look_at(p+dir)
            slug.scale = Vector3(.057,.057,.58)
            shells[id] = {"node":slug,"target":p}
        shells[id].target = p
        live[id] = true
    for id in shells.keys():
        if not live.has(id):
            shells[id].node.queue_free()
            shells.erase(id)
    var seen := {}
    for impact in state.impacts:
        var id := int(impact.id)
        seen[id] = true
        if impacts.has(id): continue
        var fatal: bool = impact.type in ["explosion","mineDetonation","artillery"]
        var armor: bool = impact.get("material","") == "armor"
        var p := Vector3(impact.position.x-32,.588 if armor else .314,32-impact.position.y)
        if not _allowed(p,mask): continue
        play("explosion" if fatal else ("impact-steel" if armor else "impact-stone"),-6. if fatal else -8.)
        _flash(p,fatal)
        for j in range(11 if fatal else 5):
            var v := Vector3(rng.randf_range(-.65,.65),rng.randf_range(.44,1.06),rng.randf_range(-.57,.61))
            _puff(p,v,2.21 if fatal else .81,1.68 if fatal else .98,Color(.282,.252,.215,.77))
    impacts = seen

func _allowed(at: Vector3, data: PackedByteArray) -> bool:
    var x := floori(32+at.x)
    var y := floori(32-at.z)
    return x>=0 and x<64 and y>=0 and y<64 and data[y*64+x] == 0

func animate(dt: float, me: int, tanks: Dictionary, mask: PackedByteArray) -> void:
    if muted: return
    var player: Dictionary = tanks[me]
    var load := minf(1.,absf(player.currentSpeed)*.61+(.33 if player.leftTrackDirection!=player.rightTrackDirection else 0.))
    engine.volume_db = lerpf(engine.volume_db,(-27.+6.*load) if player.health>0 else -72.,minf(1.,dt*9.))
    engine.pitch_scale = (.81 if me==2 else .96)+load*.32
    chains.volume_db = lerpf(chains.volume_db,-29.+load*8. if load>.041 and player.health>0 else -74.,minf(1.,dt*12.))
    chains.pitch_scale = .81+.48*load
    dust_cooldown -= dt
    for shell in shells.values():
        var node: MeshInstance3D = shell.node
        node.position = node.position.lerp(shell.target,1.-exp(-dt*38.))
        node.visible = _allowed(node.position,mask)
    for i in range(bursts.size()-1,-1,-1):
        var part := bursts[i]
        part.age += dt
        var t: float = part.age/part.life
        var node: Node3D = part.node
        if t >= 1. or not _allowed(node.position,mask):
            node.queue_free()
            bursts.remove_at(i)
            continue
        match part.kind:
            "smoke":
                node.position += dt*part.velocity
                node.scale = Vector3.ONE*part.width*(.34+1.26*t)
                var c: Color = part.color
                c.a *= (1.-t)*(1.-t)
                node.set_instance_shader_parameter("shade",c)
            "lamp": node.light_energy = 9.*(1.-t)*(1.-t)
            "spark":
                part.velocity.y -= 8.1*dt
                node.position += part.velocity*dt
                node.scale.z = .162*(1.-t)
