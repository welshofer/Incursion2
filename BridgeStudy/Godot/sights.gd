extends Control
## HUD measured in a 1586-wide reference frame, with ground marks projected by the play camera.
const INK := Color("0c181fed")
const PAPER := Color("f4ebd6")
const BRASS := Color("f4c373")
const DIM := Color("b8c5c5")
const CYAN := Color("96dfef")
const RED := Color("fe8e66")
const SHADE := Color("0c0e0ed9")
var game
var chart := preload("res://chart.gd").new()
var face := SystemFont.new()
var strong := SystemFont.new()
var units := 1.0
var area := Vector2.ZERO

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    face.font_names = PackedStringArray(["Avenir Next","Helvetica Neue"])
    strong.font_names = face.font_names
    strong.font_weight = 700

func label(text: String, at: Vector2, px: int, color := PAPER, bold := false, centered := false) -> void:
    var f: Font = strong if bold else face
    var point := at * units
    var pts := roundi(px * units)
    if centered: point.x -= f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x*.5
    draw_string(f,point.round(),text,HORIZONTAL_ALIGNMENT_LEFT,-1,pts,color)

func box(x: float, y: float, w: float, h: float, color: Color) -> void:
    draw_rect(Rect2(Vector2(x,y)*units,Vector2(w,h)*units),color)

func plate(x: float, y: float, w: float, h: float) -> void:
    var shape := PackedVector2Array()
    for a in [Vector2(x+7,y),Vector2(x+w,y),Vector2(x+w,y+h-7),Vector2(x+w-7,y+h),Vector2(x,y+h),Vector2(x,y+7)]:
        shape.append(a*units)
    draw_colored_polygon(shape,INK)
    draw_line(shape[0],shape[1],Color("ac956977"),maxf(1.,units))

func _draw() -> void:
    units = maxf(.77,minf(size.x/1586.,size.y/850.))
    area = size / units
    if not game.failure.is_empty() or not game.ready_to_play:
        box(0,0,area.x,area.y,Color("101d24"))
        label("THE  CROSSING",area*.5,26,BRASS,true,true)
        label(game.failure if game.failure else "Opening the river valley…",area*.5+Vector2(0,46),17,PAPER,false,true)
        return
    if game.map_open and game.focused:
        chart.overlay(self,game)
        return
    if game.help or game.paused or not game.focused:
        _pause_card()
        return
    if game.inspecting or game.pending or not game.by_model.has(game.me): return
    var t: Dictionary = game.by_model[game.me]
    for enemy in game.by_model:
        if enemy==game.me: continue
        var other: Dictionary = game.by_model[enemy]
        if other.health > 0 and other.respawnTicksRemaining <= 0:
            _health(other,enemy)
    if t.health>0 and t.respawnTicksRemaining <= 0:
        chart.bearing(self,game)
        _bearing(t)
    var x := 27.
    var y := area.y-106.
    var hp: float = t.health / float(t.maxHealth)
    var time: float = t.reloadTicksRemaining / 30.
    var pct: float = game.snapshot.get("reloadProgressByPlayerIndex",{}).get("1",1.)
    var color: Color = chart.MARKS[game.me-1]
    plate(x,y,403,79)
    box(x+15,y+16,3,48,color)
    label("VANGUARD" if game.me==1 else "JUGGERNAUT",Vector2(x+32,y+31),20,PAPER,true)
    label("ARMOR   %d  /  %d" % [t.health,t.maxHealth],Vector2(x+32,y+57),14,DIM,true)
    box(x+182,y+16,1,47,Color("62767b90"))
    label("CANNON",Vector2(x+205,y+31),14,DIM,true)
    label("READY" if time<=0. else "%.1f s" % time,Vector2(x+312,y+31),17,BRASS,true)
    box(x+206,y+47,171,6,Color("39454b"))
    box(x+206,y+47,171*pct,6,BRASS)
    box(x+31,y+65,129,3,Color("39454b"))
    box(x+31,y+65,129*hp,3,color if hp>.28 else RED)
    var right := area.x - 415.
    plate(right,y+8,388.,71.)
    label("W S   Drive      A D   Steer      Click   Fire",Vector2(right+19,y+36),17,PAPER,true)
    label("Tab   Tank       R   Reset       F   Hide       H   Help",Vector2(right+19,y+61),15,DIM)
    var site: Dictionary = game.field.sites[game.region]
    var combat := "DUEL" if game.region=="crossing" else "SKIRMISH"
    var mode := combat+"   ·   B  Range" if game.duel else "RANGE   ·   B  "+combat.capitalize()
    plate(x,25.,385.,73.)
    label(site.title.to_upper(),Vector2(x+16,55),18,BRASS,true)
    label(mode,Vector2(x+177,55),16,PAPER,true)
    label("1   Valley      2   Canyon      3   Bridge      M   Map",Vector2(x+16,82),15,DIM)
    chart.small(self,game)
    if game.duel:
        var seconds := ceili(game.snapshot.matchTimerSeconds)
        plate(x,102.,240.,42.)
        label("%d   /   %d   KILLS" % [t.kills,game.rules.killTarget],Vector2(x+16,129),15,PAPER,true)
        label("%02d:%02d" % [floori(seconds/60.),seconds%60],Vector2(x+156,129),17,BRASS,true)
    if game.snapshot.get("winnerPlayerIndex") != null:
        var title := "RANGE COMPLETE"
        if game.duel:
            title = "VICTORY" if game.snapshot.winnerPlayerIndex==1 else "DEFEAT"
        _banner(title+"    ·    R   Restart")
    elif t.respawnTicksRemaining > 0:
        _banner("RETURNING    %.1f s" % (t.respawnTicksRemaining/30.))
    elif t.invulnerabilityTicksRemaining > 0:
        _banner("PROTECTED    %.1f s" % (t.invulnerabilityTicksRemaining/30.))

