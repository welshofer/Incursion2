extends "res://sights.gd"
## Live match instruments. Reuse the study's map and projected gun sight.
## HUD settings, rebinding, training progress and the pause menu are owned by the host HUD.

const NAMES = {"light":"SCOUT","medium":"VANGUARD","heavy":"JUGGERNAUT"}
const ABILITIES = {"light":"SMOKE","medium":"RADAR","heavy":"ARTILLERY"}
var reload_fill := 0.
var hud_hidden := false
var chart_fog_dirty := false

func key(action: String) -> String:
    return game.hud.bindings.title(action).to_upper()

func _sync_chart_fog() -> void:
    if chart_fog_dirty:
        chart.remember(game.mask)
        chart_fog_dirty = false

func _draw() -> void:
    var preferred: float = maxf(.84,minf(size.x/1586.,size.y/850.))*game.hud.ui_scale
    units = minf(preferred,minf(size.x/1120.,size.y/668.))
    area = size / units
    chart.small_button = Rect2()
    if game.frame.is_empty() or game.pending:
        box(0,0,area.x,area.y,Color("101d24"))
        label("THE  CROSSING",area*.5,26,BRASS,true,true)
        label("Deploying…",area*.5+Vector2(0,46),17,PAPER,false,true)
        return
    if game.map_open:
        _sync_chart_fog()
        chart.overlay(self,game)
        return
    if game.paused or hud_hidden or not game.by_model.has(game.me):
        if not game.paused: _incoming()
        return
    var tank: Dictionary = game.by_model[game.me]
    var alive: bool = tank.health>0 and tank.respawnTicksRemaining<=0
    var hint: String = game.hud.targeting_status.text
    var show_hint: bool = game.inspecting or game.artillery_aim or (game.show_aim and hint.begins_with("OUT OF RANGE"))
    var hint_ink: Color = game.hud.targeting_status.modulate
    if not show_hint and not game.firing_hint.is_empty():
        hint=game.firing_hint
        hint_ink=BRASS
        show_hint=true
    var notice := Rect2()
    if alive and game.frame.get("winnerPlayerIndex")==null:
        if show_hint:
            notice = Rect2(area.x*.5-225,area.y-159,450,41)
        elif game.hud.effects_status.visible:
            var w := maxf(188.,float(game.hud.effects_status.text.length())*10.5+25)
            notice = Rect2(27.,area.y-149,w,34.)
    _equipment(tank,notice)
    if not game.inspecting:
        for id in game.by_model:
            var other: Dictionary = game.by_model[id]
            if id!=game.me and other.health>0 and other.respawnTicksRemaining<=0:
                _health(other,id)
        if alive:
            chart.bearing(self,game)
            if not game.artillery_aim:
                _bearing(tank)
            _combat_marks()
    _incoming()
    _orders(tank)
    if game.hud.show_map and game.region!="crossing":
        _sync_chart_fog()
        chart.small(self,game)
    _instruments(tank,alive)
    if game.feedback.needs_draw:
        RenderingServer.frame_post_draw.connect(_feedback_drawn,CONNECT_ONE_SHOT)
    if game.frame.get("winnerPlayerIndex")!=null:
        var winner := int(game.frame.winnerPlayerIndex)
        var outcome := "DRAW" if winner==0 else ("VICTORY" if winner==game.me else "DEFEAT")
        if game.duel:
            var swap: String = game.hud.bindings.shortcut(KEY_R,"SWITCH SIDES")
            outcome += "   ·   "+("ESC  FOR REMATCH" if swap.is_empty() else swap)
        _banner(outcome)
    elif not alive:
        _banner("RETURNING    %.1f s" % (tank.respawnTicksRemaining/30.))
    elif notice.has_area():
        plate(notice.position.x,notice.position.y,notice.size.x,notice.size.y)
        if show_hint:
            label(hint,Vector2(area.x*.5,area.y-132),15,hint_ink,true,true)
        else:
            label(game.hud.effects_status.text,Vector2(41,area.y-126),14,CYAN,true)

