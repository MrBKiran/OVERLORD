extends SceneTree
## Headless tests:  godot --headless --path . --script res://tests/run.gd
## Exits with code 1 if any check fails.

const CombatConfig = preload("res://src/core/combat_config.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")
const FixedPolicy = preload("res://src/core/fixed_policy.gd")
const InputAdapter = preload("res://src/input/input_adapter.gd")
const HudView = preload("res://src/view/hud_view.gd")
const Sfx = preload("res://src/audio/sfx.gd")

const Phase = CombatState.Phase
const Outcome = CombatState.Outcome

var _checks: int = 0
var _failures: Array[String] = []
var _test: String = ""
var _errors := ErrorCounter.new()


## A script error only aborts the function it happens in, so count them too.
class ErrorCounter extends Logger:
	var messages: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			return
		var detail: String = code if rationale.is_empty() else rationale
		messages.append("%s (%s:%d in %s)" % [detail, file, line, function])


## Records when the rules ask for a follow-up, and with what.
class SpyPolicy extends FixedPolicy:
	var calls: Array[int] = []

	func choose(exchange_index: int) -> Dictionary:
		calls.append(exchange_index)
		return super.choose(exchange_index)


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _run() -> void:
	var rules: Array[Callable] = [
		test_holding_still_takes_damage,
		test_leaving_the_lane_avoids_the_strike,
		test_dodge_on_the_last_tick_counts,
		test_follow_up_cycle_is_left_right_centre,
		test_follow_up_is_locked_before_the_opening_cue,
		test_opening_dodge_cannot_change_the_follow_up,
		test_opening_dodge_record,
		test_one_press_moves_one_lane,
		test_moves_are_ignored_during_ready,
		test_each_strike_resolves_once,
		test_shielded_shots_do_no_damage,
		test_vent_shots_respect_cooldown,
		test_early_press_is_buffered,
		test_skilled_bot_wins_untouched,
		test_idle_player_loses,
		test_a_quarter_second_reaction_is_enough,
		test_nothing_happens_after_the_fight_ends,
		test_restart_clears_everything,
		test_same_commands_give_same_fight,
		test_key_repeat_is_ignored,
	]
	for test: Callable in rules:
		_test = test.get_method()
		test.call()

	for test: Callable in [test_scene_pause_and_restart, test_scene_play_to_the_end]:
		_test = test.get_method()
		await test.call()

	var total: int = rules.size() + 2
	for message: String in _errors.messages:
		_failures.append("engine error: " + message)
	OS.remove_logger(_errors)
	if _failures.is_empty():
		print("PASS  %d tests, %d checks" % [total, _checks])
		quit(0)
	else:
		for failure: String in _failures:
			print("FAIL  ", failure)
		print("FAILED  %d of %d checks" % [_failures.size(), _checks])
		quit(1)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append("%s: %s" % [_test, message])


# --- helpers -----------------------------------------------------------------

## Step with no input until `phase` begins.
func advance_to(state: CombatState, phase: CombatState.Phase) -> void:
	var guard: int = 0
	while (state.phase != phase or state.phase_tick != 0) and not state.is_over() and guard < 2000:
		state.step()
		guard += 1


func idle(state: CombatState, ticks: int) -> void:
	for i: int in ticks:
		state.step()


## Plays well: leaves every threatened lane and fires only at an open core.
func bot_commands(state: CombatState) -> Array:
	var steps: Array[int] = []
	var threat: Variant = state.threatened_lane()
	if threat != null and threat == state.player_lane and state.move_lock == 0:
		steps.append(-1 if state.player_lane >= 0 else 1)
	var fire: bool = state.phase == Phase.VENT and state.shot_cooldown == 0
	return [steps, fire]


func play_bot(state: CombatState, limit: int = 20000) -> void:
	while not state.is_over() and state.tick < limit:
		var commands: Array = bot_commands(state)
		state.step(commands[0], commands[1])


# --- rules -------------------------------------------------------------------

