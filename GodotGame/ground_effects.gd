extends Node3D
# Fixed pools cap ground evidence and overdraw regardless of match length.
const TRACK_CAPACITY := 128
const TRACK_LIFETIME := 18.0
var tracks: MultiMeshInstance3D
var track_time := 0.0
var last_expiry := 0.0
var dust=[]
var dust_cells:=PackedInt32Array()
var dust_mask: PackedByteArray
var has_dust_mask:=false
var dry_dust:=ParticleProcessMaterial.new()
var damp_dust: ParticleProcessMaterial
var cursor:=0
var dust_cursor:=0
var last={}
var palette
var reduced=false

func _init(assets):palette=assets

func _ready():
	var mesh=PlaneMesh.new();mesh.size=Vector2(0.25,0.40)
	var material=ShaderMaterial.new();material.shader=preload("res://tread_mark.gdshader");material.set_shader_parameter("fog_mask",palette.fog_texture)
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=mesh
	batch.instance_count=TRACK_CAPACITY
	batch.visible_instance_count=0
	tracks=MultiMeshInstance3D.new()
	tracks.multimesh=batch
	tracks.material_override=material
	tracks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracks)
	tracks.hide()
	# The pool owns two fixed profiles. Switching ground on one emitter
	# must not change the gravity or tint of another burst still in flight.
	var gradient:=Gradient.new()
	gradient.set_color(0,Color(1,.88,.64,0))
	gradient.set_color(1,Color(.82,.71,.56,0))
	gradient.add_point(.12,Color(1,.88,.64,.53))
	gradient.add_point(.46,Color(.95,.82,.62,.27))
	var ramp:=GradientTexture1D.new()
	ramp.gradient=gradient
	dry_dust.color_ramp=ramp
	dry_dust.direction=Vector3.UP
	dry_dust.spread=70
	dry_dust.initial_velocity_min=0.1
	dry_dust.initial_velocity_max=0.45
	dry_dust.gravity=Vector3(0,0.05,0)
	dry_dust.scale_min=.22
	dry_dust.scale_max=.63
	damp_dust=dry_dust.duplicate()
	damp_dust.scale_min=.28
	damp_dust.scale_max=.76
	damp_dust.gravity=Vector3(0,-1.5,0)
	damp_dust.color=Color(0.45,0.39,0.26,0.8)
	var mat:=StandardMaterial3D.new()
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	# Lift the dark smoke texture into sunlit soil. Mud keeps the lower,
	# darker tint of its process profile.
	mat.albedo_texture=preload("res://assets/smoke.png")
	mat.albedo_color=Color(2.88,2.44,1.97)
	mat.vertex_color_use_as_albedo=true
	mat.billboard_keep_scale=true
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	quad.material=mat
	for i in 8:
		var p:=GPUParticles3D.new()
		p.amount=12
		p.lifetime=0.8
		p.one_shot=true
		p.explosiveness=0.8
		p.emitting=false
		p.local_coords=false
		p.visibility_aabb=AABB(Vector3(-2,-1,-2),Vector3(4,3,4))
		p.process_material=dry_dust
		p.draw_pass_1=quad
		p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		dust.append(p)
		dust_cells.append(0)

static func mark_transform(at: Vector3, heading: Basis, side: int) -> Transform3D:
	return Transform3D(heading,at+heading.x*(side*0.48)+Vector3.UP*0.016)

func observe(id: int, position: Vector3, angle: float, cell: String):
	if reduced:last[id]=position;return
	var previous=last.get(id,position)
	if not last.has(id):last[id]=position;return
	var distance=previous.distance_to(position)
	if distance>1.5:last[id]=position;return # Respawn/reappearance is not track travel.
	if distance<0.24:return
	last[id]=position
	if cell in ["water","bridge"]:return
	var batch:=tracks.multimesh
	var basis:=Basis(Vector3.UP,angle)
	last_expiry=track_time+TRACK_LIFETIME
	for side in [-1,1]:
		var slot:=cursor%TRACK_CAPACITY
		batch.set_instance_transform(slot,mark_transform(position,basis,side))
		batch.set_instance_custom_data(slot,Color(last_expiry,0,0))
		cursor+=1
	if batch.visible_instance_count<TRACK_CAPACITY:
		batch.visible_instance_count=mini(cursor,TRACK_CAPACITY)
	tracks.show()
	if cell in ["groundA","groundB","groundC","mud","forest"]:
		_emit_dust(position,cell)

func report(position: Vector3, angle: float, cell: String) -> void:
	if reduced or cell in ["bridge","water"]:return
	var side := Basis(Vector3.UP,angle).x * .72
	_emit_dust(position+side,cell)
	_emit_dust(position-side,cell)

func _emit_dust(position: Vector3, cell: String) -> void:
	var slot:=dust_cursor%dust.size()
	dust_cursor+=1
	var p=dust[slot]
	p.position=position+Vector3(0,0.13,0)
	# Recycled emitter visibility must match its new cell on the first frame.
	dust_cells[slot]=int(clampf(-position.z,0,63))*64+int(clampf(position.x,0,63))
	if has_dust_mask:
		p.visible=dust_mask.size()==4096 and dust_mask[dust_cells[slot]]==0
	var profile:=damp_dust if cell=="mud" else dry_dust
	if p.process_material!=profile:p.process_material=profile
	p.restart();p.emitting=true

func advance(delta: float, fog: PackedByteArray, low_effects: bool):
	reduced=low_effects
	if cursor>0:
		# This clock stops during pause. Shader TIME would keep running.
		track_time+=delta
		if track_time>=last_expiry:
			clear_tracks()
		else:
			tracks.material_override.set_shader_parameter("track_time",track_time)
			tracks.visible=not reduced
	dust_mask=fog
	has_dust_mask=true
	var show_dust:=not low_effects and fog.size()==4096
	for slot in dust.size():
		var p=dust[slot]
		p.visible=show_dust and fog[dust_cells[slot]]==0
		if reduced:p.emitting=false

func clear_tracks():
	cursor=0
	track_time=0.0
	last_expiry=0.0
	tracks.multimesh.visible_instance_count=0
	tracks.material_override.set_shader_parameter("track_time",0.0)
	tracks.hide()

func suspend():
	last.clear()
	for p in dust:p.emitting=false
