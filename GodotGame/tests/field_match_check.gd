extends SceneTree
## Driven from CrossingMatchTests with native snapshots and the bundled art pack.
var failures := []
var checks := 0

func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures.append(message)
		printerr(message)

func key(game, code: int):
	var event=InputEventKey.new()
	event.pressed=true
	event.physical_keycode=code
	game._unhandled_input(event)

class FieldWire:
	var requests=[]
	func get_status():return StreamPeerTCP.STATUS_CONNECTED
	func put_data(bytes: PackedByteArray):
		var message=JSON.parse_string(bytes.get_string_from_utf8())
		if message.type=="crossing":requests.append(message.lessonAction)

func click(at: Vector2):
	for pressed in [true,false]:
		var event=InputEventMouseButton.new()
		event.position=at
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		root.push_input(event,true)

func check_remapped_commands(game,frames):
	var wire=FieldWire.new()
	var previous=[game.peer,game.focused,game.hud.settings_path]
	game.peer=wire
	game.focused=true
	var hud=game.hud
	hud.settings_path="user://field-commands-%d.cfg"%Time.get_ticks_usec()
	var bindings=hud.bindings
	for sample in [[KEY_B,"ability",0,"START BATTLE","river/1/vanguard/duel"],
			[KEY_B,"ability",1,"FREE DRIVE","river/1/vanguard/range"],
			[KEY_N,"mine",0,"NEXT START","river/2/vanguard/range"],
			[KEY_T,"mine",0,"CHANGE TANK","river/1/juggernaut/range"],
			[KEY_2,"mine",0,"CANYON PASS","canyon/1/vanguard/range"],
			[KEY_R,"ability",0,"RESTART ROUND","river/1/vanguard/range"],
			[KEY_R,"ability",1,"SWITCH SIDES","river/1/vanguard/duel"]]:
		var packet=frames[sample[2]].duplicate(true)
		packet.studyRound=game.round_id+1
		game.consume(packet)
		await process_frame
		bindings.reset()
		check(bindings.rebind(sample[1],sample[0])=="","Shortcut displaced a valid binding")
		check(hud.save_settings()==OK,"Cannot save a custom field profile")
		bindings.reset()
		var config=ConfigFile.new()
		check(config.load(hud.settings_path)==OK,"Cannot load a custom field profile")
		bindings.load_settings(config)
		wire.requests.clear()
		key(game,sample[0])
		var actions=game.feedback.queue
		check(actions.size()==1 and actions[0].kind==sample[1] and wire.requests.is_empty(),"Remapped key also redeployed: "+sample[3])
		key(game,KEY_ESCAPE)
		if sample[3]=="SWITCH SIDES":
			packet=packet.duplicate(true)
			packet.snapshot.winnerPlayerIndex=0
			game.consume(packet)
		await process_frame
		await process_frame
		var buttons=hud.menu_stack.find_children("*","Button",true,false).filter(
			func(b):return b.is_visible_in_tree() and b.text==sample[3])
		check(buttons.size()==1,"Missing unshadowed menu action: "+sample[3])
		if buttons.size()==1:
			var center=buttons[0].get_global_rect().get_center()
			check(hud.menu_scroll.get_global_rect().has_point(center),"Field command out of view: "+sample[3])
			click(center)
			check(wire.requests==[sample[4]] and game.pending and not game.paused,"Wrong menu deployment: "+sample[3])
			check(game.feedback.queue.is_empty(),"Menu action retained a weapon press")
		if game.paused:key(game,KEY_ESCAPE)
	var drive=frames[0].duplicate(true)
	drive.studyRound=game.round_id+1
	game.consume(drive)
	wire.requests.clear()
	key(game,KEY_ESCAPE)
	bindings.reset()
	hud.update_hints()
	check(hud.field_buttons[KEY_R].text=="R   RESTART ROUND","Reset left a stale field hint")
	check(bindings.rebind("ability",KEY_F)=="" and bindings.rebind("mine",KEY_ENTER)=="","Map or HUD key was reserved")
	hud.update_hints()
	check(hud.field_buttons[KEY_F].text=="HIDE INSTRUMENTS","Stale key after rebinding in the open menu")
	await process_frame
	await process_frame
	click(hud.field_buttons[KEY_F].get_global_rect().get_center())
	check(game.sights.hud_hidden and not game.paused and wire.requests.is_empty(),"Hide instruments redeployed or failed")
	key(game,KEY_ESCAPE)
	check(hud.field_buttons[KEY_F].text=="SHOW INSTRUMENTS","Missing restore action for hidden instruments")
	await process_frame
	click(hud.field_buttons[KEY_F].get_global_rect().get_center())
	key(game,KEY_TAB)
	key(game,KEY_ENTER)
	check(game.map_open and wire.requests.is_empty(),"Rebound Enter deployed from the map")
	game.sights.queue_redraw()
	await process_frame
	await process_frame
	var routes=game.sights.chart.route_buttons
	check(routes.size()==3,"Remapping removed clickable starts")
	if routes.size()==3:click(routes[0].get_center())
	check(wire.requests==["river/0/vanguard/range"] and game.pending,"Clicking a start did not deploy once")
	game.consume(frames[4])
	await process_frame
	key(game,KEY_ESCAPE)
	check(not hud.field_commands.is_visible_in_tree(),"Online session exposed field controls")
	var lobby_visible=false
	for button in hud.menu_stack.find_children("*","Button",true,false):
		if button.text=="LOBBY  /  FRIENDS":lobby_visible=button.is_visible_in_tree()
		if button.text.ends_with("START BATTLE") or button.text.ends_with("RESTART ROUND"):
			check(not button.is_visible_in_tree(),"Online session exposed a field command")
	check(lobby_visible,"Escape menu lost the lobby action")
	key(game,KEY_ESCAPE)
	bindings.reset()
	DirAccess.remove_absolute(hud.settings_path)
	DirAccess.remove_absolute(hud.settings_path+".controls.json")
	game.peer=previous[0]
	game.focused=previous[1]
	hud.settings_path=previous[2]

func check_tracks(game):
	var fx=game.ground_fx
	var batch: MultiMesh=fx.tracks.multimesh
	check(batch.instance_count==128 and batch.visible_instance_count==0,"Wrong initial tread capacity")
	var origin=Vector3(16,.018,-18)
	fx.observe(1,origin,0.,"road")
	fx.observe(1,origin+Vector3.RIGHT,0.,"bridge")
	fx.observe(1,origin+Vector3.RIGHT*2.,0.,"water")
	fx.observe(1,origin+Vector3.RIGHT*5.,0.,"road")
	check(batch.visible_instance_count==0,"Water or a teleport left tracks")
	fx.observe(1,origin+Vector3.RIGHT*6.,0.,"road")
	check(batch.visible_instance_count==2,"Treads did not stamp a pair")
	var left:=Vector3(21.52,.034,-18)
	check(fx.mark_transform(origin+Vector3.RIGHT*6.,Basis.IDENTITY,-1).origin.is_equal_approx(left),"Left tread offset changed")
	check(fx.mark_transform(origin,Basis(Vector3.UP,PI*.5),1).origin.is_equal_approx(Vector3(16,.034,-18.48)),"Right tread did not turn with hull")
	# The headless dummy driver does not store instance buffers. Check uploads on Metal.
	if DisplayServer.get_name()!="headless":
		check(batch.get_instance_transform(0).origin.is_equal_approx(left),"Uploaded tread position changed")
		check(is_equal_approx(batch.get_instance_custom_data(1).r,18.),"Wrong uploaded expiry")
	fx.advance(16.5,game.mask,false)
	fx.suspend()
	check(is_equal_approx(fx.track_time,16.5) and fx.tracks.visible,"Suspension removed the live tracks")
	fx.advance(.1,game.mask,true)
	fx.observe(1,origin,0.,"road")
	fx.observe(1,origin+Vector3.RIGHT,0.,"road")
	check(not fx.tracks.visible and fx.cursor==2,"Reduced effects made new marks")
	fx.advance(.1,game.mask,false)
	check(fx.tracks.visible,"Reduced effects lost active marks")
	fx.advance(1.4,game.mask,false)
	check(not fx.tracks.visible and batch.visible_instance_count==0,"Expired tracks stayed visible")
	fx.suspend()
	for i in 71:fx.observe(1,origin+Vector3.RIGHT*i*.25,PI*.5,"road")
	check(batch.visible_instance_count==128 and fx.cursor==140,"Tread buffer grew or stopped accepting marks")

func check_instruments(sights):
	check(sights.cannon_readout(1,true)=="0.1 s","Last chambering tick reads as ready")
	check(sights.cannon_readout(0,true)=="READY","Missing ready signal")
	check(sights.cannon_readout(0,false)=="—" and sights.cannon_readout(30,false)=="—","Unavailable cannon shows a timer")
	for example in [[150,"5.0 s"],[225,"7.5 s"],[300,"10.0 s"],[86,"2.9 s"],[3600,"120 s"]]:
		check(sights.cannon_readout(example[0],true)==example[1],"Incorrect class or modified reload time")
	check(sights.armor_ink(.28,Color.BLUE)==sights.RED and sights.armor_ink(.29,Color.BLUE)==Color.BLUE,"Armor danger signal lost")

