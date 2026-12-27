extends Node3D
var bursts: Array=[]
var fireballs: Array=[]
var muzzle: Array=[]
var voices: Array=[]
var cursor=0
var volume=0.7
var reduced=false
var engine=AudioStreamPlayer.new()
var tracks=AudioStreamPlayer.new()
var ready_voice=AudioStreamPlayer.new()
var engine_volume=0.35
var engine_load=0.0
var engine_speed=0.0
var clips: Dictionary={}
var distant_engines: Array=[]
var distant_gains: Array=[]

func _ready():
 for cue in ["shot","explosion","pickup"]:clips[cue]=load("res://assets/"+cue+".wav")
 for cue in ["shot-light","shot-medium","shot-heavy","explosion","impact-stone","impact-steel","reload-ready","breech","shell-load","heavy-pressure","blocked","shield"]:clips[cue]=load("res://assets/audio/"+cue+".wav")
 var rumble=load("res://assets/audio/diesel-loop.wav").duplicate()
 rumble.loop_mode=AudioStreamWAV.LOOP_FORWARD;rumble.loop_begin=0;rumble.loop_end=int(rumble.get_length()*rumble.mix_rate)
 engine.stream=rumble;add_child(engine)
 var clatter=load("res://assets/audio/tracks-loop.wav").duplicate();clatter.loop_mode=AudioStreamWAV.LOOP_FORWARD;clatter.loop_end=int(clatter.get_length()*clatter.mix_rate)
 tracks.stream=clatter;add_child(tracks);ready_voice.stream=clips["reload-ready"];add_child(ready_voice)
 # A fixed pool represents coarse compass sectors, not hidden tank positions.
 for sector in 8:
  var motor=AudioStreamPlayer3D.new();motor.stream=rumble
  motor.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
  motor.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
  add_child(motor);distant_engines.append(motor);distant_gains.append(0.0)
 var atlas=preload("res://assets/impact-flipbook-v2.png")
 var frames=SpriteFrames.new();frames.set_animation_loop("default",false);frames.set_animation_speed("default",16)
 var cell=Vector2(atlas.get_width(),atlas.get_height())/4.0
 for i in 16:
  var texture=AtlasTexture.new();texture.atlas=atlas;texture.region=Rect2(Vector2(i%4,i/4)*cell,cell);frames.add_frame("default",texture)
 var spark=_ember_texture()
 var smoke=load("res://assets/smoke.png")
 for i in 16:
  var fireball=AnimatedSprite3D.new();fireball.sprite_frames=frames;fireball.billboard=BaseMaterial3D.BILLBOARD_ENABLED;fireball.pixel_size=3.0/cell.x;fireball.shaded=false;fireball.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(fireball);fireball.hide();fireball.animation_finished.connect(func():fireball.hide());fireballs.append(fireball)
  if i==0:
   bursts.append([particle(32,0.65,2.5,0.11,-3,spark,true),_impact_dust(smoke)])
   muzzle.append(particle(24,0.2,2,0.17,0,spark,true))
  else:
   bursts.append([_pool_slot(bursts[0][0]),_pool_slot(bursts[0][1])])
   muzzle.append(_pool_slot(muzzle[0]))
 for i in 24:
  var voice=AudioStreamPlayer3D.new();voice.max_distance=35;voice.unit_size=8;add_child(voice);voices.append(voice)

func blast(at: Vector3, big: bool=true, armor_hit: bool=false, shield: bool=false):
 var index=cursor%16;var pair=bursts[index];cursor+=1
 var ball=fireballs[index];ball.position=at+Vector3(0,0.35 if big else 0.05,0);ball.scale=Vector3.ONE*(1.0 if big else 0.3);ball.show();ball.stop();ball.frame=0;ball.play()
 ball.modulate=Color(.18,1.7,2.8,.78) if shield else Color.WHITE
 # The existing bounded pair is sparks then dust: steel favors sparks,
 # masonry favors dust, while large explosions retain their full mix.
 for i in pair.size():
  var p=pair[i]
  var amount=1.0 if big else ((0.85 if i==0 else 0.15) if armor_hit else (0.25 if i==0 else 0.65))
  if shield:amount=.42 if i==0 else 0.
  p.position=at;p.amount_ratio=amount*(0.35 if reduced else 1.0);p.restart();p.emitting=true
 sound(at,"shield" if shield else ("explosion" if big else ("impact-steel" if armor_hit else "impact-stone")))

func shot(at: Vector3, tank_class: String="medium"):
 var p=muzzle[cursor%16];cursor+=1;p.position=at
 p.amount_ratio=.25 if reduced else (.5 if tank_class=="light" else (.75 if tank_class=="medium" else 1.0))
 p.restart();p.emitting=true
 sound(at,"shot-"+tank_class)
 if tank_class=="heavy":
  cursor+=1
  sound(at,"heavy-pressure")

func pickup(at: Vector3):
 cursor+=1
 sound(at,"pickup")

func sound(at: Vector3, cue: String):
 var voice=voices[cursor%voices.size()]
 if volume<=0:return
 voice.position=at;voice.volume_db=linear_to_db(max(0.0001,volume*0.3));voice.stream=clips[cue];voice.play()

