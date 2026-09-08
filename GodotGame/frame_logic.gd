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
