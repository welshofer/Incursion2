extends Node3D
var bursts: Array=[]
var muzzle: Array=[]
var voices: Array=[]
var cursor=0
var volume=0.7
var reduced=false

func _ready():
 var spark=load("res://assets/spark.png");var smoke=load("res://assets/smoke.png")
 for i in 16:
  bursts.append([particle(128,1.0,2.5,0.13,-3,spark),particle(48,2.5,0.6,0.5,0.1,smoke)])
  muzzle.append(particle(24,0.2,2,0.10,0,spark))
 for i in 24:
  var voice=AudioStreamPlayer3D.new();voice.max_distance=35;voice.unit_size=8;add_child(voice);voices.append(voice)

func blast(at: Vector3, big: bool=true):
 var pair=bursts[cursor%16];cursor+=1
 for p in pair:
  p.position=at;p.amount_ratio=0.35 if reduced else (1.0 if big else 0.45);p.restart();p.emitting=true
 sound(at,"explosion")

func shot(at: Vector3):
 var p=muzzle[cursor%16];cursor+=1;p.position=at;p.restart();p.emitting=true
 sound(at,"shot")

func sound(at: Vector3, cue: String):
 var voice=voices[cursor%voices.size()]
 voice.position=at;voice.volume_db=linear_to_db(max(0.0001,volume*0.3));voice.stream=load("res://assets/"+cue+".wav");voice.play()

func suspend():
 for voice in voices: voice.stop()
 for pair in bursts:
  for p in pair: p.emitting=false
 for p in muzzle: p.emitting=false

func particle(count: int, life: float, speed: float, size: float, gravity: float, texture: Texture2D) -> GPUParticles3D:
 var p := GPUParticles3D.new()
 p.amount = count; p.lifetime = life; p.one_shot = true; p.explosiveness = 1
 p.emitting = false; p.local_coords = false; p.fixed_fps = 60
 p.visibility_aabb = AABB(Vector3(-10,-5,-10),Vector3(20,20,20))
 var process := ParticleProcessMaterial.new()
 process.direction = Vector3.UP; process.spread = 90
 process.initial_velocity_min = speed*0.6; process.initial_velocity_max = speed*1.4
 process.gravity = Vector3(0,gravity,0)
 process.scale_min = size; process.scale_max = size
 var curve := Curve.new(); curve.add_point(Vector2(0,1)); curve.add_point(Vector2(1,0.2 if gravity<0 else 2))
 var curve_tex := CurveTexture.new(); curve_tex.curve = curve; process.scale_curve = curve_tex
 var gradient := Gradient.new(); gradient.set_color(0,Color.WHITE); gradient.set_color(1,Color(1,1,1,0))
 var ramp := GradientTexture1D.new(); ramp.gradient = gradient; process.color_ramp = ramp
 p.process_material = process
 var quad := QuadMesh.new(); quad.size = Vector2.ONE
 var m := StandardMaterial3D.new()
 m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
 m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.albedo_texture = texture
 quad.material = m; p.draw_pass_1 = quad
 p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(p)
 return p


func smoke_cloud(radius: float) -> GPUParticles3D:
 var p=particle(48,2.5,0.15,0.85,0.08,load("res://assets/smoke.png"))
 p.one_shot=false;p.explosiveness=0;p.amount_ratio=0.5 if reduced else 1.0
 p.process_material.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
 p.process_material.emission_sphere_radius=radius*0.75
 p.emitting=true
 return p
