extends RefCounted
## Deterministic combat rules. No nodes, no rendering, no clock of its own.
##
## Call `step()` once per physics tick with that tick's commands. Not calling it
## is what pausing means. Lanes are -1 (left), 0 (centre) and +1 (right).

const CombatConfig = preload("res://src/core/combat_config.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")
const ExchangeRecord = preload("res://src/core/exchange_record.gd")
const FixedPolicy = preload("res://src/core/fixed_policy.gd")
const Stage = preload("res://src/core/stage.gd")
const Strike = preload("res://src/core/strike.gd")

enum Phase { READY, OPENING, FOLLOW_UP, VENT }
enum Outcome { NONE, VICTORY, DEFEAT }

const SWEEP_TICKS := 36       ## Warning for a single follow-up.
const TWIN_TICKS := 44        ## Two lanes may need two steps.
const DELAY_SECOND_FROM := 24 ## Delayed pulse: when the second lane appears,
const DELAY_SECOND_AT := 60   ## when it lands,
const DELAY_FIRST_AT := 84    ## and when the marked lane finally blows.

var config: CombatConfig
var policy: FixedPolicy
var stage: Stage
var fight_id: int = 0

## Training: hits cost no health, the sentry cannot fall, and every exchange
## uses the attack the player picked. Set before restart().
var practice: bool = false
var practice_kind: Stage.Kind = Stage.Kind.SWEEP

var tick: int = 0
var phase: Phase = Phase.READY
var phase_tick: int = 0             ## Ticks spent in the current phase.
var phase_length: int = 0
var outcome: Outcome = Outcome.NONE

var player_health: int = 0
var boss_health: int = 0
var shell_health: int = 0           ## Armour still covering the core.
var shell_used: bool = false
var nerve: int = 0
var player_lane: int = 0
var previous_lane: int = 0
var move_lock: int = 0              ## Ticks left in the current lane step.
var shot_cooldown: int = 0
var charging: bool = false
var charge_tick: int = 0

var strikes: Array[Strike] = []     ## Blows of the current phase.
var records: Array[ExchangeRecord] = []
var hits_taken: int = 0
var shots_landed: int = 0
var shots_shielded: int = 0
var lances_landed: int = 0
var close_calls: int = 0
var baits: int = 0

var _follow_ups: Array[Strike] = []
var _choices: int = 0
var _buffered_step: int = 0
var _buffered_shot: bool = false
var _events: Array[CombatEvent] = []


func _init(new_config: CombatConfig = null, new_policy: FixedPolicy = null,
		stage_number: int = 1) -> void:
	config = new_config if new_config != null else CombatConfig.new()
	policy = new_policy if new_policy != null else FixedPolicy.new()
	stage = Stage.make(stage_number)
	restart()


## Picks which battle the next restart begins.
func set_stage(number: int) -> void:
	stage = Stage.make(number)


## Clears every timer, buffer, counter and observation and starts a new fight.
func restart() -> void:
	policy.reset()
	fight_id += 1
	tick = 0
	outcome = Outcome.NONE
	player_health = config.player_max_health
	boss_health = stage.boss_health
	shell_health = 0
	shell_used = false
	nerve = 0
	player_lane = 0
	previous_lane = 0
	move_lock = 0
	shot_cooldown = 0
	charging = false
	charge_tick = 0
	records.clear()
	hits_taken = 0
	shots_landed = 0
	shots_shielded = 0
	lances_landed = 0
	close_calls = 0
	baits = 0
	_choices = 0
	_buffered_step = 0
	_buffered_shot = false
	_events.clear()
	_begin_exchange(config.intro_ticks)


func is_over() -> bool:
	return outcome != Outcome.NONE


## The sentry is venting: shots count, against the shell or the core.
func is_core_exposed() -> bool:
	return phase == Phase.VENT and not is_over()


func current_record() -> ExchangeRecord:
	return records.back() as ExchangeRecord


## Every lane under warning right now.
func threatened_lanes() -> Array[int]:
	var lanes: Array[int] = []
	if is_over():
		return lanes
	for strike: Strike in strikes:
		if strike.is_warned(phase_tick):
			for lane: int in strike.lanes:
				if not lanes.has(lane):
					lanes.append(lane)
	return lanes


## 0.0 at the start of the current phase, 1.0 at its deadline.
func phase_progress() -> float:
	return clampf(float(phase_tick) / float(maxi(phase_length, 1)), 0.0, 1.0)


