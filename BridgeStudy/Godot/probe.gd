extends Node
## Opt-in graphical acceptance. Uses normal commands through the signed app and real Swift host.
var output := OS.get_environment("CROSSING_CAPTURE_DIR")
var age := 0.0
var phase := "open"
var total := 0.0
var seen := {}
var results := {}
var fired_at := 0
var film := OS.has_environment("CROSSING_RECORD")
var saved := 0
var record_start := 0
var recorded_times := PackedInt64Array()
var pending_writes: Array[int] = []
var sound := AudioEffectRecord.new()
var last_stamp := 0
var finished := false
var times := []
var paused_tick := -1
var patrol := OS.has_environment("CROSSING_PATROL")
var entry_round := 0
var last_aim_tick := -100

func _ready() -> void:
    DirAccess.make_dir_recursive_absolute(output)
    if film:
        DirAccess.make_dir_recursive_absolute(output+"/reel")
        # Only the engine's own master mix is recorded.
        AudioServer.add_bus_effect(0,sound)
        get_window().size = Vector2i(1920,1200)
    elif OS.has_environment("CROSSING_SMALL"):
        get_window().size = Vector2i(1260,788)

func _key(game, code: Key, pressed := true) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = pressed
    event.device = 7891
    Input.parse_input_event(event)

func _target(game) -> void:
    var event := InputEventMouseMotion.new()
    event.position = game.field.screen(game.field.vehicles[3-game.me].position,.48)
    event.relative = Vector2(2,1)
    event.device = 7891
    Input.parse_input_event(event)

func _sighted(game,tank: Dictionary,target: Dictionary) -> bool:
    if target.is_empty(): return false
    var contact: Vector2 = game.point(target.position)
    var direction: Vector2 = (contact-game.point(tank.position)).normalized()
    var error: float = absf(game.forward(tank.turretAngle).angle_to(direction))
    var offset: float = game.requested().distance_to(contact)
    if age>.38 and (not game.show_aim or offset>.08):
        if int(game.snapshot.tick)-last_aim_tick>=4:
            last_aim_tick = game.snapshot.tick
            print("Study · reacquire ",tank.tankClass," · active ",game.show_aim,
                " · screen ",game.cursor," · target ",contact," · requested ",game.requested()," · error ",error)
            _target(game)
    if game.show_aim and error<.014 and offset<.08:
        results[tank.tankClass+"_aim_error_deg"] = rad_to_deg(error)
        return true
    return false

func _shoot(game) -> void:
    var event := InputEventMouseButton.new()
    event.position = game.cursor
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.device = 7891
    Input.parse_input_event(event)

func _capture(name_tag: String) -> void:
    if seen.has(name_tag): return
    seen[name_tag] = true
    await RenderingServer.frame_post_draw
    var frame := get_viewport().get_texture().get_image()
    pending_writes.append(WorkerThreadPool.add_task(func(): frame.save_png(output+"/"+name_tag+".png")))

func _record(name_tag: String) -> void:
    await RenderingServer.frame_post_draw
    var frame := get_viewport().get_texture().get_image()
    pending_writes.append(WorkerThreadPool.add_task(func(): frame.save_jpg(name_tag,.962)))

func _next(next: String) -> void:
    print("Study · ",phase,"   ",snappedf(age,.01)," s")
    phase = next
    age = 0.

func _finish(game, ok: bool, reason := "") -> void:
    finished = true
    # A recording may still be waiting for this frame's rendering callback.
    await RenderingServer.frame_post_draw
    results["ok"] = ok
    results["reason"] = reason
    results["stage"] = phase
    results["recorded"] = saved
    if film and sound.is_recording_active():
        sound.set_recording_active(false)
        var mix := sound.get_recording()
        mix.save_to_wav(output+"/crossing.wav")
        var frames := FileAccess.open(output+"/timing.json",FileAccess.WRITE)
        frames.store_string(JSON.stringify(Array(recorded_times)))
        frames.close()
        AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
    for work in pending_writes:
        WorkerThreadPool.wait_for_task_completion(work)
    results["frames"] = times.size()
    if times.size() > 0:
        times.sort()
        results["median_ms"] = times[floori(times.size()*.5)]*.001
        results["p95_ms"] = times[floori(times.size()*.95)]*.001
    var file := FileAccess.open(output+"/result.json",FileAccess.WRITE)
    file.store_string(JSON.stringify(results,"  "))
    file.close()
    print("Study · ",results)
    game._leave()