func test_holding_still_takes_damage() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.OPENING)
	idle(state, state.config.opening_ticks - 1)
	check(state.player_health == 5, "no damage before the deadline")
	state.step()
	check(state.player_health == 4, "centre strike costs one health")
	check(state.current_record().opening_hit, "hit is recorded")


func test_leaving_the_lane_avoids_the_strike() -> void:
	for direction: int in [-1, 1]:
		var state := CombatState.new()
		advance_to(state, Phase.OPENING)
		state.step([direction])
		idle(state, state.config.opening_ticks)
		check(state.player_health == 5, "dodging %d avoids the centre strike" % direction)


func test_dodge_on_the_last_tick_counts() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.OPENING)
	idle(state, state.config.opening_ticks - 1)
	state.step([1])
	check(state.phase == Phase.FOLLOW_UP and state.player_health == 5, "input on the impact tick still dodges")


func test_follow_up_cycle_is_left_right_centre() -> void:
	var state := CombatState.new()
	play_bot(state)
	var lanes: Array[int] = []
	for record: CombatState.ExchangeRecord in state.records:
		lanes.append(record.follow_up_lane)
	check(lanes.slice(0, 4) == [-1, 1, 0, -1], "got %s" % [lanes])


func test_follow_up_is_locked_before_the_opening_cue() -> void:
	var spy := SpyPolicy.new()
	var state := CombatState.new(null, spy)
	check(spy.calls == [0], "first choice is made while the floor is still safe")
	advance_to(state, Phase.VENT)
	check(spy.calls == [0], "no second choice during the exchange")
	advance_to(state, Phase.READY)
	check(spy.calls == [0, 1], "next choice is made at the next ready")
	var record: CombatState.ExchangeRecord = state.records[0]
	check(record.decision_tick < record.opening_impact_tick - state.config.opening_ticks + 1,
		"decision tick precedes the first tick of the opening")


func test_opening_dodge_cannot_change_the_follow_up() -> void:
	var lanes: Array[int] = []
	for direction: int in [-1, 0, 1]:
		var state := CombatState.new()
		advance_to(state, Phase.OPENING)
		var steps: Array[int] = []
		if direction != 0:
			steps.append(direction)
		state.step(steps)
		advance_to(state, Phase.FOLLOW_UP)
		lanes.append(state.current_record().follow_up_lane)
	check(lanes == [-1, -1, -1], "got %s" % [lanes])


func test_opening_dodge_record() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.OPENING)
	state.step([-1])
	idle(state, state.config.move_ticks)
	state.step([1])
	check(state.current_record().opening_dodge == -1, "only the first move out of centre counts")

	state = CombatState.new()
	advance_to(state, Phase.FOLLOW_UP)
	state.step([1])
	check(state.current_record().opening_dodge == 0, "no opening move is recorded as unknown")


func test_one_press_moves_one_lane() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.OPENING)
	state.step([1])
	check(state.player_lane == 1, "one press, one lane")
	idle(state, state.config.move_ticks)
	state.step([1])
	check(state.player_lane == 1, "the outer lane is a wall")
	state.step([-1])
	check(state.player_lane == 0, "step back to centre")
	state.step([-1])
	check(state.player_lane == 0, "second press waits for the step to finish")
	idle(state, state.config.move_ticks)
	check(state.player_lane == -1, "then applies once")


func test_moves_are_ignored_during_ready() -> void:
	var state := CombatState.new()
	state.step([-1])
	check(state.player_lane == 0, "held at centre during the reset cue")
	advance_to(state, Phase.OPENING)
	state.step()
	check(state.player_lane == 0, "a ready-phase press does not carry over")


func test_each_strike_resolves_once() -> void:
	var state := CombatState.new()
	var strikes: int = 0
	var damage: int = 0
	while state.records.size() < 3 and not state.is_over():
		var before: int = state.player_health
		var hit_events: int = 0
		for event: CombatEvent in state.step():
			if event.kind == CombatEvent.Kind.STRIKE:
				strikes += 1
				hit_events += int(event.hit)
		check(before - state.player_health == hit_events, "damage matches hit events on tick %d" % state.tick)
		damage += before - state.player_health
	check(strikes == 4, "two completed exchanges give four strikes, got %d" % strikes)
	check(damage == 5 - state.player_health, "total damage adds up")


