extends Node3D
var bursts: Array=[]
var muzzle: Array=[]
var voices: Array=[]
var cursor=0
var volume=0.7
var reduced=false
var engine=AudioStreamPlayer.new()
var engine_volume=0.35
var engine_load=0.0
var engine_speed=0.0
var clips: Dictionary={}
var distant_engines: Array=[]
var distant_gains: Array=[]

func _ready():
 for cue in ["shot","explosion","pickup"]:clips[cue]=load("res://assets/"+cue+".wav")
 var rumble=load("res://assets/engine.wav").duplicate()
 rumble.loop_mode=AudioStreamWAV.LOOP_FORWARD;rumble.loop_begin=0;rumble.loop_end=int(rumble.get_length()*rumble.mix_rate)
 engine.stream=rumble;add_child(engine)
 # A fixed pool represents coarse compass sectors, not hidden tank positions.
 for sector in 8:
  var motor=AudioStreamPlayer3D.new();motor.stream=rumble
  motor.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
  motor.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
  add_child(motor);distant_engines.append(motor);distant_gains.append(0.0)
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

func pickup(at: Vector3):
 cursor+=1
 sound(at,"pickup")

func sound(at: Vector3, cue: String):
 var voice=voices[cursor%voices.size()]
 if volume<=0:return
 voice.position=at;voice.volume_db=linear_to_db(max(0.0001,volume*0.3));voice.stream=clips[cue];voice.play()

func update_engine(tank: Dictionary, delta: float, active: bool):
 if not active or tank.health<=0 or tank.respawnTicksRemaining>0 or volume<=0 or engine_volume<=0:
  engine.stop();engine_load=0;engine_speed=0;return
 var speed=abs(float(tank.currentSpeed))
 var top_speed={"light":2.15,"medium":1.65,"heavy":1.25}[tank.tankClass]
 var acceleration=maxf(0,(speed-engine_speed)/maxf(delta,0.001));engine_speed=speed
 var pivot=0.15 if tank.leftTrackDirection!=tank.rightTrackDirection else 0.0
 var load_target=clampf(speed/top_speed+acceleration*0.10+pivot,0,1.15)
 engine_load=lerpf(engine_load,load_target,1-exp(-delta*3.0))
 var pitch={"light":1.08,"medium":1.0,"heavy":0.88}[tank.tankClass]
 engine.pitch_scale=pitch*(0.85+engine_load*0.45)
 # Deliberately below the effects mix: a faint idle with a modest rise under load.
 engine.volume_db=linear_to_db(maxf(0.0001,volume*engine_volume*0.10*(0.6+engine_load*0.4)))
 if not engine.playing:engine.play()

func update_distant_engines(contacts: Array, listener: Vector3, delta: float, active: bool):
 var by_sector={}
 if active and volume>0 and engine_volume>0:
  for contact in contacts:by_sector[int(contact.bearing)]=contact
 for sector in 8:
  var motor=distant_engines[sector]
  if not active or volume<=0 or engine_volume<=0:
   motor.stop();distant_gains[sector]=0.0;continue
  var contact=by_sector.get(sector,{})
  var intensity=float(contact.get("intensity",0.0))
  distant_gains[sector]=lerpf(distant_gains[sector],intensity,1-exp(-delta*3.0))
  var a=sector*PI/4.0
  motor.global_position=listener+Vector3(cos(a),0,-sin(a))*3.0
  motor.pitch_scale=lerpf(motor.pitch_scale,0.78+float(contact.get("load",0.0))*0.35,1-exp(-delta*2.0))
  motor.volume_db=linear_to_db(maxf(0.00001,volume*engine_volume*0.14*distant_gains[sector]))
  if distant_gains[sector]<0.001:motor.stop()
  elif not motor.playing:motor.play()

func suspend():
 engine.stop()
 for sector in 8:
  distant_engines[sector].stop();distant_gains[sector]=0.0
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