func charge_progress() -> float:
	return clampf(float(charge_tick) / float(maxi(config.lance_charge_ticks, 1)), 0.0, 1.0) \
		if charging else 0.0


## What the next Lance would do if it landed now.
func lance_damage() -> int:
	return config.lance_damage + nerve * config.nerve_bonus_damage


## Advance one tick. `steps` are lane presses in the order they arrived.
func step(steps: Array[int] = [], fire: bool = false, lance: bool = false) -> Array[CombatEvent]:
	_events = []
	if is_over():
		return _events
	tick += 1
	phase_tick += 1
	_update_movement(steps)
	_update_weapons(fire, lance)
	if not is_over():
		_resolve_strikes()
	if not is_over() and phase_tick >= phase_length:
		_advance_phase()
	return _events


func _emit(kind: CombatEvent.Kind) -> CombatEvent:
	var event := CombatEvent.new(kind)
	_events.append(event)
	return event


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
	for strike: Strike in strikes:
		if strike.is_warned(phase_tick) and strike.at_tick - phase_tick <= config.late_dodge_ticks \
				and strike.lanes.has(previous_lane) and not strike.lanes.has(target):
			strike.close_call = true
	var event: CombatEvent = _emit(CombatEvent.Kind.MOVED)
	event.from_lane = previous_lane
	event.lane = player_lane
	if charging:
		_stop_charging()
		_emit(CombatEvent.Kind.CHARGE_CANCELLED)


func _stop_charging() -> void:
	charging = false
	charge_tick = 0


func _update_weapons(fire: bool, lance: bool) -> void:
	if shot_cooldown > 0:
		shot_cooldown -= 1
	if lance and not charging:
		charging = true
		charge_tick = 0
		_buffered_shot = false
		_emit(CombatEvent.Kind.CHARGE_STARTED)
	if charging:
		charge_tick += 1
		if charge_tick >= config.lance_charge_ticks:
			_stop_charging()
			_hit_boss(lance_damage(), true)
		return
	if fire and shot_cooldown <= config.shot_buffer_ticks:
		_buffered_shot = true
	if not _buffered_shot or shot_cooldown > 0:
		return
	_buffered_shot = false
	shot_cooldown = config.shot_cooldown_ticks
	_hit_boss(config.shot_damage, false)


func _hit_boss(damage: int, lance: bool) -> void:
	if not is_core_exposed():
		shots_shielded += 1
		_emit(CombatEvent.Kind.SHOT_SHIELDED).lance = lance
		return
	shots_landed += 1
	current_record().shots_landed += 1
	if lance:
		lances_landed += 1
		nerve = 0
	var event: CombatEvent = _emit(CombatEvent.Kind.SHOT_HIT)
	event.lance = lance
	event.amount = damage
	if shell_health > 0:
		shell_health = maxi(shell_health - damage, 0)
		if shell_health == 0:
			_emit(CombatEvent.Kind.SHELL_BROKEN)
		return
	if practice:
		boss_health -= damage
		if boss_health <= 0:
			boss_health = stage.boss_health
		return
	var half: int = stage.boss_health / 2
	if stage.shell_health > 0 and not shell_used and boss_health - damage <= half:
		# The blow that reaches half health stops there and the shell closes.
		boss_health = half
		shell_health = stage.shell_health
		shell_used = true
		_emit(CombatEvent.Kind.SHELL_CLOSED)
		return
	boss_health = maxi(boss_health - damage, 0)
	if boss_health == 0:
		_end_fight(Outcome.VICTORY)


func _resolve_strikes() -> void:
	for strike: Strike in strikes:
		if strike.resolved:
			continue
		if phase_tick == strike.from_tick and strike.from_tick > 0:
			for lane: int in strike.lanes:
				_emit(CombatEvent.Kind.WARNING).lane = lane
		if phase_tick >= strike.at_tick:
			_land(strike)
			if is_over():
				return


func _land(strike: Strike) -> void:
	strike.resolved = true
	strike.hit = strike.lanes.has(player_lane)
	for lane: int in strike.lanes:
		var event: CombatEvent = _emit(CombatEvent.Kind.STRIKE)
		event.lane = lane
		event.hit = lane == player_lane
	var record: ExchangeRecord = current_record()
	if phase == Phase.OPENING:
		record.opening_impact_tick = tick
		record.opening_hit = strike.hit
	else:
		record.follow_up_impact_tick = tick
		record.follow_up_hit = record.follow_up_hit or strike.hit
	if strike.hit:
		if not practice:
			player_health = maxi(player_health - 1, 0)
		hits_taken += 1
		if player_health == 0:
			_end_fight(Outcome.DEFEAT)
	elif strike.close_call:
		close_calls += 1
		_gain_nerve()


