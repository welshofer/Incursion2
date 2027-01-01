extends RefCounted
## A north-up field chart. Only the positions of currently visible tanks are passed in.
const AERIAL := {"river":"res://charts/river.png","canyon":"res://charts/canyon.png"}
const CODE := ["river","canyon","crossing"]
const KEYS := ["NORTH","CENTER","SOUTH"]
const INK := Color("09171c")
const FAINT := Color("f5e5b924")
const PALETTE := {
    "groundA":Color("857860"), "groundB":Color("976643"), "groundC":Color("6b754e"),
    "wall":Color("c9c4a3"), "barricade":Color("b48b53"), "bridge":Color("f2bd63"),
    "forest":Color("314935"), "mud":Color("6e4c32"), "rock":Color("353837"),
    "water":Color("246477"), "road":Color("c9ac80")
}
const MARKS := [Color("79dfff"),Color("ff6854"),Color("ffcf42"),Color("67f1a0")]
var aerial: Texture2D
var paper: ImageTexture
var shade: ImageTexture
var veil_colors := _veil_palette()
var structures: ImageTexture
var pending_structures: Image
var field_buttons := []
var route_buttons := []
var small_button := Rect2()
var back := Rect2()
var rect := Rect2()
var scale := 1.
var spread := 64.
var marker := Vector2.INF
# Reuse a single 32×32 white disc for the filled parts of all chart symbols.
# The thin alpha edge softens larger marks without hollowing out small ones.
var marker_disc := _make_disc()

static func _make_disc() -> GradientTexture2D:
    var disc := GradientTexture2D.new()
    disc.width=32
    disc.height=32
    disc.fill=GradientTexture2D.FILL_RADIAL
    disc.fill_from=Vector2(.5,.5)
    disc.fill_to=Vector2(1.,.5)
    disc.gradient=Gradient.new()
    disc.gradient.offsets=PackedFloat32Array([0.,.94,1.])
    disc.gradient.colors=PackedColorArray([Color.WHITE,Color.WHITE,Color(1,1,1,0)])
    return disc

static func marker_bounds(center: Vector2, radius: float) -> Rect2:
    return Rect2(center-Vector2.ONE*radius,Vector2.ONE*radius*2.)

func _dot(h, center: Vector2, radius: float, color: Color) -> void:
    h.draw_texture_rect(marker_disc,marker_bounds(center,radius),false,color)

func refresh(game) -> void:
    # Deployments bring the terrain before either map is drawn. Release the
    # old aerial here and keep it across terrain edits on the same field.
    var path: String = AERIAL.get(game.region,"")
    if aerial and aerial.resource_path!=path: aerial = null
    if not aerial and not path.is_empty(): aerial = load(path)
    var image := Image.create(64,64,false,Image.FORMAT_RGB8)
    var cover: Image = Image.create(64,64,false,Image.FORMAT_RGBA8) if aerial else null
    var tiles: Array = game.field.terrain
    for i in range(4096):
        var x := i%64
        var y := floori(float(i)/64)
        var tile: String = tiles[i]
        var color: Color = PALETTE[tile]
        if tile=="rock":
            color = Color("613d2e") if game.region=="canyon" else Color("44473b")
            if y<63 and tiles[i+64]!=tile: color = color.lightened(.219)
            if y>0 and tiles[i-64]!=tile: color = color.darkened(.157)
        if tile=="forest" and game.region=="canyon": color = Color("374836")
        if (tile=="wall" or tile=="barricade") and cover!=null: cover.set_pixel(x,63-y,color)
        image.set_pixel(x,63-y,color.darkened(.058*float((x*13+y*23+x*y*5)%19)/18.))
    image.resize(512,512,Image.INTERPOLATE_NEAREST)
    if paper: paper.update(image)
    else: paper = ImageTexture.create_from_image(image)
    # Only a full aerial chart shows this layer. Keep the latest 64×64
    # snapshot while closed so wall changes coalesce before the next draw.
    pending_structures = cover
    if not cover: structures = null
    remember(game.mask)

func _structure_texture() -> ImageTexture:
    if pending_structures:
        pending_structures.resize(512,512,Image.INTERPOLATE_NEAREST)
        if structures: structures.update(pending_structures)
        else: structures = ImageTexture.create_from_image(pending_structures)
        pending_structures = null
    return structures

# Use the engine's own RGBA8 conversion once. Keep each texel as four
# opaque bytes grouped together for the copy, without assuming channel shifts.
static func _veil_palette() -> PackedInt32Array:
    var palette := Image.create(256,1,false,Image.FORMAT_RGBA8)
    palette.fill(Color(.016,.061,.094,.19))
    palette.set_pixel(0,0,Color(.016,.061,.094,0.))
    palette.set_pixel(255,0,Color(.016,.061,.094,.35))
    return palette.get_data().to_int32_array()