func update_engine(tank: Dictionary, delta: float, active: bool):
 if not active or tank.health<=0 or tank.respawnTicksRemaining>0 or volume<=0 or engine_volume<=0:
  engine.stop();tracks.stop();engine_load=0;engine_speed=0;return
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
 tracks.pitch_scale=0.55+minf(speed/top_speed,1.0)*0.9
 tracks.volume_db=linear_to_db(maxf(0.00001,volume*engine_volume*0.035*minf(speed/top_speed+pivot,1)))
 if speed<0.025 and pivot==0:tracks.stop()
 elif not tracks.playing:tracks.play()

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

func reload_ready():
 instrument("reload-ready")

func instrument(cue: String):
 if volume<=0 or cue.is_empty():return
 ready_voice.stream=clips["shield" if cue=="protected" else cue]
 ready_voice.volume_db=linear_to_db(maxf(0.00001,volume*(.13 if cue=="reload-ready" else .115)))
 ready_voice.play()

func suspend():
 engine.stop();tracks.stop();ready_voice.stop()
 for sector in 8:
  distant_engines[sector].stop();distant_gains[sector]=0.0
 for voice in voices: voice.stop()
 for pair in bursts:
  for p in pair: p.emitting=false
 for p in muzzle: p.emitting=false
 for ball in fireballs:ball.stop();ball.hide()

# Dust follows the flash. Only this pooled process uses a delayed opacity
# peak, leaving the Scout's sustained smoke screen independent.
func _impact_dust(texture: Texture2D) -> GPUParticles3D:
 var p=particle(12,1.4,0.4,0.86,0.1,texture)
 var process: ParticleProcessMaterial=p.process_material
 process.scale_max=1.48
 # Keep the growth curve inside Godot's default 0..1 range.
 var growth: Curve=process.scale_curve.curve
 growth.set_point_value(0,0.62)
 growth.set_point_value(1,1.0)
 var opacity: Gradient=process.color_ramp.gradient
 opacity.set_color(0,Color(1,0.85,0.7,0))
 opacity.add_point(0.10,Color(1,0.80,0.52,0.04))
 opacity.add_point(0.24,Color(0.96,0.85,0.72,0.19))
 opacity.add_point(0.49,Color(0.48,0.49,0.5,0.09))
 var material: StandardMaterial3D=p.draw_pass_1.material
 # Warm reflected light on the same dark grains used for smoke.
 material.albedo_color=Color(1.75,1.55,1.32)
 material.vertex_color_use_as_albedo=true
 material.billboard_keep_scale=true
 return p

# One small white-hot tip trailing off to copper along the local -Y axis.
# The full ignition frame belongs to the impact itself.
func _ember_texture() -> Texture2D:
 var image=Image.create(16,32,false,Image.FORMAT_RGBA8)
 var copper=Color("ff4110")
 var core=Color("ffed96")
 for y in 32:
  var t=y/31.0
  var width=lerpf(1.0,0.16,t)
  var tail=smoothstep(0.0,0.15,t)*(1.0-smoothstep(0.2,1.0,t))
  for x in 16:
   var dist=absf(x/7.5-1.0)/width
   var heat=tail*(1.0-smoothstep(0.0,1.0,dist))
   var color=copper.lerp(core,heat*heat)
   color.a=heat
   image.set_pixel(x,y,color)
 return ImageTexture.create_from_image(image)

func particle(count: int, life: float, speed: float, size: float, gravity: float, texture: Texture2D, ember: bool=false) -> GPUParticles3D:
 var process := ParticleProcessMaterial.new()
 process.direction = Vector3.UP; process.spread = 90
 process.initial_velocity_min = speed*0.6; process.initial_velocity_max = speed*1.4
 process.gravity = Vector3(0,gravity,0)
 process.scale_min = size; process.scale_max = size
 var curve := Curve.new(); curve.add_point(Vector2(0,1)); curve.add_point(Vector2(1,0.38 if ember else 2))
 var curve_tex := CurveTexture.new(); curve_tex.curve = curve; process.scale_curve = curve_tex
 var gradient := Gradient.new(); gradient.set_color(0,Color.WHITE); gradient.set_color(1,Color(1,1,1,0))
 var ramp := GradientTexture1D.new(); ramp.gradient = gradient; process.color_ramp = ramp
 var quad := QuadMesh.new(); quad.size = Vector2.ONE
 var m := StandardMaterial3D.new()
 m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
 m.albedo_texture = texture
 if ember:
  # Vary the streak lengths without changing flight time or velocity.
  process.scale_min = size*0.55
  process.scale_max = size*1.22
  quad.size = Vector2(1.0,4.2)
  m.vertex_color_use_as_albedo = true
  m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
 else:
  m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
 quad.material = m
 var p=_emitter(count,life,process,quad)
 if ember:
  p.transform_align=GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
 return p

# Each slot needs its own position, seed, restart and amount ratio.
# Only the three pooled styles are immutable. Cloud processes stay private.
func _pool_slot(source: GPUParticles3D) -> GPUParticles3D:
 var p=_emitter(source.amount,source.lifetime,source.process_material,source.draw_pass_1)
 p.transform_align=source.transform_align
 return p

func _emitter(count: int, life: float, process: Material, quad: Mesh) -> GPUParticles3D:
 var p := GPUParticles3D.new()
 p.amount = count; p.lifetime = life; p.one_shot = true; p.explosiveness = 1
 p.emitting = false; p.local_coords = false; p.fixed_fps = 60
 p.visibility_aabb = AABB(Vector3(-10,-5,-10),Vector3(20,20,20))
 p.process_material = process
 p.draw_pass_1 = quad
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