func _gain_nerve() -> void:
	if nerve >= config.nerve_max:
		return
	nerve += 1
	_emit(CombatEvent.Kind.NERVE).amount = nerve


func _advance_phase() -> void:
	match phase:
		Phase.READY:
			var opening: int = _warning(config.opening_ticks)
			strikes = [Strike.new([0] as Array[int], 0, opening)]
			_enter_phase(Phase.OPENING, opening)
		Phase.OPENING:
			strikes = _follow_ups
			var length: int = 0
			for strike: Strike in strikes:
				length = maxi(length, strike.at_tick)
			_enter_phase(Phase.FOLLOW_UP, length)
		Phase.FOLLOW_UP:
			strikes = []
			var length: int = config.vent_ticks
			var record: ExchangeRecord = current_record()
			if _was_baited(record):
				record.baited = true
				baits += 1
				length += config.bait_vent_bonus
				_emit(CombatEvent.Kind.BAITED).lane = record.expects
				_gain_nerve()
			_enter_phase(Phase.VENT, length)
		Phase.VENT:
			_begin_exchange(config.ready_ticks)


## The sentry covered the side it had learned, and the player opened the other way.
func _was_baited(record: ExchangeRecord) -> bool:
	return record.expects != 0 and record.follow_up_lane == record.expects \
		and record.opening_dodge == -record.expects and not record.opening_hit


## The follow-up is chosen and logged here, before any dodge is accepted.
func _begin_exchange(ready_length: int) -> void:
	var record := ExchangeRecord.new()
	record.fight_id = fight_id
	record.number = records.size() + 1
	record.decision_tick = tick
	record.kind = practice_kind if practice else stage.kind_for(records.size())
	_follow_ups = _build_follow_ups(record)
	records.append(record)

	previous_lane = player_lane
	player_lane = 0
	move_lock = 0 if previous_lane == 0 else config.move_ticks
	_buffered_step = 0
	_stop_charging()
	strikes = []
	_enter_phase(Phase.READY, ready_length)


func _choose(record: ExchangeRecord) -> int:
	var choice: Dictionary = policy.choose(_choices)
	_choices += 1
	var lane: int = choice["lane"]
	if record.follow_up_lanes.is_empty():
		record.follow_up_lane = lane
		record.follow_up_reason = choice["reason"]
		record.follow_up_forced = choice["forced"]
		record.expects = choice.get("expects", 0)
	record.follow_up_lanes.append(lane)
	return lane


func _build_follow_ups(record: ExchangeRecord) -> Array[Strike]:
	var first: int = _choose(record)
	var sweep: int = _warning(SWEEP_TICKS)
	match record.kind:
		Stage.Kind.DOUBLE:
			return [Strike.new([first] as Array[int], 0, sweep),
				Strike.new([_choose(record)] as Array[int], sweep, sweep * 2)]
		Stage.Kind.DELAYED:
			return [Strike.new([first] as Array[int], 0, _warning(DELAY_FIRST_AT), true),
				Strike.new([_choose(record)] as Array[int], _warning(DELAY_SECOND_FROM), _warning(DELAY_SECOND_AT))]
		Stage.Kind.TWIN:
			# A side lane brings the centre with it. The centre brings a side.
			var other: int = 0 if first != 0 else (-1 if record.number % 2 == 0 else 1)
			return [Strike.new([first, other] as Array[int], 0, _warning(TWIN_TICKS))]
		_:
			return [Strike.new([first] as Array[int], 0, sweep)]


## A warning's length under the player's setting. It can only get longer.
func _warning(ticks: int) -> int:
	return roundi(ticks * maxf(config.warning_scale, 1.0))


func _enter_phase(new_phase: Phase, length: int) -> void:
	phase = new_phase
	phase_tick = 0
	phase_length = length
	_emit(CombatEvent.Kind.PHASE_STARTED).phase = new_phase


func _end_fight(result: Outcome) -> void:
	outcome = result
	_buffered_step = 0
	_buffered_shot = false
	_stop_charging()
	_emit(CombatEvent.Kind.FIGHT_ENDED).hit = result == Outcome.VICTORY
