extends SceneTree

var failures = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		printerr(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var feedback = preload("res://combat_feedback.gd").new()
	var tank := {"health":120, "respawnTicksRemaining":0, "deaths":0}
	var rear := {"tick":8, "id":1, "life":0, "kind":"hit", "zone":"rear", "bearing":PI}
	var side := {"tick":8, "id":2, "life":0, "kind":"hit", "zone":"side", "bearing":1.57}
	var cover := {"tick":9, "id":3, "life":0, "kind":"blocked"}
	var protected := {"tick":10, "id":4, "life":0, "kind":"protected"}
	# Tick 8 never made it. A later snapshot supplies both impacts.
	var sounds = feedback.receive([side,rear,side,cover],tank,12,1.0,true)
	check(sounds==["blocked"] and feedback.incoming.size()==2,"Missed or duplicated a simultaneous hit")
	check(feedback.incoming[0].bearing==1.57 and feedback.incoming[1].zone=="REAR","Hull-relative marks changed")
	check(feedback.receive([rear,side,cover],tank,14,1.1,true).is_empty(),"Duplicate audio")
	check(feedback.receive([protected],tank,13,1.12,true).is_empty(),"Late packet replayed")
	check(feedback.receive([protected],tank,15,1.14,true)==["protected"],"Protection not distinct")
	feedback.advance(2.0)
	check(feedback.incoming.is_empty() and feedback.outgoing.is_empty(),"Feedback did not expire")
	var blast := {"tick":17, "id":5, "life":0, "kind":"blast"}
	feedback.receive([blast],tank,17,2.2,true)
	check(feedback.incoming[0].zone=="" and not feedback.incoming[0].has("bearing"),"Area hit used an armor sector")
	tank.deaths=1
	feedback.receive([blast],tank,18,2.24,true)
	check(feedback.incoming.is_empty(),"New life inherited old hit")
	feedback.reset()
	tank.deaths=0
	feedback.receive([rear,side,cover],tank,10,3.0,false)
	check(feedback.receive([rear,side,cover],tank,12,3.1,true).is_empty() and feedback.incoming.is_empty(),"Focus replay")
	feedback.reset()
	check(feedback.receive([cover],tank,10,4.0,true)==["blocked"],"Old IDs survived redeployment")
	check(feedback.reload_transition(1.,0,true)=="","New match triggered ready sound")
	check(feedback.reload_transition(.01,224,true)=="","Recoil and breech fired together")
	check(feedback.reload_transition(.12,198,true)=="breech","Missing breech")
	check(feedback.reload_transition(.12,198,true)=="","Repeated breech")
	check(feedback.reload_transition(.72,63,true)=="shell-load","Missing loading sound")
	check(feedback.reload_transition(1.,0,true)=="reload-ready","Missing ready sound")
	feedback.reload_transition(.14,125,true)
	check(feedback.reload_transition(1.,0,true)=="reload-ready","Ammo skipped readiness")
	feedback.reload_transition(.1,200,false)
	check(feedback.reload_transition(.8,45,true)=="","Stale load after focus loss")
	var effects = preload("res://effects.gd").new()
	root.add_child(effects)
	for name in ["shield","blocked","breech","shell-load","heavy-pressure"]:
		check(effects.clips[name] is AudioStreamWAV and effects.clips[name].get_length()>0.,name+" is missing")
	effects.volume=0.
	effects.instrument("breech")
	check(not effects.ready_voice.playing,"Instrument bypassed mute")
	effects.blast(Vector3.ZERO,false,false,true)
	check(effects.fireballs[0].modulate.b>1. and effects.bursts[0][1].amount_ratio==0.,"Shield looks like masonry")
	effects.cursor=0
	effects.blast(Vector3.ZERO,false,true)
	check(effects.fireballs[0].modulate==Color.WHITE,"Pooled shield tint stuck on steel")
	effects.free()
	print(JSON.stringify({"combat_feedback_checks_passed":failures.is_empty(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