# The ring lives on the ground. Using the existing sight font for the
# countdown avoids a new 3D text pipeline on the first incoming strike.
func _warning(strike: Dictionary) -> Dictionary:
    var pos := Vector2(strike.targetPosition.x,strike.targetPosition.y)
    if not Rect2(0,0,64,64).has_point(pos): return {}
    if game.mask[floori(pos.y)*64+floori(pos.x)]!=0: return {}
    var ticks := int(strike.delayTicksRemaining)
    if ticks<=0: return {}
    return {"anchor":game.field.screen(pos-Vector2(32,32),.78),
        "ink":Color("ff8052" if ticks<=15 else "ffdc7d"),
        "text":"INCOMING %.1fs"%maxf(.1,ticks/30.)}

func _incoming() -> void:
    for strike in game.frame.get("artilleryStrikes",[]):
        var warning := _warning(strike)
        if warning.is_empty(): continue
        var at: Vector2 = warning.anchor/units
        if not Rect2(Vector2.ZERO,area).has_point(at): continue
        at.y += -60. if at.y>91. else 60.
        _hit_label(warning.text,at,warning.ink)

func _cover_stop(origin: Vector2, distance: float) -> Vector2:
    var stop: Vector2 = game.visible_cover
    return stop if stop.is_finite() and origin.distance_to(stop) <= distance else Vector2.INF

# Project each incoming arc from the local hull. Outgoing feedback stays by
# our own tank so it cannot act as a tracker after the rival breaks sight.
func _combat_marks() -> void:
    var marks = game.combat
    if marks.incoming.is_empty() and marks.outgoing.is_empty(): return
    var vehicle: Dictionary = game.field.vehicles[game.me]
    var at: Vector2 = vehicle.position
    var center: Vector2 = game.field.screen(at,.72)/units
    for mark in marks.incoming:
        if mark.kind!="hit": continue
        var arc := PackedVector2Array()
        for i in 13:
            var angle := float(vehicle.hull_angle)+float(mark.bearing)+(i-6)*.082
            arc.append(game.field.screen(at+game.forward(angle)*1.56,.24))
        draw_polyline(arc,SHADE,7.*units,true)
        draw_polyline(arc,RED,3.5*units,true)
    if not marks.incoming.is_empty():
        var latest: Dictionary = marks.incoming.back()
        var text := str(latest.zone)+" HIT" if latest.kind=="hit" else ("SHIELD" if latest.kind=="shield" else "BLAST")
        _hit_label(text,center+Vector2(0,73),CYAN if latest.kind=="shield" else RED)
    if not marks.outgoing.is_empty():
        var outgoing: Dictionary = marks.outgoing
        var text := str(outgoing.zone)+" ARMOR" if outgoing.kind=="strike" else str(outgoing.kind).to_upper()
        var ink := BRASS if outgoing.kind=="strike" else (RED if outgoing.kind=="blocked" else CYAN)
        _hit_label(text,center-Vector2(0,83),ink)

func _hit_label(text: String, at: Vector2, ink: Color) -> void:
    var w := maxf(82.,float(text.length())*9.+25.)
    at.x = clampf(at.x,w*.5+8.,area.x-w*.5-8.)
    at.y = clampf(at.y,24.,area.y-120.)
    plate(at.x-w*.5,at.y-16.,w,26.)
    box(at.x-w*.5,at.y-9.,3.,17.,ink)
    label(text,at+Vector2(0.,3.),14,ink,true,true)

# The outer corners follow the requested point. The separate central dot
# remains a projection of the current barrel heading, even during reload.
func _bracket_ink(armed: bool, locked: bool) -> Color:
    var status: String = game.hud.targeting_status.text
    if status.begins_with("OUT OF RANGE"): return RED
    if not equipment_available(true): return DIM
    if not armed: return CYAN
    return BRASS if locked and status=="READY" else PAPER

func _mouse_marks(mouse: Vector2, armed: bool, locked: bool) -> void:
    var ink := _bracket_ink(armed,locked)
    var radius := 11. if ink==BRASS else 14.
    var center := mouse/units
    for i in 4:
        var left := (i&1)==0
        var top := i<2
        var x := center.x+(-radius if left else radius)
        var y := center.y+(-radius if top else radius)
        var across := x-1.25 if left else x-6.75
        var down := y-1.25 if top else y-6.75
        box(across-1.5,y-2.75,11,5.5,SHADE)
        box(x-2.75,down-1.5,5.5,11,SHADE)
        box(across,y-1.25,8,2.5,ink)
        box(x-1.25,down,2.5,8,ink)

