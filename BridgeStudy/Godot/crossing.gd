extends Node3D
## The Crossing. Keyboard and mouse input is submitted to the unmodified Swift tick loop.
const Valley = preload("res://valley.gd")
const Link = preload("res://link.gd")
const Sights = preload("res://sights.gd")
const Effects = preload("res://range_effects.gd")

var field := Valley.new()
var link := Link.new()
var sights := Sights.new()
var effects := Effects.new()
var fixture: Node
var snapshot: Dictionary = {}
var rules: Dictionary = {}
var by_model: Dictionary = {}
var held := {}
var me := 1
var duel := false
var region := "river"
var lane := 1
var round_id := 0
var requested_variant := ""
var map_open := false
var choice := 1
var inspecting := false
var paused := false
var help := false
var focused := true
var show_aim := false
var cursor := Vector2.ZERO
var fire := false
var pending := false
var input_elapsed := 0.0
var mask := PackedByteArray()
var restart_time := 0.0
var failure := ""
var ready_to_play := false
var snap_camera := true

func _ready() -> void:
    get_window().min_size = Vector2i(810,520)
    add_child(field)
    field.visible = false
    effects.field = field
    add_child(effects)
    sights.game = self
    add_child(sights)
    sights.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    link.frame_received.connect(_consume)
    link.disconnected.connect(func(reason): failure = reason)
    link.start()
    if OS.has_feature("editor") and OS.has_environment("CROSSING_CAPTURE_DIR"):
        fixture = load("res://probe.gd").new()
        add_child(fixture)
    get_window().focus_entered.connect(func(): _focus(true))
    get_window().focus_exited.connect(func(): _focus(false))
    get_tree().auto_accept_quit = false

func _focus(value: bool) -> void:
    if fixture: return
    focused = value
    _activity()

func _activity() -> void:
    held.clear()
    show_aim = false
    fire = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    link.send({"type":"activity","focused":focused,"paused":paused or help or map_open or pending})
    effects.set_muted(not focused or paused or help or map_open or pending)

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST:
        _leave()

func _leave() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    link.send({"type":"leave"})
    get_tree().quit()

func _input(event: InputEvent) -> void:
    if fixture and event.device != 7891: return
    controls(event)

func controls(event: InputEvent) -> void:
    if map_open and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
        sights.chart.marker=Vector2.INF
        return
    if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
        if ready_to_play and focused and not pending and not help and not paused:
            if sights.chart.click(self,event.position): return
    if event is InputEventKey:
        if event.echo: return
        var k: Key = event.keycode if event.keycode else event.physical_keycode
        if not event.pressed:
            held.erase(k)
            return
        if k == KEY_ESCAPE:
            if map_open:
                toggle_map()
            elif help or paused:
                paused = false
                help = false
                _activity()
            else: _leave()
            return
        if not ready_to_play or pending: return
        if k==KEY_M:
            toggle_map()
            return
        if k in [KEY_1,KEY_2,KEY_3]:
            change_field(["river","canyon","crossing"][int(k)-int(KEY_1)])
            return
        if map_open:
            var count: int = field.sites[region].routes.size()
            if k==KEY_UP or k==KEY_W: choice = posmod(choice-1,count)
            if k==KEY_DOWN or k==KEY_S: choice = (choice+1)%count
            if k==KEY_ENTER or k==KEY_KP_ENTER: deploy(choice)
            return
        if k == KEY_H or k == KEY_F1:
            help = not help
            _activity()
            return
        if k == KEY_P:
            paused = not paused
            help = false
            _activity()
            return
        if paused or help: return
        match k:
            KEY_N:
                if region!="crossing": deploy((lane+1)%3)
            KEY_B: reset(me,not duel)
            KEY_TAB: reset(3-me,duel)
            KEY_R: reset(me,duel)
            KEY_F:
                inspecting = not inspecting
                Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if inspecting or show_aim else Input.MOUSE_MODE_VISIBLE
            KEY_SPACE: fire = true
            KEY_Q, KEY_E:
                held[k] = true
                show_aim = false
                Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
            KEY_MINUS: zoom(2.0)
            KEY_EQUAL, KEY_PLUS: zoom(-2.0)
            KEY_0: field.magnification = 24.0
            _: held[k] = true
    elif ready_to_play and not pending and not paused and not help and not map_open and focused:
        if event is InputEventMouseMotion:
            cursor = event.position
            if not inspecting and sights.chart.small_button.has_point(cursor):
                show_aim = false
                Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
                return
            if event.relative.length_squared() > .01:
                show_aim = true
                Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
        elif event is InputEventMouseButton and event.pressed:
            match event.button_index:
                MOUSE_BUTTON_WHEEL_UP: zoom(-1.75)
                MOUSE_BUTTON_WHEEL_DOWN: zoom(1.75)
                MOUSE_BUTTON_LEFT:
                    show_aim = true
                    cursor = event.position
                    fire = true
                    Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

func zoom(step: float) -> void:
    field.magnification = clampf(field.magnification+step,15.0,32.0)

func toggle_map() -> void:
    map_open = not map_open
    help = false
    paused = false
    choice = lane
    _activity()

func change_field(code: String) -> void:
    reset(me,duel,code,0 if code=="crossing" else 1)

func deploy(start: int) -> void:
    reset(me,duel,region,start)

func reset(model: int, fight: bool, site := "", start := -1) -> void:
    if pending: return
    pending = true
    restart_time = 0.0
    map_open = false
    help = false
    paused = false
    requested_variant = "%s/%d/%s/%s" % [region if site=="" else site,lane if start<0 else start,
        "juggernaut" if model==2 else "vanguard","duel" if fight else "range"]
    # Freeze until the new round's complete grid and private mask have both arrived.
    _activity()
    link.send({"type":"crossing","lessonAction":requested_variant})