func _veil(mask: PackedByteArray) -> Image:
    var pixels := PackedInt32Array()
    pixels.resize(4096)
    var palette := veil_colors
    # North is up. Flip the six row bits and leave the six column bits alone.
    const FLIP_ROWS := 63 << 6
    for cell in 4096:
        pixels[cell ^ FLIP_ROWS] = palette[mask[cell]]
    return Image.create_from_data(64,64,false,Image.FORMAT_RGBA8,pixels.to_byte_array())

func remember(mask: PackedByteArray) -> void:
    if mask.size()!=4096: return
    var veil := _veil(mask)
    if shade: shade.update(veil)
    else: shade=ImageTexture.create_from_image(veil)

func click(game,at: Vector2) -> bool:
    if game.map_open:
        if back.has_point(at): game.toggle_map()
        for i in range(field_buttons.size()):
            if field_buttons[i].has_point(at): game.change_field(CODE[i])
        for i in range(route_buttons.size()):
            if route_buttons[i].has_point(at): game.deploy(i)
        if rect.has_point(at) and game.region!="crossing":
            var target := (at-rect.get_center())*Vector2(1,-1)*spread/rect.size+Vector2(32,32)
            marker = Vector2.INF if marker.distance_to(target)<1.2 else target
        return true
    if not game.inspecting and small_button.has_point(at):
        game.toggle_map()
        return true
    return false

func _point(p: Vector2) -> Vector2:
    return rect.get_center()+(p-Vector2(32,32))*Vector2(1,-1)*rect.size/spread

func _draw_map(h,game,x: float,y: float,side: float,large: bool) -> void:
    scale = h.units
    rect = Rect2(Vector2(x,y)*scale,Vector2(side,side)*scale)
    spread = 30. if game.region=="crossing" else 64.
    var source := Rect2(Vector2.ONE*(32.-spread*.5),Vector2.ONE*spread)
    h.draw_texture_rect_region(paper,rect,Rect2(source.position*8.,source.size*8.))
    if aerial:
        var tint := Color(1.,1.,1.,.669 if large else .267)
        h.draw_texture_rect(aerial,rect,false,tint)
        if large: h.draw_texture_rect_region(_structure_texture(),rect,Rect2(source.position*8.,source.size*8.))
    if shade: h.draw_texture_rect_region(shade,rect,source)
    if large:
        for j in range(1,8):
            var k: float = j*side/8.
            h.box(x+k,y,1,side,FAINT)
            h.box(x,y+k,side,1,FAINT)
        for j in range(8):
            h.label(char(65+j),Vector2(x+(j+.5)*side/8.,y-9),12,h.DIM,true,true)
            h.label(str(j+1),Vector2(x-12,y+(j+.5)*side/8.+4),12,h.DIM,true,true)
    h.draw_rect(rect,Color("dcc48e90"),false,scale)
    # Mark fixed landmarks, then the deployment points.
    for obj in game.field.sites[game.region].landmarks:
        var base := _point(Vector2(obj.x+1,obj.y+1))
        var d := (4.1 if large else 1.97)*scale
        h.draw_rect(Rect2(base-Vector2.ONE*d,Vector2.ONE*d*2),INK)
        h.draw_rect(Rect2(base-Vector2.ONE*d*.71,Vector2.ONE*d*1.42),h.PAPER)
    # The camera's ground footprint is clipped at the map boundary.
    var path := PackedVector2Array()
    for c in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN,Vector2.ZERO]:
        var pos: Vector2 = game.field.ground(c*h.size)
        path.append(_point(pos+Vector2(32,32)))
    var boundary := PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])
    for section in Geometry2D.intersect_polyline_with_polygon(path,boundary):
        if section.size()>1: h.draw_polyline(section,Color("f7ead5ac"),maxf(1.,scale*1.35),true)
    if large:
        var routes: Array = game.field.sites[game.region].routes
        for i in range(routes.size()):
            var pt := _point(Vector2(routes[i].x,routes[i].y))
            var color: Color = h.BRASS if game.choice==i else h.PAPER
            _dot(h,pt,12.6*scale,INK)
            h.draw_arc(pt,11.9*scale,0.,TAU,28,color,1.51*scale,true)
            var letter: String = KEYS[i].left(1) if routes.size()>1 else "C"
            h.label(letter,pt/scale+Vector2(0,4),13,color,true,true)
    if game.field.match_mode:
        _objectives(h,game,large)
    if marker.is_finite() and game.by_model.has(game.me):
        var pos: Dictionary = game.by_model[game.me].position
        var origin := _point(Vector2(pos.x,pos.y))
        var pin := _point(marker)
        h.draw_dashed_line(origin,pin,INK,3.6*scale,5.*scale)
        h.draw_dashed_line(origin,pin,h.BRASS,1.91*scale,5.*scale)
        _diamond(h,pin,(10.5 if large else 5.2)*scale)
    for id in game.by_model:
        var t: Dictionary = game.by_model[id]
        if t.health<=0 or t.respawnTicksRemaining>0: continue
        var xy := _point(Vector2(t.position.x,t.position.y))
        var size := (7.25 if large else 4.67)*scale
        var color: Color = MARKS[id-1]
        if id!=game.me:
            _dot(h,xy,size*1.071,INK)
            _dot(h,xy,size*.787,color)
            continue
        var axis: Vector2 = Vector2(1,-1)*game.forward(t.bodyAngle)
        var turret: Vector2 = Vector2(1,-1)*game.forward(t.turretAngle)
        var tip := xy+turret*size*2.89
        h.draw_line(xy,tip,INK,3.99*scale,true)
        h.draw_line(xy,tip,h.PAPER,1.71*scale,true)
        _dot(h,xy,size*1.462,INK)
        h.draw_arc(xy,size*1.497,0,TAU,30,h.PAPER,1.53*scale,true)
        var a := xy+axis*size*1.332
        var b := xy+(-axis+axis.orthogonal()*.846)*size
        var c := xy+(-axis-axis.orthogonal()*.846)*size
        h.draw_colored_polygon(PackedVector2Array([a,b,xy-axis*size*.537,c]),color)