func step(dt: float,game) -> void:
    if finished: return
    total += dt
    if not game.failure.is_empty() or total>(112. if patrol else 72.) or age>(43. if patrol else 15.):
        _finish(game,false,"Timeout or transport issue · "+game.failure)
        return
    if not game.ready_to_play or game.pending or not game.by_model.has(game.me): return
    var stamp := Time.get_ticks_usec()
    if last_stamp>0 and total>1.5: times.append(stamp-last_stamp)
    last_stamp = stamp
    if film and total>.247:
        if record_start == 0:
            record_start = stamp
            sound.set_recording_active(true)
        var elapsed := stamp-record_start
        if saved == 0 or elapsed >= (recorded_times[-1]+23400):
            recorded_times.append(elapsed)
            _record(output+"/reel/%05d.jpg" % saved)
            saved += 1
    age += dt
    var t: Dictionary = game.by_model[game.me]
    var target: Dictionary = game.by_model.get(3-game.me,{})
    var tick := int(game.snapshot.tick)
    if fired_at>0 and t.reloadTicksRemaining==0 and not results.has("medium_reload_ticks_observed"):
        results["medium_reload_ticks_observed"] = tick-fired_at
    match phase:
        "open":
            if game.region!="river" or game.lane!=1 or game.by_model.size()!=2 or game.field.vehicles[3].root.visible:
                _finish(game,false,"Wrong field or visible hidden opponent")
                return
            if age>.31: _capture("range")
            if age>.63:
                if target.is_empty() or t.tankClass != "medium" or target.tankClass != "heavy":
                    _finish(game,false,"Unexpected opening roster")
                    return
                results["opening"] = [t.tankClass,target.tankClass]
                _key(game,KEY_F)
                _next("clean")
        "clean":
            if age>.18: _capture("crossing")
            if age>(3.15 if film else .87):
                _key(game,KEY_F)
                _target(game)
                _next("aim")
        "aim":
            if age>.13: _capture("traverse")
            if _sighted(game,t,target) and age>1.45:
                _shoot(game)
                _next("hit")
        "hit":
            if t.reloadTicksRemaining>0 and fired_at == 0:
                fired_at = tick
                results["medium_start_ticks"] = t.reloadTicksRemaining
                _capture("shot")
            if not target.is_empty() and target.health<target.maxHealth:
                _capture("impact")
                results["hit"] = target.maxHealth-target.health
                if age>1.20:
                    _capture("reload")
                    _key(game,KEY_W)
                    _next("drive")
        "drive":
            _target(game)
            if t.position.x-32. > -2.1: _capture("approach")
            if t.position.x-32. > -1.21:
                _key(game,KEY_W,false)
                _next("stop")
        "stop":
            if age>1.6:
                results["stopped_x"] = t.position.x-32.
                _capture("on-bridge")
            if t.reloadTicksRemaining==0 and age>1.95:
                _key(game,KEY_A)
                _next("turn")
        "turn":
            if age>.94:
                _key(game,KEY_A,false)
                results["heading_after_steer"] = t.bodyAngle
                _key(game,KEY_H)
                _next("help")
        "help":
            if age>.27: _capture("controls")
            if age>(2.16 if film else .81):
                _key(game,KEY_H)
                _key(game,KEY_TAB)
                _next("heavy")
        "heavy":
            if age>.51 and t.tankClass=="heavy":
                _capture("juggernaut")
                last_aim_tick = -100
                _target(game)
                _next("train")
        "train":
            if age>.82: _capture("heavy-aim")
            if _sighted(game,t,target) and age>1.41:
                _key(game,KEY_SPACE)
                _next("heavy-round")
        "heavy-round":
            if t.reloadTicksRemaining>0 and not results.has("heavy_start_ticks"):
                results["heavy_start_ticks"] = t.reloadTicksRemaining
                _capture("heavy-round")
                print("Study · shot at ",tick," · barrel ",t.turretAngle," · path ",game.snapshot.projectiles)
            if age>1.35 and not target.is_empty() and target.health<target.maxHealth:
                results["heavy_hit"] = target.maxHealth-target.health
                _capture("heavy-impact")
                _key(game,KEY_B)
                _next("duel")
        "duel":
            if not target.is_empty() and target.playerKind=="bot":
                results["duel"] = true
                if age>2.1: _capture("duel")
                if film and age>2.4:
                    _target(game)
                    if age>4.9 and not seen.has("last"):
                        seen["last"] = true
                        _shoot(game)
                if age>(6.85 if film else 3.7):
                    _key(game,KEY_R)
                    _next("restart")
        "restart":
            if age>.68 and tick<90 and t.health==t.maxHealth:
                results["reset"] = true
                _key(game,KEY_B)
                _next("quiet")
        "quiet":
            if age>.314 and not game.duel:
                _key(game,KEY_TAB)
                _next("medium")
        "medium":
            if age>.31 and game.me==1:
                _key(game,KEY_M)
                _next("map")
        "map":
            if game.map_open and age>.369:
                if paused_tick<0: paused_tick = tick
                _capture("river-map")
                if tick!=paused_tick:
                    _finish(game,false,"Simulation continued while map was open")
                    return
                if age>1.16:
                    results["paused_map"]=true
                    _tap(game.sights.chart._point(Vector2(27.,47.5)))
                    entry_round = game.round_id
                    _next("marked")
        "marked":
            if age>.219 and game.sights.chart.marker.is_finite():
                _capture("bearing-map")
                if age>.544:
                    results["marker"]=true
                    _key(game,KEY_M)
                    _next("flank")
        "flank":
            if game.round_id!=entry_round or t.reloadTicksRemaining>0 or game.map_open and age>.3:
                _finish(game,false,"Chart restarted or fired when placing marker")
                return
            if age>.281: _capture("bearing")
            if age>.623:
                if patrol:
                    _key(game,KEY_A)
                    _next("pivot")
                else:
                    _key(game,KEY_M)
                    _next("reopen")
        "pivot":
            if float(t.bodyAngle) > -.012:
                _key(game,KEY_A,false)
                _key(game,KEY_W)
                _next("patrol")
        "patrol":
            if game.round_id!=entry_round:
                _finish(game,false,"Unexpected round change on patrol")
                return
            var path := Vector2(27.0,47.5)-Vector2(t.position.x,t.position.y)
            var diff := wrapf(atan2(-path.x,path.y)-t.bodyAngle,-PI,PI)
            if path.length()>.71:
                if diff>.042 and not game.held.has(KEY_A): _key(game,KEY_A)
                if diff<-.042 and not game.held.has(KEY_D): _key(game,KEY_D)
                if diff<=.042 and game.held.has(KEY_A): _key(game,KEY_A,false)
                if diff>=-.042 and game.held.has(KEY_D): _key(game,KEY_D,false)
            if t.position.y>35.5: _capture("upstream")
            if t.position.y>40.7: _capture("bend")
            if t.position.y>45.: _capture("woods")
            if t.position.y>47.09:
                _key(game,KEY_W,false)
                _key(game,KEY_D,false)
                _key(game,KEY_A,false)
                _next("arrive")
        "arrive":
            if age>1.09:
                if not game.by_model.has(3) or game.by_model.has(2) or game.sights.chart.marker.is_finite():
                    _finish(game,false,"Incorrect sight or marker after travelling up the bank")
                    return
                _capture("mill-flank")
                results["patrol_distance"]=t.position.y-31.52
                results["sighted_gold"]=true
                if age>2.05:
                    _key(game,KEY_M)
                    _next("reopen")
        "reopen":
            if game.map_open and age>.312:
                _capture("map-after-drive")
                _key(game,KEY_UP)
                _key(game,KEY_ENTER)
                _next("mill")
        "mill":
            if _arrived(game,"river",0,t,age):
                _capture("river-mill")
                if age>1.36:
                    _key(game,KEY_M)
                    _next("orchard-select")
        "orchard-select":
            if game.map_open and age>.251:
                _tap(game.sights.chart.route_buttons[2].get_center())
                _next("orchard")
        "orchard":
            if _arrived(game,"river",2,t,age):
                _capture("river-orchard")
                if age>1.13:
                    _key(game,KEY_2)
                    _next("canyon")
        "canyon":
            if _arrived(game,"canyon",1,t,age):
                _capture("canyon-center")
                if age>.97:
                    _tap(game.sights.chart.small_button.get_center())
                    _next("canyon-map")
        "canyon-map":
            if game.map_open and age>.259:
                _capture("canyon-map")
                if age>.99:
                    _key(game,KEY_ESCAPE)
                    _key(game,KEY_N)
                    _next("mine")
        "mine":
            if _arrived(game,"canyon",2,t,age):
                _capture("canyon-mine")
                if age>1.15:
                    _key(game,KEY_N)
                    _next("works")
        "works":
            if _arrived(game,"canyon",0,t,age):
                _capture("canyon-works")
                if age>1.21:
                    _key(game,KEY_B)
                    _next("fight")
        "fight":
            if age>.612 and game.duel and target.get("playerKind","")=="bot":
                _capture("canyon-skirmish")
                if age>1.89:
                    _key(game,KEY_3)
                    _next("original")
        "original":
            if age>.395 and game.region=="crossing" and game.duel and game.field.large==null:
                _capture("original")
                if age>.771:
                    _key(game,KEY_1)
                    _next("return")
        "return":
            if age>.553 and game.region=="river" and game.lane==1 and game.duel:
                results["rounds"]=game.round_id
                results["all_routes"]=true
                _finish(game,true)

func _tap(p: Vector2) -> void:
    var event := InputEventMouseButton.new()
    event.position = p
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.device = 7891
    Input.parse_input_event(event)

func _arrived(game,region: String,route: int,tank: Dictionary,wait: float) -> bool:
    if wait<.382 or game.region!=region or game.lane!=route or game.map_open: return false
    var site: Dictionary = game.field.sites[region].routes[route]
    if game.by_model.size()!=2 or tank.reloadTicksRemaining!=0 or game.duel or tank.tankClass!="medium":
        _finish(game,false,"Wrong roster or unintended shot after deployment")
        return false
    return absf(tank.position.x-(site.x-4.05))<.05 and absf(tank.position.y-(site.y-.48))<.05
