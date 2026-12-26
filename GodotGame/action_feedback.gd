extends RefCounted
## Per-match, per-life tap history. Only Swift can confirm an action.
## Keep the ID increasing across focus changes and host reconnections.

const CAPACITY := 8
const CONFIRM_SECONDS := 0.60
const DISPLAY_SECONDS := 0.85
const ACCEPTED := {"fire":"FIRED","mine":"PLACED","ability":"ACTIVE"}
const LABELS := {"pending":"SENT","reloading":"RELOAD","cooling":"WAIT",
	"empty":"EMPTY","blocked":"BLOCKED","expired":"EXPIRED","unknown":"NO ACK"}

var next_id := 1
var pending := {}
var latest := {}
var queue: Array[Dictionary] = []
var last_ack_ms := -1.0
var last_draw_ms := -1.0
var needs_draw := false

func clear() -> void:
	needs_draw=false
	pending.clear()
	latest.clear()
	queue.clear()

func press(kind: String, state: Dictionary, tick: int, time: float, target=null) -> void:
	if pending.size()>=CAPACITY or queue.size()>=CAPACITY:
		latest[kind]={"id":0,"result":"blocked","until":time+DISPLAY_SECONDS}
		return
	var tap := {"id":next_id,"kind":kind,"observedTick":tick,"life":int(state.get("deaths",0))}
	if target!=null:tap.target=target
	queue.append(tap)
	pending[next_id]={"kind":kind,"start":time}
	needs_draw=true
	latest[kind]={"id":next_id,"result":"pending","until":time+CONFIRM_SECONDS,"start":time}
	next_id+=1

func confirm(receipts: Array, time: float, recorder=null) -> void:
	for receipt in receipts:
		var id := int(receipt.id)
		if not pending.has(id) or pending[id].kind!=receipt.kind:continue
		last_ack_ms=(time-float(pending[id].start))*1000.
		if recorder!=null:recorder.record_reply(receipt,last_ack_ms)
		finish(id,receipt.result,time)

func finish(id: int, result: String, time: float) -> void:
	var kind: String=pending[id].kind
	pending.erase(id)
	if latest[kind].id==id:
		latest[kind].result=result
		latest[kind].until=time+DISPLAY_SECONDS

func advance(time: float) -> void:
	if not pending.is_empty():
		for id in pending.keys():
			# A lost response cannot prove that the host rejected a command.
			if time-float(pending[id].start)>=CONFIRM_SECONDS:finish(id,"unknown",time)
	if not latest.is_empty():
		for kind in latest.keys():
			if latest[kind].until<=time:latest.erase(kind)

func label(kind: String, fallback: String) -> String:
	if not latest.has(kind):return fallback
	var result: String=latest[kind].result
	if result=="accepted":return ACCEPTED[kind]
	return LABELS.get(result,fallback)

# Called only after the sights actually draw an indicator. The renderer's
# frame_post_draw signal measures submission, not physical screen scanout.
func drawn(time: float, recorder) -> void:
	needs_draw=false
	for kind in latest:
		var cue: Dictionary=latest[kind]
		if not cue.has("start"):continue
		last_draw_ms=(time-float(cue.start))*1000.
		cue.erase("start")
		if recorder!=null:recorder.record_press(cue.id,kind,last_draw_ms)
