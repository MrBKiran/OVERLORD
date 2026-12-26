extends RefCounted
## Deterministic combat rules. No nodes, no rendering, no clock of its own.
##
## Call `step()` once per physics tick with that tick's commands. Not calling it
## is what pausing means. Lanes are -1 (left), 0 (centre) and +1 (right).

const CombatConfig = preload("res://src/core/combat_config.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")
const ExchangeRecord = preload("res://src/core/exchange_record.gd")
const FixedPolicy = preload("res://src/core/fixed_policy.gd")

enum Phase { READY, OPENING, FOLLOW_UP, VENT }
enum Outcome { NONE, VICTORY, DEFEAT }

var config: CombatConfig
var policy: FixedPolicy
var fight_id: int = 0

var tick: int = 0
var phase: Phase = Phase.READY
var phase_tick: int = 0             ## Ticks spent in the current phase.
var phase_length: int = 0
var outcome: Outcome = Outcome.NONE

var player_health: int = 0
var boss_health: int = 0
var player_lane: int = 0
var previous_lane: int = 0
var move_lock: int = 0              ## Ticks left in the current lane step.
var shot_cooldown: int = 0

var records: Array[ExchangeRecord] = []
var hits_taken: int = 0
var shots_landed: int = 0
var shots_shielded: int = 0

var _buffered_step: int = 0
var _buffered_shot: bool = false
var _events: Array[CombatEvent] = []


func _init(new_config: CombatConfig = null, new_policy: FixedPolicy = null) -> void:
	config = new_config if new_config != null else CombatConfig.new()
	policy = new_policy if new_policy != null else FixedPolicy.new()
	restart()


## Clears every timer, buffer, counter and observation and starts a new fight.
func restart() -> void:
	policy.reset()
	fight_id += 1
	tick = 0
	outcome = Outcome.NONE
	player_health = config.player_max_health
	boss_health = config.boss_max_health
	player_lane = 0
	previous_lane = 0
	move_lock = 0
	shot_cooldown = 0
	records.clear()
	hits_taken = 0
	shots_landed = 0
	shots_shielded = 0
	_buffered_step = 0
	_buffered_shot = false
	_events.clear()
	_begin_exchange(config.intro_ticks)


func is_over() -> bool:
	return outcome != Outcome.NONE


func is_core_exposed() -> bool:
	return phase == Phase.VENT and not is_over()


func current_record() -> ExchangeRecord:
	return records.back() as ExchangeRecord


## Lane under warning right now, or `null` when the floor is safe.
func threatened_lane() -> Variant:
	if is_over():
		return null
	if phase == Phase.OPENING:
		return 0
	if phase == Phase.FOLLOW_UP:
		return current_record().follow_up_lane
	return null


## 0.0 at the start of the current phase, 1.0 at its deadline.
func phase_progress() -> float:
	return clampf(float(phase_tick) / float(maxi(phase_length, 1)), 0.0, 1.0)


## Advance one tick. `steps` are lane presses in the order they arrived.
func step(steps: Array[int] = [], fire: bool = false) -> Array[CombatEvent]:
	_events = []
	if is_over():
		return _events
	tick += 1
	phase_tick += 1
	_update_movement(steps)
	_update_weapon(fire)
	if not is_over() and phase_tick >= phase_length:
		_advance_phase()
	return _events


func _update_movement(steps: Array[int]) -> void:
	if move_lock > 0:
		move_lock -= 1
	# The player is held at centre during the reset cue.
	if phase == Phase.READY:
		return
	for direction: int in steps:
		_buffered_step = signi(direction)
		_try_buffered_step()
	_try_buffered_step()


func _try_buffered_step() -> void:
	if move_lock > 0 or _buffered_step == 0:
		return
	var target: int = clampi(player_lane + _buffered_step, -1, 1)
	_buffered_step = 0
	if target == player_lane:
		return
	previous_lane = player_lane
	player_lane = target
	move_lock = config.move_ticks
	if phase == Phase.OPENING and previous_lane == 0 and current_record().opening_dodge == 0:
		current_record().opening_dodge = target
	var event := CombatEvent.new(CombatEvent.Kind.MOVED)
	event.from_lane = previous_lane
	event.lane = player_lane
	_events.append(event)


func _update_weapon(fire: bool) -> void:
	if shot_cooldown > 0:
		shot_cooldown -= 1
	if fire and shot_cooldown <= config.shot_buffer_ticks:
		_buffered_shot = true
	if not _buffered_shot or shot_cooldown > 0:
		return
	_buffered_shot = false
	shot_cooldown = config.shot_cooldown_ticks
	if not is_core_exposed():
		shots_shielded += 1
		_events.append(CombatEvent.new(CombatEvent.Kind.SHOT_SHIELDED))
		return
	boss_health = maxi(boss_health - config.shot_damage, 0)
	shots_landed += 1
	current_record().shots_landed += 1
	_events.append(CombatEvent.new(CombatEvent.Kind.SHOT_HIT))
	if boss_health == 0:
		_end_fight(Outcome.VICTORY)


func _advance_phase() -> void:
	match phase:
		Phase.READY:
			_enter_phase(Phase.OPENING, config.opening_ticks)
		Phase.OPENING:
			var record: ExchangeRecord = current_record()
			record.opening_impact_tick = tick
			record.opening_hit = _strike(0)
			if not is_over():
				_enter_phase(Phase.FOLLOW_UP, config.follow_up_ticks)
		Phase.FOLLOW_UP:
			var record: ExchangeRecord = current_record()
			record.follow_up_impact_tick = tick
			record.follow_up_hit = _strike(record.follow_up_lane)
			if not is_over():
				_enter_phase(Phase.VENT, config.vent_ticks)
		Phase.VENT:
			_begin_exchange(config.ready_ticks)


## The follow-up is chosen and logged here, before any dodge is accepted.
func _begin_exchange(ready_length: int) -> void:
	var record := ExchangeRecord.new()
	record.fight_id = fight_id
	record.number = records.size() + 1
	record.decision_tick = tick
	var choice: Dictionary = policy.choose(records.size())
	record.follow_up_lane = choice["lane"]
	record.follow_up_reason = choice["reason"]
	record.follow_up_forced = choice["forced"]
	records.append(record)

	previous_lane = player_lane
	player_lane = 0
	move_lock = 0 if previous_lane == 0 else config.move_ticks
	_buffered_step = 0
	_enter_phase(Phase.READY, ready_length)


func _enter_phase(new_phase: Phase, length: int) -> void:
	phase = new_phase
	phase_tick = 0
	phase_length = length
	var event := CombatEvent.new(CombatEvent.Kind.PHASE_STARTED)
	event.phase = new_phase
	_events.append(event)


func _strike(lane: int) -> bool:
	var was_hit: bool = player_lane == lane
	var event := CombatEvent.new(CombatEvent.Kind.STRIKE)
	event.lane = lane
	event.hit = was_hit
	_events.append(event)
	if was_hit:
		player_health = maxi(player_health - 1, 0)
		hits_taken += 1
		if player_health == 0:
			_end_fight(Outcome.DEFEAT)
	return was_hit


func _end_fight(result: Outcome) -> void:
	outcome = result
	_buffered_step = 0
	_buffered_shot = false
	var event := CombatEvent.new(CombatEvent.Kind.FIGHT_ENDED)
	event.hit = result == Outcome.VICTORY
	_events.append(event)