func _banner(title: String) -> void:
    plate(area.x*.5-171,80,342,42)
    label(title,Vector2(area.x*.5,108),16,BRASS,true,true)

func _health(other: Dictionary, id: int) -> void:
    var v: Dictionary = game.field.vehicles[id]
    var xy: Vector2 = game.field.screen(v.position,1.27)/units+Vector2(-39,-35)
    box(xy.x-2,xy.y-2,82,8,SHADE)
    if other.invulnerabilityTicksRemaining > 0:
        box(xy.x-27,xy.y-26,132,23,SHADE)
        label("PROTECTED",xy+Vector2(39,-10),12,PAPER,true,true)

    # Snap both ends to pixels so the first and last point of damage
    # stay visible as the tank moves through fractional screen positions.
    var left := roundf(xy.x*units)/units
    var width := maxi(2,roundi(78.*units))
    var capacity := maxf(1.,other.maxHealth)
    var fill := width
    if other.health<capacity:
        fill = clampi(roundi(width*other.health/capacity),1,width-1)
    var team: Color = chart.MARKS[id-1]
    box(left,xy.y,width/units,4.,Color("53423b"))
    box(left,xy.y,fill/units,4.,team)
    box(left,xy.y,fill/units,maxf(1.,1./units),team.lightened(.28))
    for i in range(1,5):
        box(left+roundf(width*i/5.)/units,xy.y,maxf(1.,1./units),4.,Color("0b18218c"))

func _cover_stop(_origin: Vector2, _distance: float) -> Vector2:
    return Vector2.INF

func _blocked_mark(at: Vector2) -> void:
    var r := 8. * units
    var outline := PackedVector2Array([at+Vector2.UP*r,at+Vector2.RIGHT*r,at+Vector2.DOWN*r,at+Vector2.LEFT*r,at+Vector2.UP*r])
    draw_colored_polygon(outline.slice(0,4),SHADE)
    draw_polyline(outline,SHADE,5.*units,true)
    draw_polyline(outline,RED,2.3*units,true)
    draw_line(at+Vector2.LEFT*r*.47,at+Vector2.RIGHT*r*.47,RED,2.2*units,true)