func _reload_sweep(mouse: Vector2, progress: float) -> void:
    var start := -PI*.5
    var radius := 22.*units
    draw_arc(mouse,radius,start,start+TAU,48,SHADE,4.6*units,true)
    if progress>0.:
        draw_arc(mouse,radius,start,start+TAU*minf(progress,1.),48,BRASS,2.5*units,true)

func _turret_bottom(panel: Rect2, notice: Rect2) -> float:
    if panel.end.y<=area.y-159.: return panel.end.y
    # Check the two plates from _instruments first. Lifting the label
    # over either of them may put it behind the higher temporary notice.
    for plate_rect in [Rect2(27.,area.y-106.,649.,79.),Rect2(area.x-392.,area.y-98.,365.,71.),notice]:
        if plate_rect.has_area() and panel.intersects(plate_rect):
            panel.position.y = plate_rect.position.y-5.-panel.size.y
    return panel.end.y

func _clear_of_tanks(panel: Rect2, tile: float) -> bool:
    # Use the visible models' interpolated positions. A remembered contact
    # must never move a label or give away a tank behind the fog.
    for tank in game.frame.tanks:
        if tank.health<=0 or tank.respawnTicksRemaining>0: continue
        var vehicle: Dictionary = game.field.vehicles.get(int(tank.playerIndex),{})
        if vehicle.is_empty(): continue
        var center: Vector2 = game.field.screen(vehicle.position,.5)/units
        var radius := tile*1.3
        var top := maxf(radius,tile*.65+40.)
        if panel.intersects(Rect2(center.x-radius,center.y-top,2.*radius,top+radius)): return false
    return true

func _turret_panel(panel: Rect2, pos: Vector2, notice: Rect2) -> Rect2:
    panel.position.y = _turret_bottom(panel,notice)-panel.size.y
    var tile: float = area.x/game.field.span
    if _clear_of_tanks(panel,tile): return panel
    # At close quarters the usual label above the gun can obscure the
    # player's barrel. Prefer below the ring, then either side of it.
    var base: Vector2 = game.field.screen(pos-Vector2(32,32),0.)/units
    var margin := tile*.91+5.
    var y := base.y-tile*.4-panel.size.y*.5
    for origin in [Vector2(panel.position.x,base.y+margin),
            Vector2(base.x-margin-panel.size.x,y),Vector2(base.x+margin,y)]:
        var option := Rect2(origin,panel.size)
        if option.position.x<4. or option.end.x>area.x-4. or option.position.y<106. or option.end.y>area.y-6.: continue
        if option.intersects(Rect2(area.x-228.,0.,228.,249.)): continue
        if _turret_bottom(option,notice)==option.end.y and _clear_of_tanks(option,tile): return option
    return panel

func _tag(p: Vector2, height: float, text: String, color: Color, turret := false, notice := Rect2()) -> void:
    var at: Vector2 = game.field.screen(p-Vector2(32,32),height)/units
    var w := 18.+strong.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(13.*units)).x/units
    if at.x<w*.5 or at.x>area.x-w*.5 or at.y<26 or at.y>area.y-12: return
    if turret:
        var panel := _turret_panel(Rect2(at.x-w*.5,at.y-22,w,22),p,notice)
        at = Vector2(panel.get_center().x,panel.end.y)
    box(at.x-w*.5,at.y-22,w,22,SHADE)
    label(text,at-Vector2(0,6),13,color,true,true)

