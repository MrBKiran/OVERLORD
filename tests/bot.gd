extends RefCounted
## A player that reads only what is on screen: warned lanes, the open core and
## its own suit. `reaction` is how long a warning must be up before it acts.

const CombatState = preload("res://src/core/combat_state.gd")
const Strike = preload("res://src/core/strike.gd")


## Lanes under a warning that has been up for at least `reaction` ticks.
static func seen(state: CombatState, reaction: int) -> Array[int]:
	var lanes: Array[int] = []
	for strike: Strike in state.strikes:
		if strike.is_warned(state.phase_tick) and state.phase_tick - strike.from_tick >= reaction:
			lanes.append_array(strike.lanes)
	return lanes


## One step toward the nearest lane with no warning on it, or nothing.
static func dodge(state: CombatState, reaction: int) -> Array[int]:
	var steps: Array[int] = []
	var danger: Array[int] = seen(state, reaction)
	if state.move_lock > 0 or not danger.has(state.player_lane):
		return steps
	var best: int = state.player_lane
	var best_distance: int = 99
	for lane: int in [-1, 0, 1]:
		var distance: int = absi(lane - state.player_lane)
		if not danger.has(lane) and distance < best_distance:
			best = lane
			best_distance = distance
	if best != state.player_lane:
		steps.append(signi(best - state.player_lane))
	return steps


## Pulses whenever the core is open.
static func pulse(state: CombatState, reaction: int) -> bool:
	return state.phase == CombatState.Phase.VENT and state.shot_cooldown == 0 and state.phase_tick >= reaction


## Fires a Lance only when the charge will finish while the core is open.
static func lance(state: CombatState, reaction: int) -> bool:
	if state.charging or state.phase != CombatState.Phase.VENT or state.phase_tick < reaction:
		return false
	return state.phase_length - state.phase_tick >= state.config.lance_charge_ticks
