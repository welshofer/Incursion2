extends SceneTree
## Replay actual Swift route deliveries at 60 Hz. Angles are visual and
## host-authoritative terrain and movement remain in the Swift fixture.
const Pose = preload("res://frame_logic.gd")
var failed=false

func summary(samples: Array) -> Dictionary:
	samples.sort()
	var last=samples.size()-1
	return {"count":last+1,"p50":samples[floori(.5*last)],"p95":samples[floori(.95*last)],"max":samples[last]}

func measure(routes: Array, role: String) -> Dictionary:
	var reply=[]
	var age=[]
	var forward=[]
	var backward=[]
	for route in routes:
		var replies=route.localReplies if role=="host" else route.remoteReplies
		reply.append_array(replies.values())
		var poses=route[role]
		for frame in poses:
			var lag=frame.ms-float(frame.tick)*1000./30.
			if lag < -.001 or lag > float(route.rtt)/2.+12.: failed=true
			age.append(maxf(0.,lag))
		var cursor=0
		var value=Vector2(poses[0].body,poses[0].turret)
		var peak=0.
		var reversal=0.
		for i in range(60):
			var time=i*1000./60.
			if time<poses[0].ms:continue
			while cursor+1<poses.size() and poses[cursor+1].ms<=time: cursor+=1
			var frame=poses[cursor]
			var turn=1. if time>=100 and time<700 else 0.
			var target=Pose.local_angles(frame.body,frame.turret,frame.steps,turn,0.,Vector2.ZERO)
			var next=Pose.smooth_angles(value,target,1./60.) if time-frame.ms<=150 else Vector2(frame.body,frame.turret)
			var step=rad_to_deg(angle_difference(value.x,next.x))
			if not is_finite(step):failed=true
			peak=maxf(peak,step)
			reversal=maxf(reversal,-step)
			value=next
		# Steering is always positive. Any step back is a correction.
		if peak<=0 or reversal>rad_to_deg(poses[0].steps.hull)+.01:failed=true
		forward.append(peak)
		backward.append(reversal)
	return {"reply_ms":summary(reply),"snapshot_age_ms":summary(age),
		"peak_frame_turn_degrees":summary(forward),"peak_reverse_correction_degrees":summary(backward)}

func _initialize():
	var path=OS.get_cmdline_user_args()[0]
	var routes=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not routes is Array or routes.size()!=18:
		quit(1)
		return
	var report={"host":measure(routes,"host"),"guest":measure(routes,"guest")}
	for rtt in [0,60,120]:
		var group=routes.filter(func(row):return int(row.rtt)==rtt)
		report["guest_%d"%rtt]=measure(group,"guest")
	print("ROUTE_METRICS "+JSON.stringify(report))
	quit(1 if failed else 0)