func _equipment(tank: Dictionary, notice := Rect2()) -> void:
    var here := Vector2(tank.position.x,tank.position.y)
    for item in game.frame.pickups:
        if not item.isActive: continue
        var pos := Vector2(item.position.x,item.position.y)
        if here.distance_to(pos)>5.5: continue
        var caption: String = game.hud.pickup_guide[item.type].replace("\n","   ")
        _tag(pos,.79,caption,game.equipment.SUPPLIES[item.type])
    for gun in game.guns:
        var pos := Vector2(gun.position.x,gun.position.y)
        if game.mask[int(pos.y)*64+int(pos.x)]!=0: continue
        var nearby := here.distance_squared_to(pos)<=5.5*5.5
        var active: bool = tank.health>0 and tank.respawnTicksRemaining<=0
        _gun_tag(pos,gun,nearby and equipment_available(active) and not game.artillery_aim,notice)

func _gun_tag(pos: Vector2, gun: Dictionary, offer: bool, notice := Rect2()) -> void:
    var at: Vector2 = game.field.screen(pos-Vector2(32,32),1.46)/units
    if at.x<0. or at.x>area.x or at.y<26. or at.y>area.y-12.: return
    var owner := int(gun.ownerPlayerIndex)
    var title := "YOUR TURRET" if owner==game.me else ("NEUTRAL TURRET" if owner==0 else "P%d TURRET"%owner)
    var team: Color = game.equipment.COLORS[owner]
    var hp := int(gun.health)
    var detail := ""
    var detail_ink := PAPER
    var progress := -1.
    var compact := title+"  %d"%hp
    if hp<=0:
        var ticks := int(gun.respawnTicksRemaining)
        var remaining := ceili(ticks/3.)*.1
        detail = "REBUILDING  %.1f s"%remaining if ticks>0 else "OFFLINE"
        compact = title+("  UP IN %.1fs"%remaining if ticks>0 else "  OFFLINE")
    elif offer and owner!=game.me:
        detail = "LAST HIT CAPTURES"
    elif owner==game.me and gun.has("defense"):
        var defense: Dictionary = gun.defense
        var seconds := ceilf((defense.requiredTicks-defense.ticks)/3.)*.1
        progress=clampf(float(defense.ticks)/maxf(1.,defense.requiredTicks),0.,1.)
        match defense.status:
            "away":
                detail="HOLD WITHIN 5 TILES"
                detail_ink=BRASS
            "holding":
                detail="DEFEND  %.1f s"%seconds
                detail_ink=CYAN
            "contested":
                detail="CONTESTED  %.1f s"%seconds
                detail_ink=RED
            "secured":
                detail="DEFENSE  +1"
                detail_ink=CYAN
    var header := compact+" HP" if hp>0 else title
    var width := maxf(188.,46.+strong.get_string_size(header,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(14*units)).x/units)
    if progress>=0.:
        width=maxf(width,48.+strong.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(13*units)).x/units)
    var height := 29. if detail.is_empty() else 47.
    var x := at.x-width*.5
    var y := at.y-height
    if x<0. or x+width>area.x or y<4.:
        _tag(pos,1.46,compact,team,true,notice)
        return
    var panel := _turret_panel(Rect2(x,y,width,height),pos,notice)
    x = panel.position.x
    y = panel.position.y
    at.y = panel.end.y
    box(x,y,width,height,INK)
    box(x,y,3,height,team)
    # Low armored cupola and raised barrel, keyed to the ownership ring.
    box(x+10,y+16,20,5,team.darkened(.3))
    box(x+13,y+11,14,5,team)
    box(x+16,y+8,8,3,team)
    if hp>0:
        box(x+22,y+10,12,3,team)
        var fill := clampf(hp/maxf(1.,gun.maxHealth),0.,1.)
        box(x+9,at.y-5,width-17,3,Color("32474f"))
        box(x+9,at.y-5,(width-17)*fill,3,team)
    label(header,Vector2(x+39,y+19),14,team,true)
    if not detail.is_empty():
        label(detail,Vector2(x+39,y+37),13,detail_ink,true)
    if progress>=0.:
        box(x+10,y+30,21,5,Color("32474f"))
        if progress>0.: box(x+10,y+30,ceilf(21*progress),5,detail_ink)

# Count the final positive fraction as a full second. Late stages
# change the backplate, without pulsing or animating between snapshots.
func _round_clock(remaining: float) -> void:
    var seconds := maxi(0,ceili(remaining))
    var base := RED if seconds<=15 else (BRASS if seconds<=60 else Color("23363d"))
    var ink := Color("101e26") if seconds<=60 else PAPER
    box(326,34,97,29,base)
    _hourglass(ink,seconds)
    _fit("%02d:%02d" % [floori(seconds/60.),seconds%60],354,55,64,19,ink)