func test_shielded_shots_do_no_damage() -> void:
	var state := CombatState.new()
	while state.phase != Phase.VENT or state.phase_tick != 0:
		state.step([], true)
		if state.phase != Phase.VENT:
			check(state.boss_health == 12, "shield holds in phase %d" % state.phase)
	check(state.shots_shielded > 0 and state.shots_landed == 0, "shots were counted as shielded")


func test_vent_shots_respect_cooldown() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.VENT)
	while state.phase == Phase.VENT:
		state.step([], true)
	check(state.shots_landed == 3, "54 tick vent fits three shots, got %d" % state.shots_landed)
	check(state.boss_health == 9, "one damage per hit")


func test_early_press_is_buffered() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.VENT)
	state.step([], true)
	idle(state, state.config.shot_cooldown_ticks - 8)
	state.step([], true)
	idle(state, 10)
	check(state.shots_landed == 1, "a press far too early is dropped")

	state = CombatState.new()
	advance_to(state, Phase.VENT)
	state.step([], true)
	idle(state, state.config.shot_cooldown_ticks - 4)
	state.step([], true)
	idle(state, 10)
	check(state.shots_landed == 2, "a press just before ready still fires")


func test_skilled_bot_wins_untouched() -> void:
	var state := CombatState.new()
	play_bot(state)
	check(state.outcome == Outcome.VICTORY, "bot wins")
	check(state.boss_health == 0 and state.player_health == 5, "without taking damage")
	check(state.records.size() == 4, "in four exchanges, got %d" % state.records.size())


func test_idle_player_loses() -> void:
	var state := CombatState.new()
	idle(state, 3000)
	check(state.outcome == Outcome.DEFEAT and state.player_health == 0, "standing still loses")


## Fairness: a player who only reacts 15 ticks after each cue can still win clean.
func test_a_quarter_second_reaction_is_enough() -> void:
	var state := CombatState.new()
	while not state.is_over() and state.tick < 20000:
		var commands: Array = bot_commands(state) if state.phase_tick >= 15 else [[] as Array[int], false]
		state.step(commands[0], commands[1])
	check(state.outcome == Outcome.VICTORY and state.hits_taken == 0,
		"outcome %d with %d hits" % [state.outcome, state.hits_taken])


func test_nothing_happens_after_the_fight_ends() -> void:
	for winner: bool in [true, false]:
		var state := CombatState.new()
		if winner:
			play_bot(state)
		else:
			idle(state, 3000)
		var snapshot: Array = [state.tick, state.player_health, state.boss_health, state.player_lane, state.records.size()]
		var events: int = 0
		for i: int in 600:
			events += state.step([1], true).size()
		check(events == 0, "no events after the end")
		check(snapshot == [state.tick, state.player_health, state.boss_health, state.player_lane, state.records.size()],
			"state is frozen after the end")


func test_restart_clears_everything() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.OPENING)
	state.step([1], true)
	state.step([-1])
	idle(state, 300)
	var first_fight: int = state.fight_id
	state.restart()
	check(state.fight_id == first_fight + 1, "new fight id")
	check(state.tick == 0 and state.phase == Phase.READY and state.phase_tick == 0, "timers cleared")
	check(state.player_health == 5 and state.boss_health == 12, "health restored")
	check(state.player_lane == 0 and state.move_lock == 0 and state.shot_cooldown == 0, "movement and weapon cleared")
	check(state.records.size() == 1 and state.current_record().opening_dodge == 0, "observations cleared")
	check(state.hits_taken == 0 and state.shots_landed == 0 and state.shots_shielded == 0, "stats cleared")
	advance_to(state, Phase.FOLLOW_UP)
	check(state.current_record().follow_up_lane == -1, "attack cycle starts again")
	check(state.player_lane == 0, "no queued step survives")