func small(h,game) -> void:
    small_button = Rect2()
    if game.region=="crossing": return
    var x: float = h.area.x-218
    var y := 25.
    h.plate(x,y,191.,217.)
    small_button = Rect2(Vector2(x,y)*h.units,Vector2(191.,217.)*h.units)
    _draw_map(h,game,x+9,y+9,173.,false)
    h.label((h.key("tactical_map") if game.field.match_mode else "M")+"   FIELD MAP",Vector2(x+13,y+205),14,h.BRASS,true)
    h.label("N ↑",Vector2(x+149,y+205),14,h.PAPER,true)

# Icons are samples, independent of the current roster and the fog of war.
const LEGEND := ["Hull","Gun","Visible foe","Landmark","Turret","Mine"]
const CAPTIONS := [22,86,162,275,383,458]

func _match_key(h,me: int,at: Vector2) -> void:
    var s: float = h.units
    for i in LEGEND.size():
        h.label(LEGEND[i],at+Vector2(CAPTIONS[i],5),14,h.DIM,true)
    var hull := PackedVector2Array([Vector2(8,-8),Vector2(15,6),Vector2(8,3),Vector2(1,6)])
    for i in hull.size(): hull[i] = (at+hull[i])*s
    h.draw_colored_polygon(hull,MARKS[me-1])
    h.draw_line((at+Vector2(65,4))*s,(at+Vector2(79,-4))*s,h.PAPER,2.*s,true)
    var x := 130.
    for i in MARKS.size():
        if i==me-1: continue
        _dot(h,(at+Vector2(x,0))*s,4.1*s,MARKS[i])
        x += 10.
    h.box(at.x+260,at.y-3.5,7.,7.,h.PAPER)
    var gun := (at+Vector2(368,0))*s
    h.draw_arc(gun,6.5*s,0.,TAU,14,h.BRASS,2.6*s,true)
    _dot(h,gun,2.925*s,h.BRASS)
    h.draw_line(gun,gun+Vector2(9,-9)*s,h.BRASS,2.535*s,true)
    _mine(h,(at+Vector2(446,0))*s,7.5*s)

func _mine(h,center: Vector2,radius: float) -> void:
    _dot(h,center,radius,INK)
    var offset := Vector2.ONE*radius*.47
    h.draw_line(center-offset,center+offset,h.RED,radius*.43,true)
    offset.x = -offset.x
    h.draw_line(center-offset,center+offset,h.RED,radius*.43,true)