func _hourglass(ink: Color, seconds: int) -> void:
    # A stepped silhouette matches the equipment icons and batches with
    # the plate. The sand shifts down at each warning, even in grayscale.
    box(334,39,16,2,ink)
    box(334,56,16,2,ink)
    for side in [-1,1]:
        box(341+side*6,41,2,4,ink)
        box(341+side*4,45,2,2,ink)
        box(341+side*4,50,2,2,ink)
        box(341+side*6,52,2,4,ink)
    box(339,47,6,3,ink)
    if seconds>15: box(339,44,6,2,ink)
    if seconds>60: box(337,42,10,2,ink)
    if seconds<=60: box(337,54,10,2,ink)
    if seconds<=15: box(339,52,6,2,ink)

func _score_line(x: float, y: float, width: float, kills: int, goal: int, ink: Color) -> void:
    var fraction := clampf(float(kills)/goal,0.,1.) if goal>0 else 0.
    box(x,y,width,4,Color("35484f"))
    if fraction>0.: box(x,y,width*fraction,4,ink)

func _orders(tank: Dictionary) -> void:
    var site: Dictionary = game.field.sites[game.region]
    if game.hud.training_active:
        _training_mark()
        var next: String = game.hud.training_guide.text.get_slice("\n",0)
        plate(27.,25.,522.,94.)
        label("TRAINING GROUND",Vector2(44,55),18,BRASS,true)
        label("ESC   LESSONS",Vector2(409,54),14,PAPER,true)
        var line := ""
        var y := 80.
        for word in next.split(" "):
            if face.get_string_size(line+" "+word,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(15*units)).x>480*units:
                label(line,Vector2(44,y),15,PAPER)
                line = ""
                y += 21.
            line += (" " if not line.is_empty() else "")+word
        label(line,Vector2(44,y),15,PAPER)
        return
    var drive: bool = not game.variant.is_empty()
    var goal := int(game.hud.match_rules.killTarget)
    var score := "FIRST TO  %d" % goal
    var title: String = site.title.to_upper()
    if drive:
        score = ("DUEL" if game.region=="crossing" else "SKIRMISH") if game.duel else "FREE DRIVE"
    plate(27.,25.,409.,77.)
    if drive and game.duel:
        plate(27.,106.,231.,37.)
        _score_line(166,123,75,int(tank.kills),goal,chart.MARKS[game.me-1])
    if not drive:
        # Keep the colored bars together in the same canvas batch.
        var x := 44.
        for standing in game.frame.scores:
            var color: Color = chart.MARKS[int(standing.playerIndex)-1]
            box(x,74,3,11,color)
            _score_line(x,91,77,int(standing.kills),goal,color)
            x+=98.
    if not drive or game.duel: _round_clock(game.frame.matchTimerSeconds)
    label(title,Vector2(44,56),18,BRASS,true)
    label(score,Vector2(222,55),15,PAPER,true)
    if drive:
        var bindings = game.hud.bindings
        if game.duel:
            label("%d   /   %d   KILLS" % [tank.kills,goal],Vector2(44,130),14,PAPER,true)
        else:
            var battle: String = bindings.shortcut(KEY_B,"BATTLE")
            label("ESC  MENU" if battle.is_empty() else battle,Vector2(337,55),15,BRASS,true)
        var fields := [bindings.shortcut(KEY_1,"Valley"),bindings.shortcut(KEY_2,"Canyon"),
            bindings.shortcut(KEY_3,"Bridge"),bindings.shortcut(KEY_N,"Next start")]
        label("Esc   Field controls" if "" in fields else "     ".join(fields),Vector2(44,84),15,DIM)
    else:
        var x := 44.
        for standing in game.frame.scores:
            var id := int(standing.playerIndex)
            var name := "YOU" if id==game.me else "P%d"%id
            label("%s   %d"%[name,int(standing.kills)],Vector2(x+11,85),15,PAPER if id==game.me else DIM,true)
            x+=98.

