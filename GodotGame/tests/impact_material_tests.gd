extends SceneTree
class RecordedEffects:
	extends "res://effects.gd"
	var cues=[]
	func sound(_at: Vector3, cue: String):cues.append(cue)
var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var fx=RecordedEffects.new();root.add_child(fx)
	check_pool(fx)
	check_embers(fx)
	fx.blast(Vector3.ZERO,false,true)
	check(fx.cues.back()=="impact-steel","Armor did not select steel audio")
	check(fx.bursts[0][0].amount_ratio>fx.bursts[0][1].amount_ratio,"Armor must favor sparks")
	fx.blast(Vector3.ZERO,false,false)
	check(fx.cues.back()=="impact-stone","Masonry did not select stone audio")
	check(fx.bursts[1][0].amount_ratio<fx.bursts[1][1].amount_ratio,"Masonry must favor dust")
	fx.blast(Vector3.ZERO)
	check(fx.cues.back()=="explosion","Explosion audio regressed")
	check(fx.bursts[2][0].amount_ratio==1.0 and fx.bursts[2][1].amount_ratio==1.0,"Explosion mix regressed")
	fx.reduced=true;fx.blast(Vector3.ZERO,false,true)
	check(fx.bursts[3][0].amount_ratio<fx.bursts[0][0].amount_ratio,"Reduced effects ignored")
	check(fx.bursts.size()==16 and fx.voices.size()==24,"Bounded pools changed")
	fx.free()
	print(JSON.stringify({"impact_material_checks_passed":failures.is_empty(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func check_pool(fx):
	var nodes={}
	var processes={}
	var meshes={}
	var templates=[fx.bursts[0][0],fx.bursts[0][1],fx.muzzle[0]]
	for i in 16:
		var slot=[fx.bursts[i][0],fx.bursts[i][1],fx.muzzle[i]]
		for kind in slot.size():
			var p=slot[kind]
			nodes[p]=true
			processes[p.process_material]=true
			meshes[p.draw_pass_1]=true
			check(p.process_material==templates[kind].process_material,"Per-slot process material")
			check(p.draw_pass_1==templates[kind].draw_pass_1,"Per-slot particle mesh")
			check(p.amount==[32,12,24][kind],"Particle count changed")
			check(is_equal_approx(p.lifetime,[0.65,1.4,0.2][kind]),"Particle lifetime changed")
	check(nodes.size()==48,"Emitter state must be independent")
	check(processes.size()==3 and meshes.size()==3,"Expected three distinct particle styles")
	var small=fx.smoke_cloud(2.0)
	var large=fx.smoke_cloud(4.0)
	check(is_equal_approx(small.process_material.emission_sphere_radius,1.5),"Small cloud radius overwritten")
	check(is_equal_approx(large.process_material.emission_sphere_radius,3.0),"Large cloud radius changed")
	check(templates[1].process_material.emission_shape==ParticleProcessMaterial.EMISSION_SHAPE_POINT,"Cloud contaminated dust")
	var dust=templates[1]
	var material=dust.draw_pass_1.material
	var opacity=dust.process_material.color_ramp.gradient
	check(material.vertex_color_use_as_albedo and material.billboard_keep_scale,"Impact dust ignores its fade or growth")
	check(opacity.sample(0).a==0 and opacity.sample(1).a==0,"Dust covers ignition or ends abruptly")
	var peak=opacity.sample(0.24).a
	check(peak>opacity.sample(0.10).a and peak>opacity.sample(0.5).a and peak<0.3,"Dust lost its soft buildup and fade")
	check(dust.process_material.scale_curve.curve.sample(1)>dust.process_material.scale_curve.curve.sample(0),"Dust stopped expanding")
	for cloud in [small,large]:
		check(cloud.draw_pass_1.material!=material,"Impact material leaked into ability smoke")
		check(cloud.process_material.color_ramp.gradient.sample(0).a==1.0,"Ability smoke inherited impact delay")

func check_embers(fx):
	var texture=fx.muzzle[0].draw_pass_1.material.albedo_texture
	var frames=fx.fireballs[0].sprite_frames
	check(frames.get_frame_count("default")==16,"Impact animation lost frames")
	check(texture!=frames.get_frame_texture("default",0).atlas,"Sparks repeated the explosion")
	check(texture.get_size()==Vector2(16,32),"Ember texture budget changed")
	for i in 16:
		for p in [fx.bursts[i][0],fx.muzzle[i]]:
			var mesh=p.draw_pass_1
			check(mesh.material.albedo_texture==texture,"Ember texture duplicated")
			check(mesh.size.y>mesh.size.x and mesh.material.vertex_color_use_as_albedo,"Streak shape or fade missing")
			check(p.transform_align==GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY,"Ember axis lost")
		var dust=fx.bursts[i][1]
		check(dust.draw_pass_1.material.albedo_texture!=texture,"Dust rendered as sparks")
		check(dust.transform_align==GPUParticles3D.TRANSFORM_ALIGN_DISABLED,"Dust follows spark axis")
