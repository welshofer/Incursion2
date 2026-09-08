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
