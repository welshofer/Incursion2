extends RefCounted

static func is_alive(state: Dictionary) -> bool:
	return state.get("health",0)>0 and state.get("respawnTicksRemaining",0)<=0

static func shot_started(model: Dictionary, state: Dictionary, previous_tick: int) -> bool:
	return model.get("last_seen_tick",-2)==previous_tick and state.health>0 and state.respawnTicksRemaining<=0 and state.reloadTicksRemaining>model.state.reloadTicksRemaining

static func changed_cells(old_terrain: Array, new_terrain: Array, old_fog: PackedByteArray, new_fog: PackedByteArray) -> Array:
	var changed=[]
	for i in new_terrain.size():
		if i>=old_terrain.size() or i>=old_fog.size() or old_terrain[i]!=new_terrain[i] or old_fog[i]!=new_fog[i]:changed.append(i)
	return changed

## Only predict rotation, and never more than one authoritative step. Positions
## still interpolate strictly between collision-tested points. The host supplies
## the actual class and speed dependent turn limits in radians per tick.
static func local_angles(body: float, turret: float, steps: Dictionary, hull_turn: float, turret_turn: float, direction: Vector2) -> Vector2:
	var hull_step := float(steps.hull)*hull_turn
	var gun_step := float(steps.turret)
	var gun := turret+hull_step+gun_step*turret_turn
	if direction.length_squared()>.001:
		gun=rotate_toward(turret,atan2(-direction.x,direction.y),gun_step)
	return Vector2(body+hull_step,gun)

static func smooth_angles(previous: Vector2, target: Vector2, delta: float) -> Vector2:
	var weight=1.-exp(-delta*45.)
	return Vector2(lerp_angle(previous.x,target.x,weight),lerp_angle(previous.y,target.y,weight))
