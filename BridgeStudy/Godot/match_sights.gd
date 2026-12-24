extends "res://sights.gd"
## Live match instruments. Reuse the study's map and projected gun sight.
## HUD settings, rebinding, training progress and the pause menu are owned by the host HUD.

const NAMES = {"light":"SCOUT","medium":"VANGUARD","heavy":"JUGGERNAUT"}
const ABILITIES = {"light":"SMOKE","medium":"RADAR","heavy":"ARTILLERY"}
var reload_fill := 0.
var hud_hidden := false

func key(action: String) -> String:
    return game.hud.bindings.title(action).to_upper()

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
        chart.overlay(self,game)
        return
    if game.paused or hud_hidden or not game.by_model.has(game.me): return
    var tank: Dictionary = game.by_model[game.me]
    var alive: bool = tank.health>0 and tank.respawnTicksRemaining<=0
    _equipment(tank)
    if not game.inspecting:
        for id in game.by_model:
            var other: Dictionary = game.by_model[id]
            if id!=game.me and other.health>0 and other.respawnTicksRemaining<=0:
                _health(other,id)
        if alive:
            chart.bearing(self,game)
            if not game.artillery_aim:
                _bearing(tank)
    _orders(tank)
    if game.hud.show_map: chart.small(self,game)
    _instruments(tank,alive)
    var hint: String = game.hud.targeting_status.text
    if game.frame.get("winnerPlayerIndex")!=null:
        _banner(("VICTORY" if int(game.frame.winnerPlayerIndex)==game.me else "DEFEAT")+"   ·   R  RESTART")
    elif not alive:
        _banner("RETURNING    %.1f s" % (tank.respawnTicksRemaining/30.))
    elif game.inspecting or game.artillery_aim or (game.show_aim and hint.begins_with("OUT OF RANGE")):
        plate(area.x*.5-225,area.y-159,450,41)
        label(hint,Vector2(area.x*.5,area.y-132),15,game.hud.targeting_status.modulate,true,true)
    elif game.hud.effects_status.visible:
        var text: String = game.hud.effects_status.text
        var w := maxf(188.,float(text.length())*10.5+25)
        plate(27.,area.y-149,w,34.)
        label(text,Vector2(41,area.y-126),14,CYAN,true)

func _tag(p: Vector2, height: float, text: String, color: Color) -> void:
    var at: Vector2 = game.field.screen(p-Vector2(32,32),height)/units
    var w := 18.+strong.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(13.*units)).x/units
    if at.x<w*.5 or at.x>area.x-w*.5 or at.y<26 or at.y>area.y-12: return
    box(at.x-w*.5,at.y-22,w,22,SHADE)
    label(text,at-Vector2(0,6),13,color,true,true)

func _equipment(tank: Dictionary) -> void:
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
        var owner := int(gun.ownerPlayerIndex)
        var title := "YOUR TURRET" if owner==game.me else ("NEUTRAL TURRET" if owner==0 else "P%d TURRET"%owner)
        var status := "  %d"%gun.health if gun.health>0 else "   REBUILDING  %ds"%ceili(gun.respawnTicksRemaining/30.)
        _tag(pos,1.46,title+status,game.equipment.COLORS[owner])

func _orders(tank: Dictionary) -> void:
    var site: Dictionary = game.field.sites[game.region]
    if game.hud.training_active:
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
    var seconds := ceili(game.frame.matchTimerSeconds)
    var score := "FIRST TO  %d" % game.hud.match_rules.killTarget
    var title: String = site.title.to_upper()
    if drive:
        score = ("DUEL" if game.region=="crossing" else "SKIRMISH") if game.duel else "FREE DRIVE"
    plate(27.,25.,409.,77.)
    label(title,Vector2(44,56),18,BRASS,true)
    label(score,Vector2(222,55),15,PAPER,true)
    if drive and not game.duel:
        label("B   BATTLE",Vector2(337,55),15,BRASS,true)
    else:
        label("%02d:%02d" % [floori(seconds/60.),seconds%60],Vector2(357,56),18,BRASS,true)
    if drive:
        label("1   Valley     2   Canyon     3   Bridge     N   Next start",Vector2(44,84),15,DIM)
    else:
        var x := 44.
        for standing in game.frame.scores:
            var id := int(standing.playerIndex)
            var name := "YOU" if id==game.me else "P%d"%id
            box(x,74,3,11,chart.MARKS[id-1])
            label("%s   %d"%[name,int(standing.kills)],Vector2(x+11,85),15,PAPER if id==game.me else DIM,true)
            x+=98.
    if drive and game.duel:
        plate(27.,106.,231.,37.)
        label("%d   /   %d   KILLS" % [tank.kills,game.hud.match_rules.killTarget],Vector2(44,130),14,PAPER,true)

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
    label("CANNON",Vector2(x+235,y+35),14,DIM,true)
    label(cannon_readout(ticks,alive),Vector2(x+341,y+36),18,gun,true,true)
    _rail(x+213,y+58,157.,reload_fill,gun)

func _instruments(t: Dictionary,alive: bool) -> void:
    var x := 27.
    var y := area.y-106.
    var ability := ("READY" if t.abilityCooldownTicksRemaining<=0 else "%d s"%ceili(t.abilityCooldownTicksRemaining/30.)) if alive else "—"
    var mines := "%d" % t.minesRemaining if alive else "—"
    plate(x,y,649,79)
    _armor_and_cannon(x,y,t,alive)
    box(x+382,y+16,1,47,Color("62767b90"))
    label("%s    %s"%[key("ability"),ABILITIES[t.tankClass]],Vector2(x+405,y+31),14,DIM,true)
    label(ability,Vector2(x+405,y+57),16,CYAN if t.abilityCooldownTicksRemaining<=0 else BRASS,true)
    label("%s    MINES"%key("mine"),Vector2(x+541,y+31),14,DIM,true)
    label(mines,Vector2(x+541,y+57),17,BRASS,true)
    if t.mineCooldownTicksRemaining>0 and alive:
        label("%.1fs"%(t.mineCooldownTicksRemaining/30.),Vector2(x+569,y+57),14,DIM,true)
    var right := area.x-392.
    plate(right,y+8,365.,71.)
    label("%s %s   Drive     %s %s   Steer     Click   Fire"%[key("drive_forward"),key("drive_back"),key("turn_left"),key("turn_right")],Vector2(right+18,y+36),16,PAPER,true)
    var controls := "%s   Map      %s   Inspect      Esc   Menu" % [key("tactical_map"),key("inspect")]
    if not game.variant.is_empty():
        controls = "T   Tank     B   Drive     R   Reset     Esc   Menu" if game.duel else "T   Tank     R   Reset     F   Hide     Esc   Lobby"
    label(controls,Vector2(right+18,y+61),15,DIM)