func check_control_rows(game):
	var replay=GDScript.new()
	replay.source_code="""
extends "res://match_sights.gd"
var panel: Rect2
var rows=[]
func plate(x: float,y: float,w: float,h: float) -> void:
    panel=Rect2(x,y,w,h)
func box(_x: float,_y: float,_w: float,_h: float,_ink: Color) -> void:pass
func _armor_and_cannon(_x: float,_y: float,_t: Dictionary,_alive: bool) -> void:pass
func _utilities(_x: float,_y: float,_t: Dictionary,_alive: bool) -> void:pass
func label(text: String, at: Vector2, px: int, _color:=PAPER, bold:=false, _centered:=false) -> void:
    var font=strong if bold else face
    var pts=roundi(px*units)
    rows.append([text,(at*units).round(),pts,font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x])
func measure(pixels: Vector2, preference: float):
    size=pixels
    game.hud.ui_scale=preference
    _draw() # Use the packed HUD scale calculation, with an empty loading frame.
    rows.clear()
    _instruments({},true)
"""
	if replay.reload()!=OK:
		check(false,"Cannot observe the packed control rows")
		return
	var view=replay.new()
	view.strong=game.sights.strong
	view.face=game.sights.face
	var bindings=game.hud.bindings
	view.game={"frame":{},"hud":{"bindings":bindings},"variant":"","duel":false}
	var remaps={"drive_forward":KEY_PAGEUP,"drive_back":KEY_PAGEDOWN,"turn_left":KEY_BACKSPACE,
		"turn_right":KEY_DELETE,"tactical_map":KEY_INSERT,"inspect":KEY_CAPSLOCK}
	for custom in [false,true]:
		if custom:
			for action in remaps:check(bindings.rebind(action,remaps[action])=="","Cannot bind "+action)
		for drive in [false,true]:
			view.game.variant="river/1/vanguard/range" if drive else ""
			for pixels in [Vector2(810,520),Vector2(1440,900),Vector2(2560,1600)]:
				for scale in [.75,1.,1.5]:
					view.measure(pixels,scale)
					check(view.rows.size()==2,"Missing control row")
					var left=roundf((view.panel.position.x+18.)*view.units)
					var right=floorf((view.panel.end.x-18.)*view.units)
					for i in view.rows.size():
						var row=view.rows[i]
						check(row[1].x==left and left+row[3]<=right,"Control row overflow at %s x%s: %s"%[pixels,scale,row[0]])
						check(row[1].y==roundf((view.panel.position.y+[28.,53.][i])*view.units),"Control baseline shifted")
						if not custom:check(row[2]==roundi([16,15][i]*view.units),"Default control hint shrank")
					var top=view.rows[0][0]
					var bottom=view.rows[1][0]
					for word in ["Drive","Steer","Click","Fire"]:check(top.contains(word),"Missing "+word)
					if custom:
						for word in ["PGUP","PGDN","BKSP","DEL"]:check(top.contains(word),"Missing "+word)
					if drive:
						for word in ["Tank","Reset","Hide","Menu"]:check(bottom.contains(word),"Missing "+word)
						check(not bottom.contains("Lobby"),"Escape claims to go directly to the lobby")
					else:
						for word in ["Map","Inspect","Menu",view.cap_text("tactical_map"),view.cap_text("inspect")]:
							check(bottom.contains(word),"Missing "+word)
	for line in ["PAGEUP PAGEDOWN   Drive     BACKSPACE DELETE   Steer     Click   Fire",
			"PGUP PGDN   Drive     BKSP DEL   Steer     Click   Fire"]:
		check(view.strong.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x>329.,"Overflow control fits unexpectedly")
	bindings.reset()
	view.free()

func check_cutaway_pose(field, id: int):
	var vehicle=field.vehicles[id]
	var name=["blue","red","gold","green"][id-1]
	var center=vehicle.root.global_position if vehicle.root.visible else Vector3(90,0,90)
	var tip=-vehicle.turret.global_basis.z*vehicle.length
	var bore=Vector2(tip.x-.134,tip.z-.266)
	for mat in field.cutaways:
		check(mat.get_shader_parameter(name)==center,"Wrong cutaway center for "+name)
		check(mat.get_shader_parameter(name+"_bore")==bore,"Wrong cutaway bore for "+name)

func check_cutaways(field):
	check(field.vehicles.size()==4 and field.cutaways.size()>1,"Missing cutaway fixture")
	var probe=field.cutaways[0]
	for id in range(1,5):
		var v=field.vehicles[id]
		var name=["blue","red","gold","green"][id-1]
		var position=v.root.position
		var angle=v.turret.rotation
		var visible=v.root.visible
		var damage=v.damage
		var phase=v.phase
		v.root.show()
		field.paint_vehicle(id,v)
		check_cutaway_pose(field,id)
		# Temporary sentinels reveal a redundant write even if its value was identical.
		probe.set_shader_parameter(name,Vector3.ONE)
		probe.set_shader_parameter(name+"_bore",Vector2.ONE)
		v.damage=.41
		v.phase=1.25
		field.paint_vehicle(id,v)
		check(probe.get_shader_parameter(name)==Vector3.ONE and probe.get_shader_parameter(name+"_bore")==Vector2.ONE,"Rewrote stationary cutaway")
		for part in ["Foundry","Enamel","Tracks"]:
			var mat=field.finishes.get(str(id)+part)
			if mat:check(is_equal_approx(mat.get_shader_parameter("hit"),.41),"Lost stationary hit")
		check(is_equal_approx(field.finishes[str(id)+"Tracks"].get_shader_parameter("tread_phase"),1.25),"Lost stationary tread update")
		v.root.position.x+=0.125
		field.paint_vehicle(id,v)
		check(probe.get_shader_parameter(name)==v.root.global_position and probe.get_shader_parameter(name+"_bore")==Vector2.ONE,"Movement rewrote bearing or lost center")
		probe.set_shader_parameter(name,Vector3.ONE)
		v.turret.rotation.y+=.3
		field.paint_vehicle(id,v)
		check(probe.get_shader_parameter(name)==Vector3.ONE,"Aiming rewrote the center")
		probe.set_shader_parameter(name,v.root.global_position)
		check_cutaway_pose(field,id)
		v.root.hide()
		field.paint_vehicle(id,v)
		check_cutaway_pose(field,id)
		v.root.show()
		field.paint_vehicle(id,v)
		check_cutaway_pose(field,id)
		v.root.position=position
		v.root.visible=visible
		v.turret.rotation=angle
		v.damage=damage
		v.phase=phase
		field.paint_vehicle(id,v)
	# Each new material needs all players, without refreshing the old ones.
	var existing=field.cutaways.duplicate()
	var fresh=ShaderMaterial.new()
	fresh.shader=probe.shader
	field.cutaways.append(fresh)
	for id in range(1,5):
		var name=["blue","red","gold","green"][id-1]
		var center=probe.get_shader_parameter(name)
		var bore=probe.get_shader_parameter(name+"_bore")
		for mat in existing:
			mat.set_shader_parameter(name,Vector3.ONE)
			mat.set_shader_parameter(name+"_bore",Vector2.ONE)
		field.paint_vehicle(id,field.vehicles[id])
		for mat in existing:
			check(mat.get_shader_parameter(name)==Vector3.ONE and mat.get_shader_parameter(name+"_bore")==Vector2.ONE,"Appending a material repainted an existing one")
			mat.set_shader_parameter(name,center)
			mat.set_shader_parameter(name+"_bore",bore)
		check_cutaway_pose(field,id)
	field.cutaways.pop_back()
	for id in field.vehicles:field.paint_vehicle(id,field.vehicles[id])

func check_field_setup(field, grid: Array):
	var scene=field.large
	check(scene.tiles.is_empty() and scene.occupied.is_empty() and scene.specimens.is_empty(),"Field retained construction data")
	check(grid.size()==4096 and field.terrain==grid,"Field discarded live terrain")
	check(not field.cover.is_empty(),"Missing destructible cover")
	if field.cover.is_empty() or grid.size()!=4096:return
	var cell=field.cover.keys()[0]
	var piece=field.cover[cell]
	check(piece.visible and grid[cell] in ["wall","barricade"],"Cover missing at deployment")
	var opened=grid.duplicate()
	opened[cell]="groundB"
	field.update_terrain(opened)
	check(not piece.visible and field.terrain[cell]=="groundB","Cover ignored updated terrain")
	field.update_terrain(grid)
	check(field.large==scene and piece.visible and field.cover[cell]==piece,"Restoring cover rebuilt the field")

func check_clear_field(game):
	var field=game.field
	var texture=field.fog_texture
	var clear=PackedByteArray()
	clear.resize(4096)
	field.set_mask(clear)
	check(field.fog.get_shader_parameter("all_clear")==true,"Clear field still samples visibility")
	field.set_mask(clear.slice(0,4095))
	check(field.fog.get_shader_parameter("all_clear")==true,"Short mask changed clear state")
	for edge in [[0,1],[2047,174],[4095,255]]:
		var mask=clear.duplicate()
		mask[edge[0]]=edge[1]
		field.set_mask(mask)
		check(field.fog.get_shader_parameter("all_clear")==false,"A single nonzero cell did not restore mist")
		check(field.fog_texture==texture and field.fog.get_shader_parameter("memory")==texture,"Fog shortcut replaced shared texture")
		field.set_mask(PackedByteArray())
		check(field.fog.get_shader_parameter("all_clear")==false,"Empty update revealed hidden terrain")
		if DisplayServer.get_name()!="headless":
			check(texture.get_image().get_data()==mask,"Nonzero cell missing from effects texture")
		field.set_mask(clear)
		check(field.fog.get_shader_parameter("all_clear")==true,"Clearing the last cell left the old mist")
		if DisplayServer.get_name()!="headless":
			check(texture.get_image().get_data()==clear,"Clear field left stale effects mask")
	field.set_mask(game.mask)

# The field pack mounts at launch. Observe the live drawing calls with a
# fixed projection so the test can cover the viewport edge and fog as well.
class MarkerProjection:
	var anchor := Vector2(560,300)
	var span := 24.
	var vehicles := {1:{"position":Vector2.ZERO}}
	var tank_center := Vector2(560,220)
	func screen(_pos: Vector2, _height: float) -> Vector2:
		if _height==.5:return tank_center
		return anchor