static func point(data: Dictionary) -> Vector2:
    return Vector2(data.x,data.y)-Valley.ORIGIN

static func forward(bearing: float) -> Vector2:
    return Vector2(-sin(bearing),cos(bearing))

func requested() -> Vector2:
    # Pick at the midpoint of the hull. A click on its roof shouldn't land beyond the target.
    var projected := field.ground(cursor)
    var to_deck := field.ground(field.screen(Vector2.ZERO,.48))
    return projected - to_deck

func _consume(frame: Dictionary) -> void:
    var state: Dictionary = frame.snapshot
    var serial := int(frame.studyRound)
    if serial<round_id: return
    if pending and (serial<=round_id or frame.studyVariant!=requested_variant): return
    if serial>round_id:
        if frame.get("fog")==null or frame.get("terrain")==null: return
        var code: PackedStringArray = frame.studyVariant.split("/")
        region = code[0]
        lane = int(code[1])
        me = 2 if code[2]=="juggernaut" else 1
        duel = code[3]=="duel"
        round_id = serial
        sights.chart.marker=Vector2.INF
        by_model.clear()
        effects.clear()
        field.load_field(region,frame.terrain)
        snap_camera = true
        pending = false
        if ready_to_play: _activity()
    if frame.get("fog") != null:
        mask = Marshalls.base64_to_raw(frame.fog)
        field.set_mask(mask)
        if frame.get("terrain")==null: sights.chart.remember(mask)
    if frame.get("terrain") != null:
        field.update_terrain(frame.terrain)
        sights.chart.refresh(self)
    if mask.size()!=4096: return
    var previous := by_model
    by_model = {}
    snapshot = state
    rules = frame.matchRules
    for tank in state.tanks:
        var id := int(tank.playerIndex)
        if id<=2: id = 1 if tank.tankClass=="medium" else 2
        var vehicle: Dictionary = field.vehicles[id]
        by_model[id] = tank
        if not previous.has(id) or snap_camera or previous[id].respawnTicksRemaining > 0:
            vehicle.position = point(tank.position)
            vehicle.hull_angle = tank.bodyAngle
            vehicle.turret_angle = tank.turretAngle
        if previous.has(id):
            var old: Dictionary = previous[id]
            if tank.reloadTicksRemaining > old.reloadTicksRemaining:
                effects.cannon(id)
            elif old.reloadTicksRemaining > 0 and tank.reloadTicksRemaining == 0 and id == me and tank.health > 0:
                effects.play("reload-ready",-10.0)
            if tank.health < old.health:
                vehicle.damage = .63
    for id in field.vehicles:
        var available: bool = by_model.has(id) and by_model[id].health > 0 and by_model[id].respawnTicksRemaining <= 0
        if field.vehicles[id].root.visible != available:
            field.vehicles[id].root.visible = available
            field.pose(id)
    if by_model.has(me):
        field.visible = true
        if not ready_to_play:
            ready_to_play = true
            _activity()
    effects.ingest(state,mask)

func _process(dt: float) -> void:
    link.poll(dt)
    if fixture: fixture.step(dt,self)
    if pending:
        restart_time += dt
        if restart_time > 5.0:
            failure = "The field did not restart."
    if ready_to_play and not pending and by_model.has(me) and failure.is_empty():
        if not paused and not help and not map_open and focused:
            _animate(dt)
            input_elapsed += dt
            if not pending and (input_elapsed >= .022 or fire):
                input_elapsed = 0.0
                _drive()
        effects.animate(dt,me,by_model,mask)
    sights.queue_redraw()

func _animate(dt: float) -> void:
    var weight := 1.0-exp(-dt*26.0)
    for id in by_model:
        var tank: Dictionary = by_model[id]
        var v: Dictionary = field.vehicles[id]
        var at := point(tank.position)
        var old: Vector2 = v.position
        v.position = old.lerp(at,weight)
        v.hull_angle = lerp_angle(v.hull_angle,tank.bodyAngle,weight)
        v.turret_angle = lerp_angle(v.turret_angle,tank.turretAngle,weight)
        v.shot = maxf(0.,v.shot-3.52*dt)
        v.damage = maxf(0.,v.damage-4.7*dt)
        v.phase = fmod(v.phase+tank.currentSpeed*dt*81.7,TAU)
        field.pose(id)
        if id == me:
            effects.tracks(me,v.position,v.hull_angle,tank.currentSpeed)
    field.follow(field.vehicles[me].position,dt,snap_camera)
    snap_camera = false

func axis(positive: Key, negative: Key) -> float:
    return float(held.has(positive))-float(held.has(negative))

func _drive() -> void:
    var aim := Vector2.ZERO
    if show_aim:
        aim = (requested()-point(by_model[me].position)).normalized()
    var throttle := clampf(axis(KEY_W,KEY_S)+axis(KEY_UP,KEY_DOWN),-1.,1.)
    var turn := clampf(axis(KEY_A,KEY_D)+axis(KEY_LEFT,KEY_RIGHT),-1.,1.)
    var command := {"move":{"x":0,"y":0},"aim":{"x":aim.x,"y":aim.y},
        "throttle":throttle,"hullTurn":turn,"turretTurn":axis(KEY_Q,KEY_E),
        "firing":fire,"abilityActivated":false,"dropMine":false}
    link.send({"type":"input","inputGeneration":link.generation,"input":command})
    fire = false