# A positive simulation tick is never a loaded weapon. Keep fractional
# progress from the host, including ammunition and class-specific bonuses.
static func cannon_readout(ticks: int, alive: bool) -> String:
    if not alive: return "—"
    if ticks<=0: return "READY"
    if ticks>=3000: return "%d s" % ceili(ticks/30.)
    return "%.1f s" % (ceili(ticks/3.)*.1)

static func armor_ink(hp: float, team: Color) -> Color:
    return RED if hp<=.28 else team

func _rail(x: float, y: float, width: float, fill: float, ink: Color) -> void:
    box(x-1,y-1,width+2,10,Color("060f15"))
    box(x,y,width,8,Color("33454b"))
    if fill>0.:
        box(x,y,width*fill,8,ink.darkened(.18))
        box(x,y,width*fill,2,ink)
    for i in range(1,5):
        box(x+width*i/5.,y,maxf(1.,1./units),8,Color("0b1821b0"))

func _hull_badge(x: float, y: float, kind: String, ink: Color) -> void:
    var half := 16. if kind=="light" else (21. if kind=="heavy" else 19.)
    var rise := 2. if kind=="heavy" else 0.
    var steel := ink.darkened(.35)
    box(x-half+3.,y+6.,half*2.-6.,7.,steel)
    box(x-half+6.,y+13.,half*2.-12.,2.,steel)
    for i in range(4):
        box(x-half+5.+(half*2.-14.)*i/3.,y+8.,4.,4.,INK)
    box(x-half,y,half*2.,6.,ink)
    box(x-half+3.,y-3.,half*2.-7.,3.,ink)
    box(x-10.,y-10.-rise,20.,7.+rise,ink)
    box(x-7.,y-13.-rise,14.,3.,ink)
    box(x-5.,y-16.-rise,7.,3.,steel)
    box(x+9.,y-9.-rise,15.,3.5,ink)
    box(x+21.,y-10.-rise,5.,5.5,ink)
    box(x-8.,y-6.-rise,5.,2.,steel)

func _feedback_drawn() -> void:
    game.feedback.drawn(game.now(),game.benchmark)

func _training_mark() -> void:
    var step: String = game.hud.training_step
    if step not in ["front","rear","blocked"]: return
    var target := Vector2(6.5-32.,32.5-32.)
    if step!="blocked":
        var id := 4 if step=="front" else 3
        if not game.by_model.has(id) or game.by_model[id].health<=0: return
        target = game.field.vehicles[id].position
    elif game.mask[32*64+6]!=0: return
    var p: Vector2 = game.field.screen(target,.3)
    draw_arc(p,29.*units,0.,TAU,36,BRASS,2.*units,true)
    _hit_label("COVER" if step=="blocked" else step.to_upper(),p/units+Vector2(0.,49.),BRASS)

func _action_label(kind: String, title: String, x: float, y: float, width: float) -> void:
    var result: String = game.feedback.latest.get(kind,{}).get("result","")
    var ink := DIM
    if result!="":
        ink = CYAN if result=="accepted" else (BRASS if result in ["pending","reloading","cooling"] else RED)
        box(x,y-14,width,19,Color(ink,.13))
    _fit(game.feedback.label(kind,title),x,y,width,14,ink)