func _bearing(t: Dictionary) -> void:
    var field = game.field
    var v: Dictionary = field.vehicles[game.me]
    var at: Vector2 = v.position
    var hull: Vector2 = game.forward(v.hull_angle)
    var side := hull.orthogonal()
    var ahead := at+hull*float({"light":1.076,"medium":1.216,"heavy":1.348}[t.tankClass])
    var a: Vector2 = field.screen(ahead-hull*.121+side*.149)
    var b: Vector2 = field.screen(ahead)
    var c: Vector2 = field.screen(ahead-hull*.121-side*.149)
    var color: Color = chart.MARKS[game.me-1]
    draw_polyline(PackedVector2Array([a,b,c]),SHADE,5.1*units,true)
    draw_polyline(PackedVector2Array([a,b,c]),color,2.4*units,true)
    var bearing: Vector2 = game.forward(v.turret.rotation.y if field.match_mode else t.turretAngle)
    var height := .72 if field.match_mode else .48
    if not game.show_aim:
        if game.traversing() if field.match_mode else (game.held.has(KEY_Q) or game.held.has(KEY_E)):
            var start: Vector2 = field.screen(at+bearing*(v.length+.23),height)
            var stop := _cover_stop(at,5.8)
            var end: Vector2 = field.screen(stop if stop.is_finite() else at+bearing*5.8,height)
            draw_dashed_line(start,end,SHADE,3.2*units,7.*units)
            draw_dashed_line(start,end,BRASS,1.45*units,7.*units)
            if stop.is_finite(): _blocked_mark(end)
            else: draw_circle(end,4.0*units,BRASS)
        return
    var goal: Vector2 = game.requested()
    var distance := at.distance_to(goal)
    var barrel: Vector2 = bearing
    var cover := _cover_stop(at,distance)
    var blocked := cover.is_finite()
    var aim: Vector2 = field.screen(cover if blocked else at+barrel*distance,height)
    var mouse: Vector2 = game.cursor
    var armed: bool = t.reloadTicksRemaining <= 0
    var locked: bool = not blocked and aim.distance_to(mouse)<10.*units and armed
    # A local visual lead can reach the requested line before the host does.
    if locked and field.match_mode:
        var confirmed: Vector2 = field.screen(at+game.forward(t.turretAngle)*distance,height)
        locked = confirmed.distance_to(mouse)<10.*units
    var ring := BRASS if armed else Color("dbc39f")
    _mouse_marks(mouse,armed,locked)
    var muzzle: Vector2 = field.screen(at+barrel*(v.length+.18),height)
    if (at.distance_to(cover) if blocked else distance)>v.length+.54:
        draw_dashed_line(muzzle,aim,SHADE,2.9*units,7.*units)
        draw_dashed_line(muzzle,aim,Color(ring,.72),1.35*units,7.*units)
    if blocked:
        _blocked_mark(aim)
    else:
        draw_circle(aim,5.2*units,SHADE)
        draw_circle(aim,3.25*units,ring)
    if not armed:
        _reload_sweep(mouse,game.snapshot.reloadProgressByPlayerIndex.get(str(game.me),0.))

func _mouse_marks(mouse: Vector2, _armed: bool, locked: bool) -> void:
    for j in range(4):
        var begin := PI*.5*j+.271
        draw_arc(mouse,14.*units,begin,begin+1.024,11,SHADE,4.*units,true)
        draw_arc(mouse,14.*units,begin,begin+1.024,11,PAPER if not locked else BRASS,2.*units,true)

func _reload_sweep(mouse: Vector2, progress: float) -> void:
    draw_arc(mouse,19.*units,-PI*.5,-PI*.5+TAU*progress,48,BRASS,1.8*units,true)

func _pause_card() -> void:
    box(0,0,area.x,area.y,Color("07111d70"))
    var x := area.x*.5-291
    var y := area.y*.5-257
    plate(x,y,582,514)
    label(game.field.sites[game.region].title.to_upper(),Vector2(x+37,y+54),25,BRASS,true)
    label("PAUSED",Vector2(x+458,y+54),16,DIM,true)
    box(x+37,y+75,508,1,Color("62767b90"))
    var rows := [
        ["W / S    ·    A / D","Drive forward or back, steer left or right"],
        ["Mouse  or  Q / E","Aim. The gold dot tracks the gun."],
        ["Click  or  Space","Fire once along the barrel"],
        ["1    ·    2    ·    3","River Valley, Canyon Pass, bridge range"],
        ["M    ·    N","Field map, restart at next route"],
        ["B    ·    Tab","Switch modes, swap tanks"],
        ["Scroll  or  + / −","Zoom. Press 0 for the opening view."],
        ["R    ·    F","Restart, toggle HUD"],
        ["P    ·    H    ·    Esc","Pause, show controls, quit"]
    ]
    for i in range(rows.size()):
        var yp := y+112+i*36
        label(rows[i][0],Vector2(x+37,yp),16,PAPER,true)
        label(rows[i][1],Vector2(x+221,yp),16,DIM)
    box(x+37,y+428,508,1,Color("62767b90"))
    label("Reloads      Vanguard   7.5 s       Juggernaut   10 s",Vector2(x+37,y+460),16,BRASS,true)
    label("Press Esc to resume",Vector2(x+37,y+489),15,PAPER)
