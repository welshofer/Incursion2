extends SceneTree

var failures=[]
func check(ok: bool, message: String):
	if not ok:failures.append(message);printerr(message)
func _initialize():call_deferred("run")
func run():
	var hud=preload("res://hud.gd").new();root.add_child(hud)
	# No renderer startup/network needed: exercise the production status/input paths.
	var battlefield=preload("res://battlefield.gd").new()
	battlefield.opening_attempts=1
	check(battlefield.can_retry_opening(),"An expired initial hello cannot recover")
	battlefield.opening_attempts=3
	check(not battlefield.can_retry_opening(),"An expired hello can retry forever")
	battlefield.opening_attempts=1;battlefield.handshake_complete=true
	check(not battlefield.can_retry_opening(),"An accepted match could reconnect with old commands")
	battlefield.hud=hud;battlefield.hello_sent=true
	hud.install_sights(Control.new())
	battlefield.set_host_stalled(true)
	await process_frame
	await process_frame
	var status=hud.connection_status.get_global_rect()
	var leave=hud.host_leave_button.get_global_rect()
	check(status.has_area() and leave.has_area() and not status.intersects(leave),
		"Host-stall text intersects Leave Match: %s / %s"%[status,leave])
	check(hud.root.get_global_rect().encloses(leave),"Leave Match is outside the viewport")
	for second in range(4,20):
		battlefield.heartbeat_at=float(second)
		battlefield.update_connection_status(float(second))
		check(not battlefield.connection_stale,"Healthy local heartbeat marked stale")
		check(hud.connection_status.text.begins_with("Waiting for host…"),"Local heartbeat hid remote stall")
	battlefield.fire_pressed=true;battlefield.ability_pressed=true;battlefield.mine_pressed=true
	battlefield.send_input(Vector3.ZERO)
	check(not battlefield.fire_pressed and not battlefield.ability_pressed and not battlefield.mine_pressed,"Stale actions retained")
	check(hud.host_leave_button.visible,"Leave path missing during host stall")
	var leaves=[0];hud.leave_requested.connect(func():leaves[0]+=1)
	hud.host_leave_button.pressed.emit();check(leaves[0]==1,"Leave action blocked by stall")
	battlefield.set_host_stalled(false,2);battlefield.update_connection_status(19)
	check(hud.connection_status.text.is_empty() and not hud.host_leave_button.visible,"Recovery did not restore HUD")
	check(battlefield.input_generation==2,"Recovery input generation missing")
	check(battlefield.suppress_fire,"Held fire replayed on recovery")
	battlefield.camera.free();battlefield.audio_listener.free()
	battlefield.free();hud.free()
	print(JSON.stringify({"host_stall_checks_passed":failures.is_empty(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