func overlay(h,game) -> void:
    var x: float = roundf(h.area.x*.5-475)
    var y: float = roundf(h.area.y*.5-310)
    var s: float = h.units
    var col := x+563.
    var hover: Vector2 = h.get_viewport().get_mouse_position()/s
    var site: Dictionary = game.field.sites[game.region]
    h.box(0,0,h.area.x,h.area.y,Color("0610169e"))
    h.plate(x,y,950,620)
    h.label(site.title.to_upper(),Vector2(x+33,y+41),22,h.BRASS,true)
    h.label("FIELD MAP    /    NORTH ↑",Vector2(x+320,y+40),15,h.DIM,true)
    _draw_map(h,game,x+33,y+74,503.,true)
    if game.field.match_mode:
        _match_key(h,game.me,Vector2(x+33,y+599))
    else:
        h.label("▲   Hull      ━   Gun      ●   Visible opponent      ▪   Landmark",Vector2(x+34,y+604),14,h.DIM)
    if game.field.match_mode and game.variant.is_empty():
        _orders(h,game,site,col,y,s,hover)
        return
    h.label("CHANGE BATTLEFIELD",Vector2(col,y+41),17,h.PAPER,true)
    h.label("PAUSED",Vector2(x+852,y+41),14,h.BRASS,true)
    field_buttons.clear()
    for i in range(CODE.size()):
        var ry := y+60+i*47
        var hit := Rect2(col,ry,354.,42.)
        field_buttons.append(Rect2(hit.position*s,hit.size*s))
        var selected: bool = CODE[i]==game.region
        h.box(col,ry,354.,42.,Color("42535a") if hit.has_point(hover) else Color("24353b"))
        if not game.field.match_mode or not game.hud.bindings.is_bound(KEY_1+i):
            var key_title: String = game.hud.bindings.key_title(KEY_1+i) if game.field.match_mode else str(i+1)
            h.label(key_title,Vector2(col+15,ry+28),16,h.BRASS,true)
        h.label(game.field.sites[CODE[i]].title,Vector2(col+52,ry+28),18,h.PAPER,true)
        if selected: h.label("HERE",Vector2(col+294,ry+27),13,h.BRASS,true)
    h.label("CHOOSE A START",Vector2(col,y+237),17,h.PAPER,true)
    route_buttons.clear()
    for i in range(site.routes.size()):
        var ry := y+254+i*56
        var hit := Rect2(col,ry,354.,51.)
        route_buttons.append(Rect2(hit.position*s,hit.size*s))
        var selected: bool = game.choice==i or hit.has_point(hover)
        h.box(col,ry,354.,51.,Color("4e493d") if selected else Color("213138"))
        if selected: h.box(col,ry,3,51,h.BRASS)
        h.label(KEYS[i] if site.routes.size()>1 else "CENTER",Vector2(col+15,ry+31),14,h.BRASS,true)
        h.label(site.routes[i].name,Vector2(col+109,ry+32),18,h.PAPER,true)
    var navigation := "↑ ↓   Select       Enter   Deploy"
    if game.field.match_mode:
        var bindings = game.hud.bindings
        if bindings.is_bound(KEY_UP) or bindings.is_bound(KEY_DOWN) or bindings.is_bound(KEY_ENTER):
            navigation = "Click a start to deploy"
    h.label(navigation,Vector2(col,y+454),16,h.DIM,true)
    h.label("Changing maps or deploying restarts the round.",Vector2(col,y+487),15,h.DIM)
    if game.region=="crossing":
        h.label("Your tank and mode stay the same.",Vector2(col,y+511),15,h.DIM)
    else:
        h.label("Click the map to mark a point. Right-click clears it.",Vector2(col,y+511),15,h.BRASS)
    back = Rect2(Vector2(col,y+541)*s,Vector2(354,50)*s)
    h.box(col,y+541,354,50,Color("f3cc88") if back.has_point(hover*s) else Color("dbaf6b"))
    h.label((h.key("tactical_map") if game.field.match_mode else "M")+"   RESUME",Vector2(col+176,y+572),17,INK,true,true)

func _diamond(h,at: Vector2,r: float) -> void:
    var shape:=PackedVector2Array()
    for axis in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
        shape.append(at+axis*r)
    h.draw_polyline(shape,INK,5.33*scale,true)
    h.draw_polyline(shape,h.BRASS,2.45*scale,true)
    _dot(h,at,2.14*scale,h.BRASS)