func _armor_and_cannon(x: float, y: float, t: Dictionary, alive: bool) -> void:
    var hp := clampf(float(t.health)/t.maxHealth,0.,1.) if alive else 0.
    var ink := armor_ink(hp,chart.MARKS[game.me-1]) if alive else DIM
    var ticks := int(t.reloadTicksRemaining)
    reload_fill = clampf(game.hud.ready_bar.value,0.,1.) if alive else 0.
    var gun := BRASS if alive else DIM
    box(x+1,y+7,4.,64.,ink)
    _hull_badge(x+33,y+32,t.tankClass,chart.MARKS[game.me-1] if alive else DIM)
    label(NAMES[t.tankClass],Vector2(x+65,y+28),17,PAPER,true)
    var reading := "%d/%d"%[t.health,t.maxHealth]
    var warning: bool = hp<=.28 and alive
    if reading.length()<=7:
        label("ARMOR",Vector2(x+65,y+49),13,RED if warning else DIM,true)
        label(reading,Vector2(x+156,y+49),14,ink if warning else PAPER,true,true)
    else:
        # Custom rules can take armor up to six digits.
        label(reading,Vector2(x+127,y+49),12,ink if warning else PAPER,true,true)
    _rail(x+17,y+58,170.,hp,ink)
    box(x+199,y+13,1,53,Color("62767b90"))
    # Brass cartridge and a matching loading scale.
    var cx := x+218.
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx-5,y+38)*units, Vector2(cx-5,y+23)*units,
        Vector2(cx-2,y+16)*units, Vector2(cx+2,y+16)*units,
        Vector2(cx+5,y+23)*units, Vector2(cx+5,y+38)*units]),gun)
    box(cx-6,y+40,12.,3.,gun)
    box(cx-3,y+24,2.,12.,gun.lightened(.48))
    _action_label("fire","CANNON",x+232,y+35,71.)
    label(cannon_readout(ticks,alive),Vector2(x+341,y+36),18,gun,true,true)
    _rail(x+213,y+58,157.,reload_fill,gun)
    if ticks>0 and alive:
        for stop in [.08,.66]:
            box(x+213.+157.*stop-1.,y+56.,2.,9.,PAPER if reload_fill>=stop else DIM)

# Short display names only. The binding editor retains the full system titles.
const KEY_LABELS = {
    "PAGEDOWN":"PGDN", "PAGEUP":"PGUP", "BACKSPACE":"BKSP", "DELETE":"DEL",
    "ENTER":"RET", "RETURN":"RET", "INSERT":"INS", "COMMAND":"CMD", "OPTION":"OPT",
    "CONTROL":"CTRL", "SHIFT":"⇧", "CAPSLOCK":"CAPS", "SPACE":"SPC",
    "KP ADD":"KP+", "KP SUBTRACT":"KP-", "KP DIVIDE":"KP/", "KP MULTIPLY":"KP*",
    "KP ENTER":"KP↵", "KP PERIOD":"KP.", "BRACKETLEFT":"[", "BRACKETRIGHT":"]",
    "SLASH":"/", "BACKSLASH":"\\", "MINUS":"-", "EQUAL":"=", "SEMICOLON":";",
    "APOSTROPHE":"'", "COMMA":",", "PERIOD":".", "UP":"↑", "DOWN":"↓", "LEFT":"←", "RIGHT":"→"
}

func cap_text(action: String) -> String:
    var title := key(action)
    return KEY_LABELS.get(title,title)

func _fit(text: String, x: float, y: float, w: float, px: int, ink: Color) -> void:
    var width := maxf(1.,floorf(w*units))
    var pts := maxi(1,roundi(px*units))
    var advance := strong.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x
    if advance>width:
        pts=maxi(1,floori(pts*width/advance))
    draw_string(strong,Vector2(x*units,y*units).round(),text,HORIZONTAL_ALIGNMENT_CENTER,width,pts,ink)

func _keycap(text: String, x: float, y: float, w: float) -> void:
    box(x,y+2,w,22,Color("060e13"))
    box(x,y,w,21,Color("30424a"))
    box(x+1,y,w-2,1,Color("617780"))
    _fit(text,x+2,y+15.,w-4,14,PAPER)

func equipment_available(alive: bool) -> bool:
    return (alive and game.focused and not game.inspecting and not game.connection_stale
        and not game.remote_host_stalled and not game.paused and not game.pending
        and not game.map_open and game.frame.get("winnerPlayerIndex")==null)

static func ability_status(ticks: int, available: bool, targeting: bool) -> String:
    if not available: return "—"
    if targeting: return "AIMING"
    return "READY" if ticks<=0 else "%d s"%ceili(ticks/30.)

static func drop_status(count: int, ticks: int, available: bool) -> String:
    if not available: return "—"
    if count<=0: return "EMPTY"
    # Spacing and valid placement are decided by the simulation at drop time.
    return "LEFT" if ticks<=0 else cannon_readout(ticks,true)

