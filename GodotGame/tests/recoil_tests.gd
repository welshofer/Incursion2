extends SceneTree
var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var battlefield=preload("res://battlefield.gd").new()
	for kind in ["light","medium","heavy"]:
		var tank=load("res://assets/models/%s.scn"%kind).instantiate()
		root.add_child(tank)
		var recoil=tank.get_node_or_null("turret/recoil")
		check(recoil!=null,"Missing baked recoil assembly: "+kind)
		if recoil==null:tank.free();continue
		check(recoil.get_child_count()==2,"Barrel materials must remain batched")
		var state={"tankClass":kind,"health":100,"respawnTicksRemaining":0,"reloadTicksRemaining":0}
		var model={"node":tank,"recoil":recoil,"recoil_age":1.0,"state":state,"last_seen_tick":10}
		battlefield.tanks={1:model}
		var muzzle=recoil.get_child(0)
		var rest=muzzle.global_position
		var shot=state.duplicate();shot.reloadTicksRemaining=120
		check(not battlefield.recoil_shot_started(model,shot,10,12,0.067),"Initial snapshot replayed fire")
		battlefield.shot_continuity=true
		check(battlefield.recoil_shot_started(model,shot,10,12,0.067),"Authoritative shot not recognized")
		check(not battlefield.recoil_shot_started(model,shot,10,18,0.067),"Snapshot gap replayed fire")
		check(not battlefield.recoil_shot_started(model,shot,10,12,1.0),"Long host gap replayed fire")
		check(not battlefield.recoil_shot_started(model,shot,10,10,0.067),"Duplicate frame replayed fire")
		model.last_seen_tick=8
		check(not battlefield.recoil_shot_started(model,shot,10,12,0.067),"Visibility gap replayed fire")
		model.last_seen_tick=10;model.recoil_age=0.0
		battlefield.advance_recoil(model,0.045)
		var stroke=0.13 if kind=="light" else (0.25 if kind=="heavy" else 0.19)
		check((muzzle.global_position-rest).is_equal_approx(recoil.global_basis*Vector3(0,0,stroke)),"Incorrect actual barrel stroke: "+kind)
		check(is_equal_approx(tank.get_node("turret").position.z,0.0),"Bulk turret moved")
		var peak=recoil.position.z
		battlefield.advance_recoil(model,0.15)
		check(recoil.position.z>0 and recoil.position.z<peak,"Missing damped recovery")
		battlefield.advance_recoil(model,0.6)
		check(muzzle.global_position.is_equal_approx(rest),"Barrel did not settle")
		check(state.reloadTicksRemaining==0 and shot.reloadTicksRemaining==120,"Presentation changed reload timing")
		model.recoil_age=0.0;battlefield.advance_recoil(model,0.045)
		battlefield.paused=true;battlefield.send_activity()
		check(recoil.position.z==0,"Pause retained recoil")
		battlefield.paused=false
		check(not battlefield.recoil_shot_started(model,shot,10,12,0.067),"Pause recovery replayed fire")
		battlefield.shot_continuity=true
		model.state=shot
		var reloading=shot.duplicate();reloading.reloadTicksRemaining=118
		check(not battlefield.recoil_shot_started(model,reloading,10,12,0.067),"Reload retriggered recoil")
		battlefield.reset_recoil();tank.free()
	battlefield.tanks.clear();battlefield.camera.free();battlefield.audio_listener.free();battlefield.free()
	print(JSON.stringify({"recoil_checks_passed":failures.is_empty(),"classes":3,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
