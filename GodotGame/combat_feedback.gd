extends RefCounted
## Consume private host events once, even across missing renderer snapshots.
## Keep no world coordinates, player identities or history of older lives.
const LIFE_TICKS := 24
const MAX_EVENTS := 16
var life := -1
var last_tick := -1
var last_id := 0
var incoming: Array = []
var outgoing: Dictionary = {}
var reload_step := -1

func reset() -> void:
	life = -1
	last_tick = -1
	last_id = 0
	silence()

func silence() -> void:
	incoming.clear()
	outgoing = {}
	reload_step = -1

func advance(time: float) -> void:
	if not outgoing.is_empty() and time >= float(outgoing.until):
		outgoing = {}
	while not incoming.is_empty() and time >= float(incoming.front().until):
		incoming.pop_front()

func receive(events: Array, tank: Dictionary, tick: int, time: float, active: bool) -> Array:
	var sounds := []
	if tick < last_tick:
		return sounds
	var alive := int(tank.get("health",0)) > 0 and int(tank.get("respawnTicksRemaining",0)) == 0
	var current := maxi(0,int(tank.get("deaths",0)) - (0 if alive else 1))
	if life != current or not active:
		silence()
	life = current
	last_tick = tick
	advance(time)
	var floor_id := last_id
	if events.is_empty() or events.size() > MAX_EVENTS:
		return sounds
	var accepted := {}
	for event in events:
		var id := int(event.get("id",0))
		var age := tick - int(event.get("tick",-1))
		if id <= floor_id or accepted.has(id) or age < 0 or age >= LIFE_TICKS or int(event.get("life",-1)) != life:
			continue
		accepted[id] = true
		last_id = maxi(last_id,id)
		if not active or not alive:
			continue
		var kind := str(event.get("kind",""))
		var zone := str(event.get("zone","")).to_upper()
		if kind in ["strike","hit"] and zone not in ["FRONT","SIDE","REAR"]:
			continue
		var mark := {"kind":kind, "zone":zone, "until":time + (LIFE_TICKS-age)/30.0, "id":id}
		if kind in ["hit","shield","blast"]:
			if kind == "hit":
				mark.bearing = float(event.bearing)
			if incoming.size() >= MAX_EVENTS:
				incoming.pop_front()
			incoming.append(mark)
		elif kind in ["strike","protected","blocked","structure"]:
			if id > int(outgoing.get("id",0)):
				outgoing = mark
			if kind in ["blocked","protected"]:
				sounds.append(kind)
	return sounds

## All thresholds use the host's reload fraction. An ammo case can jump over
## a stage. Only the latest reached stage should sound.
func reload_transition(progress: float, ticks: int, active: bool) -> String:
	if not active:
		reload_step = -1
		return ""
	var next := 3 if ticks <= 0 else (2 if progress >= .66 else (1 if progress >= .08 else 0))
	var previous := reload_step
	reload_step = next
	if previous < 0 or next <= previous:
		return ""
	return ["","breech","shell-load","reload-ready"][next]