func bearing(h,game) -> void:
    if not marker.is_finite(): return
    var actual: Vector2 = game.field.vehicles[game.me].position
    var goal := marker-Vector2(32,32)
    var distance := actual.distance_to(goal)
    if distance<1.21:
        marker=Vector2.INF
        return
    var center: Vector2 = game.field.screen(actual,.36)/h.units
    var dest: Vector2 = game.field.screen(goal,.11)/h.units
    var delta := dest-center
    var limit: float = minf(h.area.y*.304,h.area.x*.306)
    var point := center+delta.limit_length(limit)
    _diamond(h,point*h.units,11.*h.units)
    if delta.length()>limit:
        var axis := delta.normalized()
        var tip := point+axis*22
        var back_pt := tip-axis*7.28
        var arrow := PackedVector2Array([(back_pt-axis.orthogonal()*7.36)*h.units,tip*h.units,(back_pt+axis.orthogonal()*7.36)*h.units])
        h.draw_polyline(arrow,INK,5.67*h.units,true)
        h.draw_polyline(arrow,h.BRASS,2.75*h.units,true)
        var at := point+Vector2(0.,-27 if delta.y>0 else 28)
        h.box(at.x-34,at.y-11,68,22,Color("0c181fce"))
        h.label("%d tiles" % roundi(distance),at+Vector2(0,5),14,h.PAPER,true,true)

func _objectives(h,game,large: bool) -> void:
    var w: float = (6.5 if large else 2.68)*scale
    for gun in game.guns:
        var center := _point(Vector2(gun.position.x,gun.position.y))
        var owner := int(gun.ownerPlayerIndex)
        var color: Color = MARKS[owner-1] if owner else h.BRASS
        _dot(h,center,w*1.5,INK)
        h.draw_arc(center,w,0.,TAU,14,color,maxf(1.,w*.4),true)
        if gun.health>0:
            _dot(h,center,w*.45,color)
            var barrel: Vector2 = game.forward(gun.turretAngle)*Vector2(1,-1)
            h.draw_line(center,center+barrel*w*2.,color,w*.39,true)
    for item in game.frame.pickups:
        if not item.isActive: continue
        var center := _point(Vector2(item.position.x,item.position.y))
        var color: Color = game.equipment.SUPPLIES[item.type]
        h.draw_rect(Rect2(center-Vector2.ONE*w,Vector2.ONE*w*2.),INK)
        h.draw_rect(Rect2(center-Vector2.ONE*w*.7,Vector2.ONE*w*1.4),color)
    for mine in game.frame.mines:
        var center := _point(Vector2(mine.position.x,mine.position.y))
        if large: _mine(h,center,w)
        else:
            _dot(h,center,w,INK)
            _dot(h,center,w*.69,h.RED)

func _orders(h,game,site: Dictionary,col: float,y: float,s: float,hover: Vector2) -> void:
    field_buttons.clear()
    route_buttons.clear()
    h.label("BATTLEFIELD",Vector2(col,y+41),17,h.PAPER,true)
    h.label("PAUSED" if game.solo else "LIVE",Vector2(col+276,y+41),14,h.BRASS,true)
    for i in range(site.routes.size()):
        var ry := y+66+i*41
        h.box(col,ry,354.,37.,Color("24353b"))
        h.label(KEYS[i],Vector2(col+15,ry+24),14,h.BRASS,true)
        h.label(site.routes[i].name,Vector2(col+109,ry+25),17,h.PAPER,true)
    if not site.routes:
        h.label("Training targets stay put and hold fire.",Vector2(col,y+102),16,h.DIM)
    h.label("TURRETS   /   MINES",Vector2(col,y+226),15,h.BRASS,true)
    var seconds := int(game.hud.match_rules.get("turretDefenseSeconds",0))
    var objective := "◎    Last hit captures. Defend for %d s."%seconds if seconds>0 else "◎    Destroy a turret to capture it."
    h.label(objective,Vector2(col,y+256),16,h.PAPER)
    h.label("●    %s drops a mine behind your tracks."%h.key("mine"),Vector2(col,y+282),16,h.PAPER)
    h.label("POWER-UPS",Vector2(col,y+326),15,h.BRASS,true)
    var i := 0
    for kind in ["health","shield","speed","ammo","attackBoost","nuke"]:
        var cx := col+183.*(i%2)
        var cy := y+346+floori(i/2.)*31
        h.box(cx,cy,11,11,game.equipment.SUPPLIES[kind])
        h.label(game.hud.pickup_guide[kind].get_slice("\n",0),Vector2(cx+20,cy+11),14,h.PAPER,true)
        i+=1
    h.label("Click to place a waypoint. Right-click to clear.",Vector2(col,y+478),15,h.DIM)
    h.label("Solo pauses here. Online battles stay live.",Vector2(col,y+504),15,h.DIM)
    back=Rect2(Vector2(col,y+541)*s,Vector2(354,50)*s)
    h.box(col,y+541,354,50,Color("f3cc88") if back.has_point(hover*s) else Color("dbaf6b"))
    h.label(h.key("tactical_map")+"   RESUME",Vector2(col+176,y+572),17,INK,true,true)