func check_turret_tags(game):
	var recorder=GDScript.new()
	recorder.source_code="""
extends "res://match_sights.gd"
var words=[]
var colors=[]
var bars=[]
var panel=Rect2()
func label(text: String, _at: Vector2, _px: int, ink:=PAPER, _bold:=false, _centered:=false) -> void:
    words.append(text)
    colors.append(ink)
func box(_x: float, y: float, w: float, h: float, _color: Color) -> void:
    if _color in [INK,SHADE]:
        panel=Rect2(_x,y,w,h)
    if h==3 and y==panel.end.y-5:
        bars.append(w)
func show_gun(tank,notice:=Rect2()):
    words.clear()
    colors.clear()
    bars.clear()
    panel=Rect2()
    _equipment(tank,notice)
    return words
"""
	if recorder.reload()!=OK:
		check(false,"Could not capture field marker draws")
		return
	var view=recorder.new()
	view.strong=game.sights.strong
	view.area=Vector2(1120,668)
	var gun=game.guns[0].duplicate(true)
	var tank={"position":gun.position.duplicate(),"health":90,"respawnTicksRemaining":0}
	var cell=int(gun.position.y)*64+int(gun.position.x)
	var mask=PackedByteArray()
	mask.resize(4096)
	view.game={"field":MarkerProjection.new(),"me":1,"guns":[gun],"mask":mask,
		"frame":{"pickups":[],"mines":[],"tanks":[]},"equipment":game.equipment,"focused":true,
		"paused":false,"connection_stale":false,"remote_host_stalled":false,"pending":false,
		"inspecting":false,"map_open":false,"artillery_aim":false}
	for owner in [0,2,1]:
		gun.ownerPlayerIndex=owner
		gun.health=17
		gun.maxHealth=35
		var title=["NEUTRAL TURRET","YOUR TURRET","P2 TURRET"][owner]
		var lines=view.show_gun(tank)
		check(title+"  17 HP" in lines,"Wrong turret heading or health")
		check(not view.colors.is_empty() and view.colors[0]==game.equipment.COLORS[owner],"Turret ownership tint lost")
		check(("LAST HIT CAPTURES" in lines)==(owner!=1),"Wrong turret takeover hint")
		check(view.bars.size()==2 and is_equal_approx(view.bars[1]/view.bars[0],17./35.),"Turret rail ignored training health")
		gun.health=0
		for duration in [[117,"REBUILDING  3.9 s"],[1,"REBUILDING  0.1 s"],[0,"OFFLINE"]]:
			gun.respawnTicksRemaining=duration[0]
			check(view.show_gun(tank)==[title,duration[1]] and view.bars.is_empty(),"Turret repair label or owner lost")
	gun.health=200
	gun.maxHealth=200
	gun.ownerPlayerIndex=1
	gun.defense={"ticks":444,"requiredTicks":900,"status":"holding"}
	for cue in [["away","HOLD WITHIN 5 TILES"],["holding","DEFEND  15.2 s"],["contested","CONTESTED  15.2 s"],["secured","DEFENSE  +1"]]:
		gun.defense.status=cue[0]
		check(view.show_gun(tank)==["YOUR TURRET  200 HP",cue[1]],"Missing or inaccurate defense readout")
		check(view.bars.size()==2,"Defense displaced the gun health rail")
		var width=view.strong.get_string_size(cue[1],HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		check(view.panel.size.x>=width+39,"Defense caption clipped")
	gun.ownerPlayerIndex=2
	check("DEFENSE  +1" not in view.show_gun(tank),"Exposed the rival's defense state")
	gun.erase("defense")
	gun.ownerPlayerIndex=0
	for fog in [1,174,255]:
		view.game.mask[cell]=fog
		check(view.show_gun(tank).is_empty() and view.bars.is_empty(),"Turret label revealed a remembered position")
	view.game.mask[cell]=0
	check("LAST HIT CAPTURES" in view.show_gun(tank),"Revealed turret stayed hidden")
	tank.position.x+=6
	check(view.show_gun(tank)==["NEUTRAL TURRET  200 HP"],"Distant turret showed a capture prompt")
	tank.position.x-=6
	view.game.inspecting=true
	check(view.show_gun(tank)==["NEUTRAL TURRET  200 HP"],"Inspect offered capture")
	view.game.inspecting=false
	var hint=Rect2(335,509,450,41)
	var effects=Rect2(27,519,410,34)
	var detail=["NEUTRAL TURRET  200 HP","LAST HIT CAPTURES"]
	for layout in [[560,Rect2(),557],[900,Rect2(),565],[560,hint,504],[200,effects,514]]:
		view.game.field.anchor=Vector2(layout[0],630)
		check(view.show_gun(tank,layout[1])==detail and view.bars.size()==2,"Lifted turret lost capture or health")
		check(is_equal_approx(view.panel.get_center().x,layout[0]) and view.panel.end.y==layout[2],"Turret crossed a lower HUD panel or moved sideways")
	var half=9.+view.strong.get_string_size("NEUTRAL TURRET  200",HORIZONTAL_ALIGNMENT_LEFT,-1,13).x*.5
	view.game.field.anchor=Vector2(half+1,623)
	check(view.show_gun(tank,effects)==["NEUTRAL TURRET  200"] and view.panel.end.y==514,"Compact marker behind effects")
	view.game.field.anchor=Vector2(560,658)
	check(view.show_gun(tank,hint).is_empty(),"Offscreen gun was pulled into view")
	view.game.field.anchor=Vector2(560,300)
	check(view.show_gun(tank,hint)==detail and view.panel.end.y==300,"Clear turret moved away from its mount")
	tank.playerIndex=1
	view.game.frame.tanks=[tank]
	check(view.show_gun(tank,hint)==detail and view.panel.position.y>300,"Turret card covered the player's barrel")
	view.game.field.tank_center=Vector2(560,280)
	check(view.show_gun(tank,hint)==detail and not view.panel.has_point(view.game.field.tank_center),"Turret label covered a tank on the ring")
	view.game.frame.tanks=[]
	check(view.show_gun(tank,hint)==detail and view.panel.end.y==300,"Hidden tank changed a visible turret label")
	view.game.field.anchor.y=26
	check(view.show_gun(tank)==["NEUTRAL TURRET  200"],"Compact turret marker lost at top edge")
	view.free()

func check_rings(game):
	var kit=game.equipment
	var shapes=[]
	for spec in [[.884,.014],[.507,.011],[.309,.012],[.754,.021]]:
		var a=kit.ring(spec[0],Color.RED,spec[1])
		var b=kit.ring(spec[0],Color.BLUE,spec[1])
		check(a!=b and a.mesh==b.mesh,"Duplicate ring geometry")
		check(a.mesh not in shapes and a.mesh is TorusMesh,"Distinct ring profiles collapsed")
		shapes.append(a.mesh)
		check(is_equal_approx(a.mesh.inner_radius,spec[0]-spec[1]) and is_equal_approx(a.mesh.outer_radius,spec[0]+spec[1]),"Ring size changed")
		check(a.mesh.rings==64 and a.mesh.ring_segments==6 and a.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Ring topology or shadow changed")
		a.visible=false
		a.position.x=9.
		check(b.visible and b.position.is_equal_approx(Vector3(0,.035,0)),"Rings share visibility or transforms")
		check(a.material_override!=b.material_override and b.material_override.emission==Color.BLUE,"Rings share their color override")
		a.free()
		b.free()
	var wide=kit.ring(.507,Color.WHITE,.021)
	check(wide.mesh not in shapes and is_equal_approx(wide.mesh.inner_radius,.486),"Ring key ignored width or radius")
	wide.free()
	check(game.tanks[1].node.get_node("protection").mesh==shapes[0],"Protection ring missed shared shape")
	var supply=game.objects["pickup%d"%int(game.frame.pickups[0].id)].node
	check(supply.get_children().any(func(child):return child is MeshInstance3D and child.mesh==shapes[1]),"Supply ring missed shared shape")
	var mine=kit.mine()
	var original=game.objects.mine1.rim
	var lamp=original.material_override
	kit.arm(mine,1)
	var waiting=mine.rim.material_override
	kit.arm(mine,0)
	check(mine.rim.mesh==shapes[2] and original.mesh==shapes[2],"Arming replaced the shared shape")
	check(original.material_override==lamp and mine.rim.material_override!=waiting and mine.primer.material_override==mine.rim.material_override,"Arming affected another mine or lost the primer")
	mine.node.free()
	var gun=kit.battery()
	var other=game.objects.pillbox1.rim
	lamp=other.material_override
	kit.aim(gun,{"ownerPlayerIndex":2,"turretAngle":.1,"health":0})
	check(gun.rim.mesh==shapes[3] and other.mesh==shapes[3],"Captured turret lost the shared rim")
	check(other.material_override==lamp and gun.rim.material_override.emission==kit.COLORS[2],"Turret capture changed the wrong color")
	gun.node.free()

func check_chart_veil(game):
	var chart=game.sights.chart
	var texture=chart.shade
	var input=PackedByteArray()
	input.resize(4096)
	# Exercise all 256 values in a non-symmetric field, including four corners.
	for i in 4096:input[i]=(i+17*floori(i/64.))%256
	input[0]=0
	input[63]=1
	input[4032]=174
	input[4095]=255
	var blank=input.duplicate()
	blank.fill(0)
	var hidden=input.duplicate()
	hidden.fill(255)
	var previous=PackedByteArray()
	for mask in [blank,input,hidden,input]:
		var expected=Image.create(64,64,false,Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var value=mask[y*64+x]
				var alpha=.35 if value==255 else (.19 if value!=0 else .0)
				expected.set_pixel(x,63-y,Color(.016,.061,.094,alpha))
		var reference=expected.get_data()
		check(reference!=previous,"Chart visibility control did not change")
		previous=reference
		var original=mask.duplicate()
		check(chart._veil(mask).get_data()==reference,"Chart changed RGBA values or north-up orientation")
		chart.remember(mask)
		check(texture==chart.shade and original==mask,"Chart changed a shared mask or replaced its texture")
		if DisplayServer.get_name()!="headless":
			check(texture.get_image().get_data()==reference,"Uploaded chart shade differs from CPU mask")
	for invalid in [PackedByteArray(),input.slice(0,4095),input+PackedByteArray([1])]:
		chart.remember(invalid)
		check(chart.shade==texture,"Invalid input replaced the chart shade")
		if DisplayServer.get_name()!="headless":
			check(texture.get_image().get_data()==previous,"Invalid input cleared the last good shade")
	chart.remember(game.mask)

func check_hidden_chart(game,source,next_field):
	var recorder=GDScript.new()
	recorder.source_code="""
extends "res://chart.gd"
var uploads=[]
var draws=[]
func remember(mask: PackedByteArray) -> void:
    uploads.append(mask.duplicate())
    super.remember(mask)
func _draw_map(h,game,x: float,y: float,side: float,large: bool) -> void:
    draws.append([large,uploads.size()])
    super._draw_map(h,game,x,y,side,large)
"""
	if recorder.reload()!=OK:
		check(false,"Could not observe chart uploads")
		return
	var chart=recorder.new()
	game.sights.chart=chart
	chart.refresh(game)
	var shade=chart.shade
	var fog=game.field.fog_texture
	var delta=source.duplicate(true)
	delta.erase("terrain")
	for large in [true,false]:
		game.hud.show_map=false
		chart.uploads.clear()
		chart.draws.clear()
		var mask=game.mask.duplicate()
		for cell in [63,410,3761]:
			mask[cell]=174 if mask[cell]==0 else 255
			delta.fog=Marshalls.raw_to_base64(mask)
			game.consume(delta)
			check(game.mask==mask and game.field.fog_texture==fog,"Hidden chart delayed the world mask")
			if DisplayServer.get_name()!="headless":
				check(fog.get_image().get_data()==mask,"World fog texture did not follow packet")
			game.sights.queue_redraw()
			await process_frame
			await process_frame
		check(chart.uploads.is_empty() and chart.draws.is_empty(),"Hidden fog burst uploaded or drew the chart")
		if large:key(game,KEY_TAB)
		else:game.hud.show_map=true
		for redraw in 2:
			game.sights.queue_redraw()
			await process_frame
			await process_frame
			check(chart.uploads==[mask] and chart.shade==shade,"Reveal must upload the latest mask once")
			check(not chart.draws.is_empty() and chart.draws[0]==[large,1],"Stale first chart draw")
			if DisplayServer.get_name()!="headless":
				check(shade.get_image().get_data()==chart._veil(mask).get_data(),"Visible chart shade is stale")
		if large:key(game,KEY_ESCAPE)
	delta.fog=source.fog
	game.consume(delta)
	game.sights.queue_redraw()
	await process_frame
	await process_frame
	check(chart.uploads.size()==2 and chart.uploads.back()==game.mask,"Visible minimap lost its update")
	game.hud.show_map=false
	var old=game.mask.duplicate()
	old[133]=255
	delta.fog=Marshalls.raw_to_base64(old)
	game.consume(delta)
	chart.uploads.clear()
	game.consume(next_field)
	check(chart.uploads==[game.mask] and game.mask!=old,"Full deployment did not refresh immediately")
	game.hud.show_map=true
	game.sights.queue_redraw()
	await process_frame
	await process_frame
	check(chart.uploads==[game.mask],"Prior deployment's pending fog survived the switch")

func check_aerial(chart,region):
	var path="res://charts/"+region+".png" if region in ["river","canyon"] else ""
	for name in ["river","canyon"]:
		var asset="res://charts/"+name+".png"
		check(ResourceLoader.has_cached(asset)==(asset==path),"Unexpected chart residency for "+name+" on "+region)
	if path.is_empty():
		check(chart.aerial==null,"Inactive aerial retained on "+region)
	else:
		check(chart.aerial!=null and chart.aerial.resource_path==path and chart.aerial.get_size()==Vector2(1024,1024),"Wrong active chart on "+region)

func check_delayed_structures(game):
	var chart=game.sights.chart.get_script().new()
	var tiles=[]
	tiles.resize(4096)
	tiles.fill("groundA")
	var field={"region":"river","field":{"terrain":tiles},"mask":game.mask}
	var reference=Image.create(64,64,false,Image.FORMAT_RGBA8)
	tiles[0]="wall"
	chart.refresh(field)
	tiles[0]="groundA"
	tiles[63]="barricade"
	tiles[4032]="wall"
	reference.set_pixel(63,63,Color("b48b53"))
	reference.set_pixel(0,0,Color("c9c4a3"))
	chart.refresh(field)
	check(chart.structures==null and chart.pending_structures.get_data()==reference.get_data(),"Delayed overlay kept a missing wall or lost an addition")
	var texture=chart._structure_texture()
	check(texture!=null and chart.pending_structures==null and chart._structure_texture()==texture,"Map reopen rebuilt a clean structure layer")
	if DisplayServer.get_name()!="headless":
		reference.resize(512,512,Image.INTERPOLATE_NEAREST)
		check(texture.get_image().get_data()==reference.get_data(),"First aerial image differs from the current walls")
	tiles.fill("road")
	chart.refresh(field)
	check(chart._structure_texture()==texture,"Editing walls replaced the expanded texture")
	if DisplayServer.get_name()!="headless":
		reference.fill(Color(0,0,0,0))
		check(texture.get_image().get_data()==reference.get_data(),"A destroyed wall stayed on the full chart")

class ChartInk:
	const RED=Color("fe8e66")
	const DIM=Color("b8c5c5")
	const PAPER=Color("f4ebd6")
	const BRASS=Color("f4c373")
	var units=1.
	var words=[]
	var dots=[]
	var hull
	var strokes=[]
	func label(title,at,points,_color,_bold):words.append([title,at,points])
	func draw_texture_rect(_disc,rect,_tile,color):dots.append([rect,color])
	func draw_colored_polygon(_shape,color):hull=color
	func draw_line(a,b,color,width,_smooth):
		if color==RED:strokes.append([a,b,width])
	func draw_arc(_pos,_radius,_start,_end,_count,_color,_width,_smooth):pass
	func box(_x,_y,_w,_h,_color):pass

func check_chart_key(sights):
	var chart=sights.chart.get_script().new()
	chart.rect=Rect2(0,0,640,640)
	var state={"frame":{"mines":[],"pickups":[]},"guns":[]}
	var ink=ChartInk.new()
	chart._objectives(ink,state,true)
	check(ink.strokes.is_empty() and ink.dots.is_empty(),"Chart invented a mine")
	for x in [6,8,10]:state.frame.mines.append({"position":{"x":x,"y":32}})
	chart._objectives(ink,state,true)
	check(ink.dots.size()==3 and ink.strokes.size()==6,"Mines lack a distinct cross")
	for i in ink.strokes.size():
		var line=ink.strokes[i]
		var center=Vector2(60+floori(i/2.)*20,320)
		var delta=line[1]-line[0]
		check((line[0]+line[1])*.5==center and line[0].distance_to(center)+line[2]*.5<=6.5,"Mine moved or outgrew its dot")
		check(delta.y>0 and (delta.x>0 if i%2==0 else delta.x<0),"Missing diagonal on mine")
	ink=ChartInk.new()
	chart._objectives(ink,state,false)
	check(ink.dots.size()==6 and ink.strokes.is_empty() and ink.dots[1][1]==ink.RED,"Minimap mine changed")
	for me in range(1,5):
		ink=ChartInk.new()
		chart._match_key(ink,me,Vector2.ZERO)
		var rivals=chart.MARKS.duplicate()
		rivals.remove_at(me-1)
		check(ink.hull==chart.MARKS[me-1] and ink.dots.slice(0,3).map(func(dot):return dot[1])==rivals,"Legend confused local and rival colors")
		check(ink.strokes.size()==2 and ink.words.map(func(word):return word[0])==["Hull","Gun","Visible foe","Landmark","Turret","Mine"],"Chart legend omitted a symbol")
	# Right edge of each caption must clear the next sample and the footer edge.
	for scale in [.63,.723,1.,1.35,2.]:
		for i in ink.words.size():
			var word=ink.words[i]
			var width=sights.strong.get_string_size(word[0],HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(scale*word[2])).x
			check(roundf(word[1].x*scale)+width<scale*[64,125,259,359,438,503][i],"Chart key collision at %s scale for %s"%[scale,word[0]])

func check_mouse_sight(game,view,tank):
	var status=game.hud.targeting_status
	var progress=game.frame.reloadProgressByPlayerIndex
	var player=str(game.me)
	var saved=[game.focused,game.cannon_range,game.remote_host_stalled,status.text,status.modulate,
		tank.reloadTicksRemaining,progress[player],tank.turretAngle]
	game.focused=true
	var at=game.field.vehicles[game.me].position
	game.pointer=game.field.screen(at+game.forward(tank.turretAngle)*4.,.72)
	for mode in ["aligned","far","turn","last tick","stalled","restored"]:
		var cycling=mode=="last tick"
		game.cannon_range=2. if mode=="far" else 22.
		game.remote_host_stalled=mode=="stalled"
		tank.turretAngle=saved[7]+(.5 if mode=="turn" else 0.)
		tank.reloadTicksRemaining=1 if cycling else 0
		progress[player]=224./225. if cycling else 1.
		game.update_targeting(game.aim_point(game.pointer))
		view.marks=[]
		view.sweep=[]
		view.queue_redraw()
		await process_frame
		await process_frame
		var ink={"far":view.RED,"turn":view.PAPER,"last tick":view.CYAN,"stalled":view.DIM}.get(mode,view.BRASS)
		check(view.marks==[game.pointer,not cycling,not cycling and mode!="turn",ink],"Mouse sight mismatch for %s (%s, %s)"%[mode,status.text,view.marks])
		check(view.sweep==([game.pointer,progress[player]] if cycling else []),"Reload sweep mismatch for "+mode)
		if mode=="turn":
			check(view._bracket_ink(true,true)==view.PAPER,"Close projection overrode the traversing warning")
	game.focused=saved[0]
	game.cannon_range=saved[1]
	game.remote_host_stalled=saved[2]
	status.text=saved[3]
	status.modulate=saved[4]
	tank.reloadTicksRemaining=saved[5]
	progress[player]=saved[6]
	tank.turretAngle=saved[7]

func check_projected_sight(game):
	# Observe the real packed HUD during draw, including the first live frame.
	var observer=GDScript.new()
	observer.source_code="""
extends "res://match_sights.gd"
var calls=0
var frames=0
func _draw() -> void:
    frames+=1
    super._draw()
func _bearing(t: Dictionary) -> void:
    if game.show_aim:calls+=1
    super._bearing(t)
var marks=[]
var sweep=[]
func _mouse_marks(mouse: Vector2, armed: bool, locked: bool) -> void:
    marks=[mouse,armed,locked,_bracket_ink(armed,locked)]
    super._mouse_marks(mouse,armed,locked)
func _reload_sweep(mouse: Vector2, progress: float) -> void:
    sweep=[mouse,progress]
    super._reload_sweep(mouse,progress)
"""
	if observer.reload()!=OK:
		check(false,"Cannot observe the projected sight")
		return
	var view=observer.new()
	view.game=game
	view.chart=game.sights.chart
	game.hud.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tank=game.by_model[game.me]
	var saved=[game.pointer_valid,game.pointer,game.hud.mouse_aim]
	game.by_model[game.me]=tank.duplicate(true)
	game.pointer=game.sights.size*.5+Vector2(72,18)
	game.pointer_valid=true
	game.hud.mouse_aim=true
	for life in [[100,0],[0,90],[0,0],[100,1],[100,0]]:
		game.by_model[game.me].health=life[0]
		game.by_model[game.me].respawnTicksRemaining=life[1]
		view.frames=0
		view.calls=0
		view.queue_redraw()
		await process_frame
		await process_frame
		check(view.frames>0 and view.calls==(view.frames if life==[100,0] else 0),"Projected sight ignored life state %s"%[life])
	game.by_model[game.me]=tank
	await check_mouse_sight(game,view,tank)
	game.pointer_valid=saved[0]
	game.pointer=saved[1]
	game.hud.mouse_aim=saved[2]
	view.free()

func check_optional_overlays(game):
	var hud=game.hud
	var cue=hud.direction_cues
	var info=hud.diagnostics
	var saved=[game.focused,game.pointer,game.span]
	game.focused=true
	info.text="idle"
	cue.north=Vector2.ZERO
	game._process(0.)
	check(not info.visible and info.text=="idle","Hidden F3 text was formatted")
	check(not cue.visible and cue.north==Vector2.ZERO,"Regular play projected a hidden compass")
	key(game,KEY_F3)
	game.pointer=Vector2(217,163)
	game._process(0.)
	check(info.visible and info.text.contains("TICK %d"%game.frame.tick) and info.text.contains("POINTER 217, 163"),"F3 showed stale data on entry")
	key(game,KEY_F3)
	var last=info.text
	game.pointer=Vector2(185,141)
	game._process(0.)
	check(not info.visible and info.text==last,"Hidden diagnostics kept updating")
	key(game,KEY_F3)
	game._process(0.)
	check(info.visible and info.text.contains("POINTER 185, 141"),"F3 missed pointer motion while hidden")
	key(game,KEY_F3)
	hud.update_training({"completed":[]})
	game._process(0.)
	check(not cue.visible and not cue.show_direction,"Blind-fire prompt interrupted the first driving lesson")
	hud.update_training({"completed":["drive","aim"]})
	game._process(0.)
	check(cue.visible and cue.lane.size()==2 and not cue.show_direction,"Cover lesson should show only the firing point")
	hud.update_training({"completed":["drive","aim","blocked","reload","front","rear","mine","capture"]})
	game._process(0.)
	check(cue.visible and cue.show_direction and cue.lane.size()==2 and cue.north!=Vector2.ZERO,"Missing training arrow on blind fire")
	for panel in ["map","menu"]:
		game.map_open=panel=="map"
		hud.menu.visible=panel=="menu"
		cue.north=Vector2.ZERO
		game.span+=2
		game._process(0.)
		check(not cue.visible and cue.north==Vector2.ZERO and cue.lane.is_empty(),"Hidden lane still active behind "+panel)
		game.map_open=false
		hud.menu.visible=false
		game._process(0.)
		var start=cue.training_map.spawnPoints[0]
		var origin=game.camera.unproject_position(Vector3(start.x,.08,-start.y))/hud.root.scale
		check(cue.visible and cue.lane.size()==2 and cue.lane[0].distance_to(origin)<.01,"Stale lane after closing "+panel)
	hud.update_training({"completed":["blind"]})
	game._process(0.)
	check(not cue.visible and cue.lane.is_empty(),"Training arrow survived the lesson")
	hud.update_training(null)
	game.focused=saved[0]
	game.pointer=saved[1]
	game.span=saved[2]
	game.update_camera(0.)

func check_dust_draws(game):
	# Count the dust alone. The dummy driver has no frame counters.
	if DisplayServer.get_name()=="headless":return
	var view:=SubViewport.new()
	view.size=Vector2i(128,128)
	view.own_world_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera:=Camera3D.new()
	camera.position=Vector3(8,0,-17)
	view.add_child(camera)
	var pool=preload("res://ground_effects.gd").new(game.assets)
	view.add_child(pool)
	var at:=Vector3(7,0,-24)
	pool.observe(1,at,0.,"groundA")
	for i in 8:
		pool.observe(1,at+Vector3.RIGHT*(i+1)*.25,0.,"mud" if i%2==0 else "groundA")
	pool.clear_tracks()
	var was_rendering:=RenderingServer.render_loop_enabled
	for count in [0,1,2,8,0]:
		for i in 8:
			var p=pool.dust[i]
			p.visible=i<count
			if p.visible:p.restart()
		RenderingServer.render_loop_enabled=true
		await process_frame
		var draws:=RenderingServer.viewport_get_render_info(view.get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		check(draws==count,"Expected %d visible dust draws, got %d"%[count,draws])
	RenderingServer.render_loop_enabled=was_rendering
	view.free()

func check_dust_pool(game):
	var fx=preload("res://ground_effects.gd").new(game.assets)
	game.add_child(fx)
	var quad=fx.dust[0].draw_pass_1
	var dry=fx.dry_dust
	var wet=fx.damp_dust
	check(fx.dust.size()==8 and dry!=wet,"Dust pool lost independent profiles")
	check(dry.color_ramp==wet.color_ramp and dry.color_ramp.gradient==wet.color_ramp.gradient,"Duplicate dust fade resources")
	check(dry.gravity==Vector3(0,.05,0) and dry.color==Color.WHITE,"Dry plume defaults changed")
	check(wet.gravity==Vector3(0,-1.5,0) and wet.color==Color(.45,.39,.26,.8),"Mud tint or gravity changed")
	var surface=quad.material
	check(surface.billboard_mode==BaseMaterial3D.BILLBOARD_PARTICLES and surface.billboard_keep_scale,"Dust lost particle sizing")
	check(surface.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA and surface.vertex_color_use_as_albedo,"Dust lost its particle fade or soil tint")
	var tint: Color=surface.albedo_color
	check(tint.r>tint.g and tint.g>tint.b and tint.b>1.,"Dark smoke texture lost its warm lift")
	var ramp: Gradient=dry.color_ramp.gradient
	check(ramp.sample(0.).a==0. and ramp.sample(1.).a==0.,"Dust pops at birth or death")
	check(ramp.sample(.12).a>ramp.sample(.46).a and ramp.sample(.46).a>0.,"Dust no longer blooms and fades")
	for profile in [dry,wet]:
		check(profile.scale_min>0. and profile.scale_min<profile.scale_max and profile.scale_max<1.,"Dust lacks sub-tile size variation")
	var start=Vector3(8,0,-24)
	fx.observe(1,start,0.,"groundA")
	var expected=[]
	for i in 8:
		var p=fx.dust[i]
		check(p.draw_pass_1==quad and p.process_material==dry and p.amount==12 and is_equal_approx(p.lifetime,.8),"Dust emitter setup changed")
		check(p.draw_passes==1 and p.material_override==null and p.material_overlay==null and surface.next_pass==null,"Dust gained an extra or alternate pass")
		expected.append(dry)
	for i in 24:
		var slot=i%8
		var mud=(slot+i/8)%2==1
		var cell="mud" if mud else ["groundA","groundB","groundC","forest"][i%4]
		var point=start+Vector3.RIGHT*(i+1)*.25
		fx.observe(1,point,0.,cell)
		expected[slot]=wet if mud else dry
		check(fx.dust_cursor==i+1 and fx.dust[slot].position==point+Vector3.UP*.13,"Missed a burst during pool reuse")
		for j in 8:
			var p=fx.dust[j]
			var profile=expected[j]
			check(p.process_material==profile and p.draw_pass_1==quad,"Switching soil changed another slot")
			check(profile.gravity==Vector3(0,-1.5 if profile==wet else .05,0) and profile.color==(Color(.45,.39,.26,.8) if profile==wet else Color.WHITE),"Another burst mutated the profile")
	var fog=PackedByteArray()
	fog.resize(4096)
	fog[24*64+14]=174
	fx.advance(.01,fog,false)
	check(not fx.dust[7].visible and fx.dust[6].visible,"Dust ignored fog or hid other slots")
	fx.advance(.01,fog,true)
	fx.observe(1,start,0.,"mud")
	check(fx.dust_cursor==24 and fx.dust.all(func(p):return not p.visible and not p.emitting),"Reduced mode kept throwing dirt")
	fx.free()

func check_armor_paint(field):
	for id in range(1,5):
		var v=field.vehicles[id]
		var damage=v.damage
		var phase=v.phase
		var key=str(id)+"Tracks"
		var tracks=field.finishes[key]
		var parts=[field.finishes[str(id)+"Foundry"],field.finishes[str(id)+"Enamel"],tracks]
		v.damage=.63
		v.phase=1.5
		field.paint_vehicle(id,v)
		# A sentinel survives only when the channel is skipped.
		for mat in parts:mat.set_shader_parameter("hit",.91)
		tracks.set_shader_parameter("tread_phase",-2.)
		field.paint_vehicle(id,v)
		for mat in parts:check(mat.get_shader_parameter("hit")==.91,"Repeated idle hit write")
		check(tracks.get_shader_parameter("tread_phase")==-2.,"Repeated idle scroll write")
		v.phase=-.83
		field.paint_vehicle(id,v)
		for mat in parts:check(mat.get_shader_parameter("hit")==.91,"Scroll rewrote hit")
		check(tracks.get_shader_parameter("tread_phase")==v.phase,"Reverse scroll lost")
		tracks.set_shader_parameter("tread_phase",-2.)
		v.damage=.42
		field.paint_vehicle(id,v)
		for mat in parts:check(mat.get_shader_parameter("hit")==v.damage,"Hit did not reach every panel")
		check(tracks.get_shader_parameter("tread_phase")==-2.,"Hit rewrote scroll")
		v.phase-=1.e-7
		v.damage-=1.e-7
		field.paint_vehicle(id,v)
		check(tracks.get_shader_parameter("tread_phase")==v.phase and tracks.get_shader_parameter("hit")==v.damage,"Small visual change skipped")
		# Exercise _dress adding a new finish with unchanged damage and scroll.
		field.finishes.erase(key)
		var late=field.make_vehicle(id,"scout")
		field.add_child(late.root)
		late.phase=v.phase
		late.damage=v.damage
		field.paint_vehicle(id,late)
		var fresh=field.finishes[key]
		check(fresh!=tracks and fresh.get_shader_parameter("hit")==v.damage and fresh.get_shader_parameter("tread_phase")==v.phase,"Fresh material missed current values")
		late.root.free()
		field.finishes[key]=tracks
		v.damage=0.
		v.phase=0.
		field.paint_vehicle(id,v)
		for mat in parts:check(mat.get_shader_parameter("hit")==0.,"Hit stuck after reset")
		check(tracks.get_shader_parameter("tread_phase")==0.,"Tracks stuck after reset")
		v.damage=damage
		v.phase=phase
		field.paint_vehicle(id,v)

func check_snapshot_visibility(game, source: Dictionary):
	var packet=source.duplicate(true)
	packet.erase("terrain")
	packet.erase("fog")
	var roster=packet.snapshot.tanks
	var actor=game.tanks[int(roster[1].id)]
	var player_id=int(roster[1].playerIndex)
	var changes=[0]
	var count_change=func():changes[0]+=1
	for v in game.tanks.values():v.node.visibility_changed.connect(count_change)
	# Hold the tick fixed while the roster changes. The other tanks
	# stay visible until the entire roster drops out.
	for step in ["stay","omit","omit","protected","dead","respawning","back","empty","restore"]:
		var next=roster.duplicate(true)
		var active=step not in ["omit","dead","respawning","empty"]
		next[1].invulnerabilityTicksRemaining=3 if step=="protected" else 0
		match step:
			"omit":next.remove_at(1)
			"dead":next[1].health=0
			"respawning":next[1].respawnTicksRemaining=1
			"empty":next.clear()
			"restore":next.reverse()
		var expected=0
		for v in game.tanks.values():
			var visible=active if v==actor else step!="empty"
			if v.node.visible!=visible:expected+=1
		changes[0]=0
		packet.snapshot.tanks=next
		game.consume(packet)
		check(changes[0]==expected,"Redundant or missing tank visibility change during "+step)
		check(game.by_model.size()==next.size() and actor.node.visible==active,"Wrong visible roster during "+step)
		check(game.tanks[int(roster[1].id)]==actor,"Rebuilt a hidden tank")
		if active:
			check(actor.node.get_node("protection").visible==(step=="protected"),"Wrong protection after reveal")
			game.field.paint_vehicle(player_id,actor)
		check_cutaway_pose(game.field,player_id)
		for v in game.tanks.values():
			if v!=actor:check(v.node.visible==(step!="empty"),"Other tank visibility changed during "+step)
	for v in game.tanks.values():v.node.visibility_changed.disconnect(count_change)

func check_effect_expiry(game):
	var viewport=SubViewport.new()
	viewport.size=Vector2i(1024,640)
	root.add_child(viewport)
	var standalone=preload("res://hud.gd").new()
	viewport.add_child(standalone)
	standalone.show_map=false
	standalone.match_rules=game.hud.match_rules
	var state=game.frame.duplicate(true)
	var other=state.tanks[0]
	other.invulnerabilityTicksRemaining=90
	other.speedBoostTicksRemaining=45
	other.attackBoostTicksRemaining=30
	var tank=state.tanks[3]
	var player=int(tank.playerIndex)
	check(player!=int(other.playerIndex),"Effect test needs a second recipient")
	var fields=["invulnerabilityTicksRemaining","speedBoostTicksRemaining","attackBoostTicksRemaining"]
	var names=["PROTECTED","SPEED","FIREPOWER"]
	for hud in [game.hud,standalone]:
		for i in fields.size():
			for ticks in [60,4,3,2,1,0]:
				for j in fields.size():tank[fields[j]]=ticks if j==i else 0
				hud.update_frame(state,player,[],PackedByteArray())
				var time="2.0s" if ticks==60 else "0.1s"
				var expected=names[i]+" "+time if ticks>0 else ""
				check(hud.effects_status.text==expected and hud.effects_status.visible==(ticks>0),"Wrong %s at %d ticks"%[names[i],ticks])
				check(tank[fields[i]]==ticks,"HUD edited effect duration")
		tank[fields[0]]=1
		tank[fields[1]]=0
		tank[fields[2]]=31
		hud.update_frame(state,player,[],PackedByteArray())
		check(hud.effects_status.text=="PROTECTED 0.1s · FIREPOWER 1.0s","Mixed effect timers or recipient changed")
	viewport.free()
	game.hud.update_frame(game.frame,game.me,game.terrain,game.mask)

func check_live_hud(game):
	var hud=game.hud
	check(hud.field_sights==game.sights and game.frame.tanks.size()==4,"Missing live HUD fixture")
	check(hud.tank_indicators.is_empty() and hud.tank_layer.get_child_count()==0,"Allocated hidden tank controls")
	var labels=[hud.score,hud.tank_status,hud.equipment,hud.gun_status]
	var original=[]
	for control in labels:
		original.append(control.text)
		control.text="inactive"
	var health=[hud.health.max_value,hud.health.value]
	hud.health.max_value=999
	hud.health.value=3
	var state=game.frame.duplicate(true)
	var tank=state.tanks[0]
	tank.invulnerabilityTicksRemaining=60
	tank.speedBoostTicksRemaining=45
	tank.attackBoostTicksRemaining=120
	state.reloadProgressByPlayerIndex["1"]=.375
	tank.reloadTicksRemaining=141
	hud.update_frame(state,1,game.terrain,game.mask)
	check(hud.ready_bar.value==.375,"Missing live reload fraction")
	check(hud.effects_status.visible and hud.effects_status.text=="PROTECTED 2.0s · SPEED 1.5s · FIREPOWER 4.0s","Lost live effect text")
	tank.health=0
	tank.invulnerabilityTicksRemaining=0
	tank.speedBoostTicksRemaining=0
	tank.attackBoostTicksRemaining=0
	hud.update_frame(state,1,game.terrain,game.mask)
	check(hud.ready_bar.value==0. and hud.effects_status.text.is_empty() and not hud.effects_status.visible,"Stale live reload or effects")
	for i in labels.size():
		check(labels[i].text=="inactive","Updated a hidden fallback label")
		labels[i].text=original[i]
	check(hud.health.max_value==999 and hud.health.value==3,"Updated a hidden health bar")
	hud.health.max_value=health[0]
	hud.health.value=health[1]
	hud.update_frame(game.frame,game.me,game.terrain,game.mask)

func check_round_orders(game):
	# Record the actual text and rectangles from the packaged instruments.
	var replay=GDScript.new()
	replay.source_code="""
extends "res://match_sights.gd"
var words=[]
var clock=[]
var base
var bars=[]
var sand=[]
func plate(_x: float,_y: float,_w: float,_h: float) -> void:pass
func box(x: float,y: float,w: float,h: float,color: Color) -> void:
    if y==34:base=color
    if y==91 or y==123:bars.append([x,w,color])
    if x==337 or x==339:sand.append(y)
func label(text: String,_at: Vector2,_px: int,_ink:=PAPER,_bold:=false,_centered:=false) -> void:
    words.append(text)
func _fit(text: String,_x: float,_y: float,_w: float,_px: int,ink: Color) -> void:
    clock.append([text,ink])
func render(kills: int):
    words.clear()
    clock.clear()
    sand.clear()
    bars.clear()
    base=null
    _orders({"kills":kills})
"""
	if replay.reload()!=OK:
		check(false,"Cannot record round orders")
		return
	var view=replay.new()
	view.game={"region":"river","field":game.field,"me":3,"variant":"river/1/vanguard/duel","duel":true,
		"hud":{"training_active":false,"bindings":game.hud.bindings,"match_rules":{"killTarget":10}},"frame":{"matchTimerSeconds":720.,"scores":[]}}
	var normal=Color("23363d")
	for sample in [[1799.98,"30:00",normal],[60.01,"01:01",normal],[60.,"01:00",view.BRASS],[15.01,"00:16",view.BRASS],[15.,"00:15",view.RED],[1./30.,"00:01",view.RED],[0.,"00:00",view.RED]]:
		view.game.frame.matchTimerSeconds=sample[0]
		view.render(6)
		check(view.clock.size()==1 and view.clock[0][0]==sample[1] and view.base==sample[2],"Clock or alert changed at "+str(sample[0]))
		check((42. in view.sand)==(sample[0]>60.) and (54. in view.sand)==(sample[0]<=60.),"Hourglass ignored final minute")
		check((52. in view.sand)==(sample[0]<=15.) and (44. in view.sand)==(sample[0]>15.),"Hourglass ignored final seconds")
		check("6   /   10   KILLS" in view.words and view.bars.size()==2 and view.bars[1]==[166.,45.,view.chart.MARKS[2]],"Duel lost local score")
	view.game.duel=false
	view.render(3)
	check(view.clock.is_empty() and view.bars.is_empty() and "B   BATTLE" in view.words,"Free drive gained a timer")
	game.hud.bindings.rebind("ability",KEY_B)
	game.hud.bindings.rebind("mine",KEY_N)
	view.render(3)
	check("B   BATTLE" not in view.words and not " ".join(view.words).contains("N   Next start"),"Free Drive advertises a remapped shortcut")
	check(" ".join(view.words).to_upper().contains("ESC"),"Missing menu fallback hint")
	game.hud.bindings.reset()
	view.game.variant=""
	view.game.hud.match_rules.killTarget=50
	for id in [4,3,1,2]:view.game.frame.scores.append({"playerIndex":id,"kills":id*10})
	view.render(0)
	check(view.words.slice(1)==["FIRST TO  50","P4   40","YOU   30","P1   10","P2   20"],"Multiplayer reordered scores or lost the local mark")
	check(view.bars.size()==8,"Missing multiplayer progress")
	if view.bars.size()!=8:
		view.free()
		return
	for i in 4:
		var id=view.game.frame.scores[i].playerIndex
		var bar=view.bars[2*i+1]
		check(bar[0]==44+98*i and is_equal_approx(bar[1],77.*id/5.) and bar[2]==view.chart.MARKS[id-1],"Progress disagrees with the player's score")
	for scale in [.63,.723,.84,1.,1.35,2.]:
		# Cleared edges are the timer, duel line and end of the last score.
		for item in [["FIRST TO  50",222,326,15],["50   /   50   KILLS",44,166,14],["YOU   50",349,426,15]]:
			var width=game.sights.strong.get_string_size(item[0],HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(scale*item[3])).x
			check(roundf(scale*item[1])+width<scale*item[2],"Round text reached the next instrument")
	for goal in [10,50]:
		for kills in range(goal+2):
			view.bars.clear()
			view._score_line(0,91,100,kills,goal,view.CYAN)
			var actual=0. if view.bars.size()==1 else view.bars[1][1]
			check(is_equal_approx(actual,minf(100.,100.*kills/goal)),"Score line missed its target")
	view.free()

func check_projected_armor(game):
	# Read the actual team fill in physical pixels, including non-integer HUD scales.
	var replay=GDScript.new()
	replay.source_code="""
extends "res://match_sights.gd"
var bar:=Vector2.ZERO
var track:=Vector2.ZERO
var caption: String
func box(x: float,_y: float,w: float,_h: float,color: Color) -> void:
    if color==chart.MARKS[0]: bar=Vector2(x,w)*units
    if color==Color("53423b"): track=Vector2(x,w)*units
func label(text: String,_at: Vector2,_px: int,_ink:=PAPER,_bold:=false,_centered:=false) -> void:
    caption=text
"""
	if replay.reload()!=OK:
		check(false,"Cannot record projected armor")
		return
	var view=replay.new()
	view.game=game
	for scale in [.63,.723214,.84,1.,1.21,2.25]:
		view.units=scale
		for capacity in [90,120,160]:
			var prior=0.
			for hp in range(1,capacity+1):
				view.bar=Vector2.ZERO
				view.track=Vector2.ZERO
				view.caption=""
				view._health({"health":hp,"maxHealth":capacity,"invulnerabilityTicksRemaining":int(hp==1)},1)
				var fill: Vector2=view.bar.round()
				var width=roundi(78.*scale)
				var valid=fill.is_equal_approx(view.bar) and Vector2(fill.x,width).is_equal_approx(view.track)
				valid=valid and fill.y>=maxf(1.,prior) and absf(fill.y-width*float(hp)/capacity)<=1.
				valid=valid and (fill.y==width if hp==capacity else fill.y<=width-1)
				valid=valid and view.caption==("PROTECTED" if hp==1 else "")
				check(valid,"Projected armor at %d/%d and scale %s"%[hp,capacity,scale])
				if not valid:break
				prior=fill.y
	view.free()

func check_incoming(game, source):
	var first={"id":391,"ownerPlayerIndex":2,"targetPosition":{"x":29.,"y":34.},"radiusTiles":3.,"delayTicksRemaining":60,"damage":100}
	var second=first.duplicate(true)
	second.id=392
	second.targetPosition.x=38.
	second.delayTicksRemaining=2
	var ring
	for pair in [[60,"2.0"],[16,"0.5"],[15,"0.5"],[1,"0.1"]]:
		var packet=source.duplicate(true)
		first.delayTicksRemaining=pair[0]
		packet.snapshot.artilleryStrikes=[first.duplicate(true),second]
		game.consume(packet)
		var current=game.objects.strike391.node
		if not ring:ring=current
		var tag=game.sights._warning(game.frame.artilleryStrikes[0])
		check(current==ring and tag.get("text","")=="INCOMING "+pair[1]+"s","Incorrect incoming warning at "+str(pair[0]))
		check(tag.get("ink")==Color("ff8052" if pair[0]<=15 else "ffdc7d"),"Warning missed final half second")
		check(game.sights._warning(second).get("text","")=="INCOMING 0.1s","Warnings shared a countdown")
		check(current.global_position.is_equal_approx(Vector3(29.,.08,-34.)),"Strike ring anchor moved")
		var center=game.camera.unproject_position(Vector3(29.,.78,-34.))
		check(tag.get("anchor",Vector2.INF).is_equal_approx(center),"Strike label lost its world position")
		check(current.get_child_count()==0,"Strike created 3D text")
	for veil in [1,255]:
		game.mask[34*64+29]=veil
		check(game.sights._warning(first).is_empty(),"Artillery label broke fog")
		check(not game.sights._warning(second).is_empty(),"Visible countdown suppressed by a different strike")
	game.mask[34*64+29]=0
	first.delayTicksRemaining=0
	check(game.sights._warning(first).is_empty(),"Expired artillery warning")
	game.consume(source)
	check(not game.objects.has("strike391") and not game.objects.has("strike392"),"Expired strike still tracked")
	await process_frame
	check(not is_instance_valid(ring),"Expired strike still present")

func check_dust_visibility(game):
	var fx=preload("res://ground_effects.gd").new(game.assets)
	game.add_child(fx)
	var fog=PackedByteArray()
	fog.resize(4096)
	fog[23*64+12]=174
	var start=Vector3(12,0,-23)
	fx.observe(1,start,0.,"groundA")
	# Advance first, then move. The burst can draw before the next advance.
	for step in range(1,10):
		fx.advance(.016,fog,false)
		fx.observe(1,start+Vector3.RIGHT*(step*.25),0.,"groundA")
		check(fx.dust_cursor==step and fx.dust[(step-1)%8].visible==(step>=4),"First-frame dust visibility at step "+str(step))
	check(fx.dust[0].visible and not fx.dust[1].visible,"Wrapping the dust pool affected a neighbor")
	fog[23*64+12]=0
	fog[23*64+14]=1
	fx.advance(.016,fog,false)
	check(not fx.dust[0].visible and fx.dust[1].visible,"Dust ignored a change to the same mask")
	fx.observe(1,start+Vector3.RIGHT*2.5,0.,"mud")
	check(not fx.dust[1].visible,"Mud showed the previous slot's clear cell")
	fx.advance(.016,PackedByteArray(),false)
	fx.observe(1,start+Vector3.RIGHT*3.,0.,"mud")
	check(fx.dust.all(func(p):return not p.visible),"Empty mask exposed a new burst")
	fx.free()

func _initialize():run.call_deferred()

func run():
	var frames=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	change_scene_to_file("res://launch.tscn")
	for i in 20:
		await process_frame
		if current_scene and current_scene.name=="Battlefield":break
	var game=current_scene
	if game==null or game.name!="Battlefield" or game.sights==null:
		printerr("No live match renderer")
		quit(1)
		return
	game.set_process(false)
	game.hud.bindings.reset()
	game.hud.show_map=true
	check(not ResourceLoader.has_cached("res://models/field-kit.glb"),"Large-field kit loaded before deployment")
	check_aerial(game.sights.chart,"startup")
	var fog=game.field.fog_texture
	check(game.field.fog.get_shader_parameter("all_clear")==false,"Uninitialized field exposed hidden tiles")
	check(fog!=null and game.assets.fog_texture==fog and game.field.fog.get_shader_parameter("memory")==fog,"Field and effects use separate fog")
	check(game.ground_fx.tracks.material_override.get_shader_parameter("fog_mask")==fog,"Treads missed shared fog")
	var broken=frames[0].duplicate(true)
	broken.erase("fog")
	game.consume(broken)
	check(game.frame.is_empty() and game.mask.count(255)==4096,"Partial opening frame revealed the field")
	game.consume(frames[0])
	await process_frame
	check(game.field.stage=="river","Cold start missed River Valley")
	check_aerial(game.sights.chart,"river")
	var river_chart=weakref(game.sights.chart.aerial)
	check(game.assets.original_terrain.is_empty() and game.assets.terrain_mask==null and game.assets.vegetation_mask==null,"Live match built reference masks")
	for texture in ["battlefield-materials-v1","terrain-roughness-v2"]:
		check(not ResourceLoader.has_cached("res://assets/%s.png"%texture),"Live match loaded unused "+texture)
	check(game.field.large!=null and game.field.large.position_count>1000,"The Crossing scenery is absent")
	check_field_setup(game.field,frames[0].terrain)
	check_clear_field(game)
	check_chart_veil(game)
	check(game.sights.chart.structures==null and game.sights.chart.pending_structures.get_size()==Vector2i(64,64),"Minimap expanded the barricade image")
	check_delayed_structures(game)
	check_chart_key(game.sights)
	await check_projected_sight(game)
	check_optional_overlays(game)
	check_round_orders(game)
	check_projected_armor(game)
	check_instruments(game.sights)
	check_control_rows(game)
	var sights=game.sights
	var disc=sights.chart.marker_disc
	check(disc.get_size()==Vector2(32,32),"Unexpected tactical marker texture size")
	check(sights.chart.marker_bounds(Vector2(51.5,12),2.5)==Rect2(49,9.5,5,5),"Tactical marker radius or center shifted")
	check(disc.gradient.sample(0.)==Color.WHITE and disc.gradient.sample(1.).a==0.,"Chart dot lost its solid center or transparent edge")
	check(sights.ability_status(0,true,false)=="READY" and sights.ability_status(1,true,false)=="1 s","Ability cooldown mismatch")
	check(sights.ability_status(0,true,true)=="AIMING" and sights.ability_status(0,false,true)=="—","Artillery intent or death missing")
	check(sights.drop_status(2,1,true)=="0.1 s" and sights.drop_status(2,0,true)=="LEFT","Mine timer reached zero early")
	check(sights.drop_status(0,0,true)=="EMPTY" and sights.drop_status(6,30,false)=="—","Empty or unavailable mine rack misreported")
	check(game.hud.bindings.rebind("ability",KEY_PAGEDOWN)=="" and game.hud.bindings.rebind("mine",KEY_BACKSPACE)=="","Failed to assign long key titles")
	check(sights.cap_text("ability")=="PGDN" and sights.cap_text("mine")=="BKSP","Equipment caps lost assigned keys")
	game.hud.bindings.reset()
	check(sights.cap_text("mine")==sights.key("mine"),"Equipment cap ignored binding reset")
	var prior_focus=game.focused
	game.focused=true
	key(game,KEY_C)
	key(game,KEY_M)
	key(game,KEY_E)
	check(game.inspecting and not game.mine_pressed and not game.ability_pressed and not sights.equipment_available(true),"Inspect advertised blocked equipment")
	key(game,KEY_C)
	check(sights.equipment_available(true) and not sights.equipment_available(false),"Equipment did not follow the active tank")
	for flag in ["connection_stale","remote_host_stalled","paused","pending","map_open"]:
		game.set(flag,true)
		check(not sights.equipment_available(true),"Equipment is active during "+flag)
		game.set(flag,false)
	game.focused=false
	check(not sights.equipment_available(true),"Unfocused equipment is active")
	game.focused=true
	check(sights.equipment_available(true),"Equipment stayed disabled on recovery")
	game.focused=prior_focus
	check(game.sights.get_script().resource_path.contains("match_sights"),"Wrong HUD")
	check(game.camera==game.field.camera and is_equal_approx(game.camera.size,24.),"Wrong opening camera")
	check(game.tanks[1].root.find_child("Glacis*",true,false)!=null,"Wrong Vanguard model")
	check(game.tanks.size()==1,"Free Drive started with an opponent on screen")
	check(not game.hud.health.get_parent().get_parent().visible,"Legacy panel visible")
	check(game.equipment.scenes.size()==3,"Missing field equipment")
	var delta_frame=frames[0].duplicate(true)
	delta_frame.erase("terrain")
	var changed=game.mask.duplicate()
	changed[231]=174
	changed[232]=255
	delta_frame.fog=Marshalls.raw_to_base64(changed)
	game.consume(delta_frame)
	check(game.mask==changed and game.field.fog_texture==fog,"Fog delta lost data or replaced the texture")
	delta_frame=delta_frame.duplicate(true)
	delta_frame.erase("fog")
	delta_frame.snapshot.tick+=1
	game.consume(delta_frame)
	check(game.frame.tick==delta_frame.snapshot.tick and game.mask==changed,"Sparse frame lost the previous mask")
	check(game.field.fog.get_shader_parameter("all_clear")==false,"Sparse frame revealed obscured terrain")
	broken=frames[2].duplicate(true)
	broken.fog="AA=="
	game.consume(broken)
	check(game.round_id==int(frames[0].studyRound) and game.mask==changed and game.field.stage=="river","Bad fog changed the deployment")
	broken=frames[2].duplicate(true)
	broken.terrain.pop_back()
	game.consume(broken)
	check(game.mask==changed and game.terrain.size()==4096,"Incomplete grid replaced the live field")
	broken=frames[2].duplicate(true)
	for missing in [null,"",42]:
		broken.terrain[0]=missing
		game.consume(broken)
		check(game.round_id==int(frames[0].studyRound) and game.field.stage=="river" and game.mask==changed,"Missing tile cleared the previous round")
	check(game.field.fog.get_shader_parameter("all_clear")==false,"Invalid deployment cleared mist")
	game.consume(frames[0])
	check(game.field.fog.get_shader_parameter("all_clear")==(game.mask.count(0)==4096),"Valid full mask failed to restore visibility state")
	key(game,KEY_M)
	check(game.mine_pressed and not game.map_open,"M should queue one mine")
	key(game,KEY_TAB)
	game.sights.queue_redraw()
	await process_frame
	await process_frame
	check(game.map_open and not game.mine_pressed and not game.fire_pressed,"Map failed to clear weapons")
	check(sights.chart.marker_disc==disc,"Opening the tactical overlay allocated another marker texture")
	check(sights.chart.structures!=null and sights.chart.pending_structures==null,"Opening the full River map skipped the obstacle layer")
	check(game.sights.chart.field_buttons.size()==3 and game.sights.chart.route_buttons.size()==3,"Missing field controls")
	key(game,KEY_ESCAPE)
	check(not game.map_open and not game.paused,"Map escape failed")
	check_dust_visibility(game)
	check_dust_pool(game)
	await check_dust_draws(game)
	check_tracks(game)
	key(game,KEY_B)
	check(game.pending,"No skirmish requested")
	game.consume(frames[1])
	await process_frame
	check(not game.ground_fx.tracks.visible and game.ground_fx.cursor==0,"Previous round left tracks")
	check(not game.pending and game.duel and game.region=="river","No skirmish started")
	check(river_chart.get_ref()!=null and river_chart.get_ref()==sights.chart.aerial,"Same-field deployment reloaded the aerial")
	check(game.objects.has("mine1") and game.objects.mine1.primer!=null,"Dropped mine missing")
	check(game.guns.size()==4 and game.objects.pillbox1.turret!=null,"Stationary turrets missing")
	check(game.objects.pillbox1.intact.visible and not game.objects.pillbox1.damaged.visible,"Wrong turret condition")
	check(is_equal_approx(game.objects.pillbox1.turret.rotation.y,.6),"Wrong turret heading")
	check_live_hud(game)
	check_effect_expiry(game)
	check_turret_tags(game)
	check_rings(game)
	var kinds: Array=[]
	for pickup in game.frame.pickups:
		var item=game.objects["pickup%d"%int(pickup.id)].node
		var marks=item.find_children("Mark_*","MeshInstance3D",true,false).filter(func(m):return m.visible)
		check(marks.size()==1 and marks[0].name=="Mark_"+pickup.type,"Bad supply badge for "+pickup.type)
		if pickup.type not in kinds:kinds.append(pickup.type)
	check(kinds.size()==6,"Missing supply type")
	check_cutaways(game.field)
	check_armor_paint(game.field)
	check_snapshot_visibility(game,frames[1])
	var kit=weakref(game.field.field_kit)
	var river_geometry=weakref(game.field.large)
	check(game.field.bridge_model!=null,"Local field picker did not prepare bridge resources")
	key(game,KEY_2)
	check(game.pending,"Canyon switch failed")
	game.consume(frames[2])
	await process_frame
	check(game.field.fog_texture==fog and game.mask==Marshalls.base64_to_raw(frames[2].fog),"Canyon lost shared visibility")
	check(kit.get_ref()!=null and game.field.field_kit==kit.get_ref(),"Canyon reloaded the River kit")
	check(game.field.stage=="canyon" and game.field.large.canyon,"No canyon")
	check(river_geometry.get_ref()!=null and not river_geometry.get_ref().visible,"Standby scene still visible")
	check(river_chart.get_ref()==null,"Canyon held the valley aerial")
	check_field_setup(game.field,frames[2].terrain)
	check_aerial(sights.chart,"canyon")
	var canyon_chart=weakref(sights.chart.aerial)
	for id in game.field.vehicles:
		game.field.paint_vehicle(id,game.field.vehicles[id])
		check_cutaway_pose(game.field,id)
	check(not game.objects.has("mine1"),"Mine survived map change")
	check(game.tanks[1].root.find_child("Quickfire*",true,false)!=null,"Missing Scout")
	key(game,KEY_3)
	game.consume(frames[3])
	await process_frame
	check(game.field.stage=="crossing" and game.field.range_scene.visible,"No bridge range")
	check(canyon_chart.get_ref()==null,"Bridge held the canyon aerial")
	check_aerial(sights.chart,"crossing")
	var training=sights.chart.get_script().new()
	training.refresh({"region":"training","field":game.field,"mask":game.mask})
	check_aerial(training,"training")
	check(sights.chart.structures==null and sights.chart.pending_structures==null,"Bridge retained aerial obstacles")
	check(game.field.large==null and game.tanks.size()==2,"Previous field survived range switch")
	check(kit.get_ref()==null and game.field.field_kit==null,"Bridge kept the large-field kit")
	check(game.field.standby.size()<=2,"More than two standby fields")
	var bridge=weakref(game.field.range_scene)
	game.field.load_field("crossing",game.terrain)
	check(game.field.range_scene==bridge.get_ref(),"Same-field deployment rebuilt the bridge")
	key(game,KEY_T)
	check(game.pending,"Tank switch failed")
	game.consume(frames[4])
	await process_frame
	check(bridge.get_ref()==null and game.field.range_scene==null,"Previous bridge geometry survived deployment")
	check(game.field.large!=null and game.field.large.position_count>1000,"Large scenery missing on return")
	check(sights.chart.marker_disc==disc,"Changing fields replaced the chart marker texture")
	check_field_setup(game.field,frames[4].terrain)
	check_aerial(sights.chart,"river")
	check(game.variant.is_empty() and not game.solo,"Missing multiplayer fixture")
	check(game.field.bridge_model==null and game.field.standby.is_empty(),"Online match retained local field resources")
	check(sights.chart.structures==null,"Return from the bridge drew the full map early")
	check(game.tanks.size()==1 and game.tanks.has(1),"An opponent carried over into the new match")
	key(game,KEY_B);key(game,KEY_2);key(game,KEY_T);key(game,KEY_R)
	check(not game.pending and not game.map_open,"Network client requested range deployment")
	key(game,KEY_TAB)
	game.sights.queue_redraw()
	await process_frame
	await process_frame
	check(game.sights.chart.field_buttons.is_empty() and game.sights.chart.route_buttons.is_empty(),"Remote game exposes deployment controls")
	check(sights.chart.structures!=null and sights.chart.pending_structures==null,"No aerial overlay after bridge return")
	key(game,KEY_TAB)
	key(game,KEY_ESCAPE)
	check(game.paused and game.hud.menu.visible,"Missing match menu")
	key(game,KEY_ESCAPE)
	check(not game.paused and not game.hud.menu.visible,"Resume failed")
	await check_incoming(game,frames[4])
	await check_hidden_chart(game,frames[4],frames[2])
	await check_remapped_commands(game,frames)
	await process_frame
	print("FIELD CONTROLS: ",checks," checks, ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