func test_same_commands_give_same_fight() -> void:
	var results: Array[Array] = []
	for run: int in 2:
		var state := CombatState.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 12345
		while not state.is_over():
			var steps: Array[int] = []
			if rng.randf() < 0.04:
				steps.append(1 if rng.randf() < 0.5 else -1)
			state.step(steps, rng.randf() < 0.06)
		results.append([state.tick, state.outcome, state.player_health, state.boss_health, state.shots_landed])
	check(results[0] == results[1], "%s vs %s" % [results[0], results[1]])


func test_key_repeat_is_ignored() -> void:
	var adapter := InputAdapter.new()
	adapter.handle(key_event(KEY_A))
	for i: int in 10:
		var repeat: InputEventKey = key_event(KEY_A)
		repeat.echo = true
		adapter.handle(repeat)
	check(adapter.take_steps() == [-1], "one physical press gives one step")
	adapter.handle(key_event(KEY_RIGHT))
	adapter.handle(key_event(KEY_SPACE))
	check(adapter.take_steps() == [1] and adapter.take_fire(), "arrows and space map")
	check(adapter.take_steps().is_empty() and not adapter.take_fire(), "commands are consumed once")


# --- the real main scene, driven by key events -------------------------------

func key_event(key: Key, pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	return event


func press(key: Key) -> void:
	root.push_input(key_event(key))
	root.push_input(key_event(key, false))


func frames(count: int) -> void:
	for i: int in count:
		await physics_frame


func open_scene() -> Node:
	var game: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await frames(3)
	return game


## Lets the audio thread release its sounds, so nothing is reported as leaked.
func close_scene(game: Node) -> void:
	(game.get_node("Sfx") as Sfx).stop_all()
	await frames(2)
	OS.delay_msec(100)
	await frames(2)
	game.queue_free()
	await frames(2)


func test_scene_pause_and_restart() -> void:
	var game: Node = await open_scene()
	var state: CombatState = game.state
	check(not game.is_fighting() and state.tick == 0, "title screen does not run the rules")
	press(KEY_ENTER)
	check(game.is_fighting(), "enter starts the fight")
	await frames(100)
	check(state.phase == Phase.OPENING, "the opening cue appears")
	press(KEY_A)
	await frames(3)
	check(state.player_lane == -1, "A dodges left through the real input path")

	press(KEY_R)
	check(state.tick > 0 and state.fight_id == 1, "R does nothing during live play")

	press(KEY_ESCAPE)
	var frozen: Array = [state.tick, state.phase, state.phase_tick, state.player_lane, state.shot_cooldown]
	press(KEY_D)
	press(KEY_SPACE)
	await frames(90)
	check(frozen == [state.tick, state.phase, state.phase_tick, state.player_lane, state.shot_cooldown],
		"paused timers stay frozen")
	press(KEY_ESCAPE)
	await frames(3)
	check(state.tick > frozen[0], "resume continues")
	check(state.player_lane == -1 and state.shots_shielded == 0, "keys pressed while paused are discarded")

	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(game.paused, "losing focus pauses")
	press(KEY_R)
	check(not game.paused and state.fight_id == 2 and state.tick == 0, "R restarts from pause")
	await close_scene(game)


func test_scene_play_to_the_end() -> void:
	var game: Node = await open_scene()
	var state: CombatState = game.state
	press(KEY_SPACE)
	await frames(2)
	check(state.shots_shielded == 0, "the key that starts the fight does not fire")

	Engine.time_scale = 1.0
	var guard: int = 0
	while not state.is_over() and guard < 4000:
		var commands: Array = bot_commands(state)
		for direction: int in commands[0]:
			press(KEY_A if direction < 0 else KEY_D)
		if commands[1]:
			press(KEY_SPACE)
		await physics_frame
		guard += 1
	check(state.outcome == Outcome.VICTORY, "keyboard bot can win in the real scene")
	await frames(HudView.RESULT_DELAY_TICKS + 5)
	check((game.get_node("Hud") as HudView).results_visible(), "results screen appears")

	press(KEY_R)
	check(state.outcome == Outcome.NONE and state.boss_health == 12, "R rematches")
	while not state.is_over() and guard < 9000:
		await physics_frame
		guard += 1
	check(state.outcome == Outcome.DEFEAT, "standing still is a defeat in the real scene")
	await close_scene(game)