func _ability_symbol(x: float, y: float, kind: String, ink: Color) -> void:
    if kind=="light":
        for i in range(3):
            box(x-10+i*2,y+5-i*7,16-i*3,4.,ink)
            box(x+8-i,y+5-i*7,3.,3.,ink)
    else:
        var center := Vector2(x,y)*units
        draw_arc(center,9.*units,0.,TAU,20,ink,maxf(1.,1.75*units),true)
        if kind=="medium":
            draw_line(center,center+Vector2(8,-9)*units,ink,maxf(1.,2.*units),true)
            box(x-4,y+2,3.,3.,ink)
        else:
            for offset in [-12.,5.]:
                box(x+offset,y-1.,7.,2.,ink)
                box(x-1.,y+offset,2.,7.,ink)

func _utilities(x: float, y: float, t: Dictionary, alive: bool) -> void:
    var available := equipment_available(alive)
    var ability := ability_status(t.abilityCooldownTicksRemaining,available,game.artillery_aim)
    var drop := drop_status(t.minesRemaining,t.mineCooldownTicksRemaining,available)
    var ink := (CYAN if t.abilityCooldownTicksRemaining<=0 else BRASS) if available else DIM
    var mine_ink := (BRASS if t.minesRemaining>0 else RED) if available else DIM
    for divider in [382.,521.]:
        box(x+divider,y+13,1,53,Color("62767b90"))
    _keycap(cap_text("ability"),x+394,y+12,39.)
    _action_label("ability",ABILITIES[t.tankClass],x+438,y+28,77.)
    _ability_symbol(x+409,y+54,t.tankClass,ink)
    _fit(ability,x+427,y+60,82,17,ink)
    _keycap(cap_text("mine"),x+532,y+12,39.)
    _action_label("mine","MINES",x+574,y+28,66.)
    box(x+533,y+53,21.,7.,mine_ink)
    box(x+536,y+49,15.,4.,mine_ink)
    box(x+541,y+45,5.,4.,mine_ink)
    box(x+536,y+55,8.,2.,INK)
    if alive:
        _fit(str(int(t.minesRemaining)),x+555,y+60,23,18,mine_ink)
    _fit(drop,x+579,y+59,60,14,RED if drop=="EMPTY" else DIM)

func _control_row(text: String, panel: Rect2, baseline: float, px: int, ink: Color, bold := false) -> void:
    var font := strong if bold else face
    var at := panel.position+Vector2(18.,baseline)
    var width := floorf((panel.end.x-18.)*units)-roundf(at.x*units)
    if font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(px*units)).x>width:
        # Tighten the spaces between commands before reducing the type size.
        text = text.replace("   "," ")
        while px>1 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(px*units)).x>width:
            px-=1
    label(text,at,px,ink,bold)

func _instruments(t: Dictionary,alive: bool) -> void:
    var x := 27.
    var y := area.y-106.
    plate(x,y,649,79)
    _armor_and_cannon(x,y,t,alive)
    _utilities(x,y,t,alive)
    var panel := Rect2(area.x-392.,y+8,365.,71.)
    plate(panel.position.x,panel.position.y,panel.size.x,panel.size.y)
    var drive := "%s %s   Drive     %s %s   Steer     Click   Fire"%[
        cap_text("drive_forward"),cap_text("drive_back"),cap_text("turn_left"),cap_text("turn_right")]
    _control_row(drive,panel,28.,16,PAPER,true)
    var controls := "%s   Map      %s   Inspect      Esc   Menu" % [cap_text("tactical_map"),cap_text("inspect")]
    if not game.variant.is_empty():
        var bindings = game.hud.bindings
        var commands := [bindings.shortcut(KEY_T,"Tank")]
        if game.duel: commands.append(bindings.shortcut(KEY_B,"Drive"))
        commands.append(bindings.shortcut(KEY_R,"Switch" if game.duel and game.frame.get("winnerPlayerIndex")!=null else "Reset"))
        if not game.duel: commands.append(bindings.shortcut(KEY_F,"Hide"))
        commands.append("Esc   Menu")
        controls = "     ".join(commands.filter(func(hint):return not hint.is_empty()))
    _control_row(controls,panel,53.,15,DIM)
