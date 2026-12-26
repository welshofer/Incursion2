extends SceneTree

class Match extends "res://battlefield.gd":
	var messages=[]
	func send(message: Dictionary):messages.append(message)

var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)

func _initialize():call_deferred("run")

func run():
	var game=Match.new()
	var hud=preload("res://hud.gd").new()
	root.add_child(hud)
	game.hud=hud
	var live={"id":1,"playerIndex":1,"position":{"x":12,"y":32},"health":100,"deaths":1,"respawnTicksRemaining":0}
	game.frame={"tick":108,"tanks":[live]}
	var rates={}
	for hz in [30,48,60,72,75,90,120,144]:
		game.input_elapsed=0.
		var sent=0
		for i in hz*100:
			if game.input_due(1./hz):sent+=1
		rates[hz]=sent/100.
		check(absi(sent-3000)<=1,"%d Hz render loop is discarding input time" % hz)
	var elapsed=0.
	var variable=0
	for i in 9000:
		var delta=1./[60.,90.,72.,120.,48.][i%5]
		elapsed+=delta
		if game.input_due(delta):variable+=1
	check(absf(variable-elapsed*30.)<=1.,"Variable frame rate drifted from the simulation clock")
	check(game.input_due(0.3) and not game.input_due(0.),"A hitch generated a backlog")
	game.queue_action("fire")
	game.queue_action("mine")
	game.queue_action("ability",{"x":13.,"y":31.})
	# A snapshot can arrive between the input callback and this render update.
	game.frame.tick=109
	game.send_input(Vector3.ZERO)
	check(game.messages.size()==3,"Lost simultaneous taps")
	for i in 3:
		var msg=game.messages[i]
		check(msg.tap.observedTick==108 and msg.tap.life==1 and msg.tap.id==i+1,"Tap inherited a newer view")
		check(not msg.input.firing and not msg.input.abilityActivated and not msg.input.dropMine,"Duplicated action as held input")
	check(game.messages[2].tap.target=={"x":13.,"y":31.},"Artillery tap lost the selected point")
	game.send_input(Vector3.ZERO)
	check(not game.messages[-1].has("tap"),"Loopback link repeated a tap")
	var cues=game.feedback
	var time=game.now()
	check(cues.label("fire","")=="SENT","No immediate feedback")
	cues.drawn(time+.012,null)
	check(cues.last_draw_ms>=11.9 and not cues.needs_draw,"First drawn feedback not measured")
	cues.confirm([{"id":1,"kind":"mine","result":"accepted"}],time+.03)
	check(cues.label("fire","")=="SENT","Mismatched receipt acknowledged fire")
	cues.confirm([{"id":2,"kind":"mine","result":"blocked"},{"id":1,"kind":"fire","result":"accepted"}],time+.08)
	check(cues.label("fire","")=="FIRED" and cues.label("mine","")=="BLOCKED","Out-of-order confirmations crossed")
	cues.press("fire",live,109,time+.1)
	cues.confirm([{"id":1,"kind":"fire","result":"accepted"}],time+.12)
	check(cues.label("fire","")=="SENT","Old response overwrote a new press")
	cues.confirm([{"id":4,"kind":"fire","result":"reloading"},{"id":3,"kind":"ability","result":"expired"}],time+.2)
	check(cues.label("fire","")=="RELOAD" and cues.label("ability","")=="EXPIRED","Rejection cues overlap")
	cues.press("mine",live,109,time+.3)
	cues.advance(time+1.)
	check(cues.label("mine","")=="NO ACK" and cues.pending.is_empty(),"Missing reply claimed success or stayed stuck")
	cues.advance(time+2.)
	check(cues.latest.is_empty(),"Feedback did not fade")
	game.release_controls()
	game.queue_action("mine")
	check(cues.queue[0].id==6,"ID reused on focus recovery")
	game.set_activity(true)
	check(cues.queue.size()==1 and cues.pending.has(6),"A duplicate activation erased a queued mine")
	game.send_input(Vector3.ZERO)
	game.set_activity(true)
	cues.confirm([{"id":6,"kind":"mine","result":"accepted"}],game.now()+.03)
	check(cues.label("mine","")=="PLACED","A duplicate activation erased a mine confirmation")
	game.queue_action("fire")
	game.set_activity(false)
	check(cues.pending.is_empty() and cues.queue.is_empty(),"Controls survived an actual focus loss")
	game.set_activity(true)
	game.queue_action("fire")
	game.set_host_stalled(true,1)
	check(cues.pending.is_empty() and cues.queue.is_empty(),"Stale tap survived host stall")
	game.set_host_stalled(false,2)
	live.health=0
	game.queue_action("fire")
	check(cues.queue.is_empty(),"Dead tank fired")
	var steps={"hull":.05,"turret":.08}
	var pose=game.frame_logic.local_angles(.1,-.3,steps,1.,0.,Vector2.RIGHT)
	check(is_equal_approx(pose.x,.15) and is_equal_approx(pose.y,-.38),"Visual turn exceeded the host step")
	pose=game.frame_logic.local_angles(.1,PI-.01,steps,-1.,0.,Vector2(.01,-1))
	check(absf(angle_difference(pose.y,-PI+.01))<.001,"Barrel took long route around the angle wrap")
	pose=game.frame_logic.local_angles(.1,0.,steps,1.,-1.,Vector2.ZERO)
	check(is_equal_approx(pose.y,-.03),"Keyboard traverse lost the hull contribution")
	game.camera.free();game.audio_listener.free();game.free();hud.free()
	print(JSON.stringify({"action_feedback_passed":failures.is_empty(),"cadence_hz":rates,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
