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
const HabitProfile = preload("res://src/core/habit_profile.gd")
const ProfileStore = preload("res://src/save/profile_store.gd")
const History = preload("res://src/save/history.gd")
const AdaptivePolicy = preload("res://src/core/adaptive_policy.gd")
const PatternPolicy = preload("res://src/core/pattern_policy.gd")
const ScriptedPlayers = preload("res://tests/scripted_players.gd")
const Bot = preload("res://tests/bot.gd")
const Stage = preload("res://src/core/stage.gd")
const Settings = preload("res://src/save/settings.gd")
const Bindings = preload("res://src/input/bindings.gd")
const Navigation = preload("res://src/input/navigation.gd")
const SettingsView = preload("res://src/view/settings_view.gd")

## Every save made by a test goes under here, never into the player's folder.
const TEST_SAVES := "user://test_profiles"
const REAL_SAVES := "user://profiles"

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
		test_counts_one_opening_dodge_per_exchange,
		test_only_opening_moves_are_counted,
		test_unfinished_fights_are_not_recorded,
		test_a_finished_fight_is_recorded_once,
		test_watching_off_records_nothing,
		test_save_round_trip_and_fading_counts,
		test_slots_are_separate,
		test_damaged_save_uses_the_backup,
		test_damaged_save_without_backup_is_kept,
		test_save_from_a_newer_version_is_untouched,
		test_erase_removes_history_and_backup,
		test_history_does_not_change_the_fixed_pattern,
		test_scripted_players_baseline,
		test_reference_odds,
		test_hundred_seeds_shift_with_a_habit,
		test_no_third_identical_sweep,
		test_adaptive_boss_is_frozen_at_fight_start,
		test_dodges_cannot_change_an_adaptive_boss,
		test_cold_start_and_erase_are_neutral,
		test_modes_pick_the_boss,
		test_version_1_save_is_upgraded,
		test_learning_follows_and_recovers,
		test_every_stage_is_winnable_with_either_weapon,
		test_every_pattern_leaves_a_safe_way_out,
		test_patterns_do_not_depend_on_the_player,
		test_delayed_pulse_blows_after_the_second_lane,
		test_twin_rails_leave_one_lane,
		test_lance_needs_a_full_charge,
		test_moving_cancels_the_charge,
		test_late_dodges_earn_nerve,
		test_nerve_powers_the_lance,
		test_baiting_the_learned_side,
		test_shell_closes_at_half_health,
		test_progress_unlocks_and_erases,
	]
	var real_saves: Dictionary = snapshot(REAL_SAVES)
	for test: Callable in rules:
		_test = test.get_method()
		test.call()

	var scenes: Array[Callable] = [
		test_settings_round_trip,
		test_bad_settings_files,
		test_rebinding,
		test_stick_gives_one_step_per_push,
		test_longer_warnings_never_shorten_and_stay_winnable,
		test_training_cannot_be_lost_or_won,
		test_scene_settings_menu_and_controls,
		test_scene_gamepad,
		test_scene_training,
		test_scene_pause_and_restart, test_scene_play_to_the_end,
		test_scene_records_only_finished_fights, test_scene_title_menu, test_scene_adaptive_rematch,
		test_scene_next_battle_and_lance]
	for test: Callable in scenes:
		_test = test.get_method()
		await test.call()

	_test = "test_real_saves_untouched"
	check(snapshot(REAL_SAVES) == real_saves, "the tests changed the player's saves")

	var total: int = rules.size() + scenes.size()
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
	return [Bot.dodge(state, 0), Bot.pulse(state, 0)]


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
			check(state.boss_health == state.stage.boss_health, "shield holds in phase %d" % state.phase)
	check(state.shots_shielded > 0 and state.shots_landed == 0, "shots were counted as shielded")


func test_vent_shots_respect_cooldown() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.VENT)
	while state.phase == Phase.VENT:
		state.step([], true)
	check(state.shots_landed == 3, "54 tick vent fits three shots, got %d" % state.shots_landed)
	check(state.boss_health == state.stage.boss_health - 3, "one damage per hit")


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
	check(state.records.size() == 10, "in ten exchanges of pulses, got %d" % state.records.size())


func test_idle_player_loses() -> void:
	var state := CombatState.new()
	idle(state, 3000)
	check(state.outcome == Outcome.DEFEAT and state.player_health == 0, "standing still loses")


## Fairness: a player who only reacts 15 ticks after each cue can still win clean.
func test_a_quarter_second_reaction_is_enough() -> void:
	var state := CombatState.new()
	while not state.is_over() and state.tick < 20000:
		state.step(Bot.dodge(state, 15), Bot.pulse(state, 15))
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
	check(state.player_health == 5 and state.boss_health == state.stage.boss_health, "health restored")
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


# --- observing and saving ----------------------------------------------------

## An empty folder for one test's saves.
func fresh_folder(folder_name: String) -> String:
	var folder: String = TEST_SAVES.path_join(folder_name)
	DirAccess.make_dir_recursive_absolute(folder)
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	return folder


## File name to contents, to see whether anything changed.
func snapshot(folder: String) -> Dictionary:
	var files: Dictionary = {}
	if DirAccess.dir_exists_absolute(folder):
		for file: String in DirAccess.get_files_at(folder):
			files[file] = FileAccess.get_file_as_string(folder.path_join(file))
	return files


func write_file(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func new_history(folder: String) -> History:
	return History.new(ProfileStore.new(folder))


## A profile that has seen one fight with these opening dodges.
func seen(left: int, right: int, none: int = 0) -> HabitProfile:
	var profile := HabitProfile.new()
	profile.add_fight({"left": left, "right": right, "none": none})
	return profile


func test_counts_one_opening_dodge_per_exchange() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.OPENING)
	state.step([-1])
	idle(state, state.config.move_ticks)
	state.step([1])
	idle(state, state.config.move_ticks)
	state.step([1])
	advance_to(state, Phase.VENT)
	check(HabitProfile.count_dodges(state.records) == {"left": 1, "right": 0, "none": 0},
		"got %s" % [HabitProfile.count_dodges(state.records)])
	advance_to(state, Phase.OPENING)
	check(HabitProfile.count_dodges(state.records).values() == [1, 0, 0],
		"an opening still in progress is not counted")


func test_only_opening_moves_are_counted() -> void:
	var state := CombatState.new()
	while not state.is_over():
		var steps: Array[int] = []
		if state.phase in [Phase.FOLLOW_UP, Phase.VENT] and state.phase_tick == 1:
			steps.append(1 if state.player_lane <= 0 else -1)
		state.step(steps)
	var counts: Dictionary = HabitProfile.count_dodges(state.records)
	check(counts["left"] == 0 and counts["right"] == 0, "follow-up and vent moves are ignored: %s" % [counts])
	check(counts["none"] == state.records.size(), "standing still in the opening is 'no move'")


func test_unfinished_fights_are_not_recorded() -> void:
	var history: History = new_history(fresh_folder("unfinished"))
	var state := CombatState.new()
	advance_to(state, Phase.OPENING)
	state.step([1])
	advance_to(state, Phase.VENT)
	history.record_fight(state)
	state.restart()
	history.record_fight(state)
	check(history.profile.fights == 0 and history.profile.total_right == 0, "nothing from a cancelled fight")

	play_bot(state)
	history.record_fight(state)
	check(history.profile.fights == 1, "the finished retry counts")
	check(history.profile.total_right == 0 and history.profile.total_left == state.records.size(),
		"and carries nothing from the abandoned one")


func test_a_finished_fight_is_recorded_once() -> void:
	var folder: String = fresh_folder("once")
	var history: History = new_history(folder)
	var state := CombatState.new()
	idle(state, 3000)
	history.record_fight(state)
	history.record_fight(state)
	check(history.profile.fights == 1 and history.last_recorded, "a loss counts, one time")
	check(new_history(folder).profile.fights == 1, "and is on disk")


func test_watching_off_records_nothing() -> void:
	var folder: String = fresh_folder("off")
	var history: History = new_history(folder)
	history.cycle_mode()
	history.cycle_mode()
	var before: Dictionary = snapshot(folder)
	var state := CombatState.new()
	play_bot(state)
	history.record_fight(state)
	check(history.profile.fights == 0 and not history.last_recorded, "nothing counted")
	var after: Dictionary = snapshot(folder)
	after.erase("slot_1.progress.json")
	check(after == before, "no history written")
	check(new_history(folder).unlocked == 2, "but the campaign still advances")
	check(not new_history(folder).is_watching(), "the choice is remembered")


func test_save_round_trip_and_fading_counts() -> void:
	var store := ProfileStore.new(fresh_folder("round_trip"))
	var profile: HabitProfile = seen(8, 2, 1)
	profile.add_fight({"left": 2, "right": 8, "none": 0})
	check(profile.effective_left == 6.0 and profile.effective_right == 9.0, "old counts halve")
	check(store.save_slot(1, profile) == OK, "saved")
	var loaded: Dictionary = store.load_slot(1)
	check(loaded["status"] == ProfileStore.Status.LOADED, "loads")
	check((loaded["profile"] as HabitProfile).to_dict() == profile.to_dict(), "unchanged")


func test_slots_are_separate() -> void:
	var folder: String = fresh_folder("slots")
	var history: History = new_history(folder)
	var state := CombatState.new()
	play_bot(state)
	history.record_fight(state)
	history.select_slot(2)
	check(history.profile.fights == 0, "slot 2 starts empty")
	history.select_slot(1)
	check(history.profile.fights == 1, "slot 1 kept its fight")
	history.select_slot(3)
	check(new_history(folder).slot == 3, "the chosen slot is remembered")


func test_damaged_save_uses_the_backup() -> void:
	var folder: String = fresh_folder("backup")
	var store := ProfileStore.new(folder)
	store.save_slot(1, seen(3, 0))
	store.save_slot(1, seen(5, 0))
	write_file(store.path_for(1), "{ not json")
	var history: History = new_history(folder)
	check(history.profile.total_left == 3, "the previous good save is used")
	check(history.notice.contains("Restored"), "the player is told")
	check(FileAccess.get_file_as_string(store.path_for(1) + ".damaged-1") == "{ not json", "damaged copy kept")
	check(new_history(folder).profile.total_left == 3 and new_history(folder).notice.is_empty(),
		"the slot is healthy again")


func test_damaged_save_without_backup_is_kept() -> void:
	var bad: Array[String] = [
		"",
		"[1, 2]",
		'{"version": 1, "mode": "observe", "fights": -1, "total": {}, "effective": {}}',
		JSON.stringify(seen(1, 0).to_dict()).replace("adaptive", "cheat"),
	]
	for text: String in bad:
		var folder: String = fresh_folder("damaged")
		var store := ProfileStore.new(folder)
		write_file(store.path_for(1), text)
		var result: Dictionary = store.load_slot(1)
		check(result["status"] == ProfileStore.Status.DAMAGED, "rejected: %s" % text)
		check((result["profile"] as HabitProfile).fights == 0, "starts empty")
		check(FileAccess.get_file_as_string(store.path_for(1) + ".damaged-1") == text, "old file kept")
		check(store.save_slot(1, seen(1, 0)) == OK, "the slot can be used again")


func test_save_from_a_newer_version_is_untouched() -> void:
	var folder: String = fresh_folder("newer")
	var path: String = ProfileStore.new(folder).path_for(1)
	var newer: String = '{"version": %d, "something": "new"}' % (HabitProfile.VERSION + 1)
	write_file(path, newer)
	var history: History = new_history(folder)
	check(not history.writable and history.notice.contains("newer"), "read only, and says so")
	var state := CombatState.new()
	play_bot(state)
	history.record_fight(state)
	history.cycle_mode()
	history.erase()
	check(history.store.save_slot(1, seen(1, 1)) != OK, "the store refuses too")
	check(FileAccess.get_file_as_string(path) == newer, "file is byte for byte the same")


func test_erase_removes_history_and_backup() -> void:
	var folder: String = fresh_folder("erase")
	var store := ProfileStore.new(folder)
	store.save_slot(1, seen(3, 1))
	store.save_slot(1, seen(4, 2))
	check(FileAccess.file_exists(store.backup_path_for(1)), "there is a backup to begin with")
	var history: History = new_history(folder)
	history.erase()
	check(history.profile.fights == 0 and history.profile.effective_left == 0.0, "cleared in memory")
	check(not FileAccess.file_exists(store.backup_path_for(1)), "backup removed")
	check(new_history(folder).profile.total_left == 0, "cleared on disk")


func test_history_does_not_change_the_fixed_pattern() -> void:
	var history: History = new_history(fresh_folder("fixed_pattern"))
	for fight: int in 5:
		var state: CombatState = ScriptedPlayers.play(ScriptedPlayers.Style.ALWAYS_LEFT, fight, true)
		var lanes: Array[int] = []
		for record: CombatState.ExchangeRecord in state.records:
			lanes.append(record.follow_up_lane)
		check(lanes.slice(0, 4) == [-1, 1, 0, -1], "fight %d used %s" % [fight, lanes])
		history.profile.add_fight(HabitProfile.count_dodges(state.records))


func test_scripted_players_baseline() -> void:
	var left: Dictionary = ScriptedPlayers.run_session(ScriptedPlayers.Style.ALWAYS_LEFT, 6, false)
	var profile: HabitProfile = left["profile"]
	check(left["wins"] == 6 and profile.total_right == 0 and profile.total_left == left["exchanges"],
		"always left is seen as always left")
	check(left["landed"][0] == left["used"][0] and left["used"][0] > 0, "left sweeps catch a player who stays left")
	check(left["landed"][1] == 0 and left["landed"][2] == 0, "the others miss")

	var mixed: HabitProfile = ScriptedPlayers.run_session(ScriptedPlayers.Style.ALTERNATING, 6, false)["profile"]
	check(mixed.total_left == mixed.total_right, "alternating is balanced")

	var switched: HabitProfile = ScriptedPlayers.run_session(ScriptedPlayers.Style.SWITCHING, 6, false)["profile"]
	check(switched.total_left == switched.total_right, "straight counts remember both halves")
	check(switched.effective_right > switched.effective_left * 4.0, "faded counts follow the new habit")

	for style: int in ScriptedPlayers.NAMES.size():
		var answered: Dictionary = ScriptedPlayers.run_session(style, 6, true)
		check(answered["hits"] == 0 and answered["wins"] == 6,
			"%s: every fixed-pattern hit is avoidable" % ScriptedPlayers.NAMES[style])


# --- the adaptive boss -------------------------------------------------------

## The lanes an adaptive boss commits to, with no fight around it.
func draws(policy: AdaptivePolicy, count: int) -> Array[int]:
	var lanes: Array[int] = []
	for i: int in count:
		lanes.append(policy.choose(i)["lane"])
	return lanes


func lanes_of(state: CombatState) -> Array[int]:
	var lanes: Array[int] = []
	for record: CombatState.ExchangeRecord in state.records:
		lanes.append(record.follow_up_lane)
	return lanes


func close_to(a: Vector3, b: Vector3) -> bool:
	return a.is_equal_approx(b)


## The worked numbers from the design brief.
func test_reference_odds() -> void:
	var neutral: Vector3 = PatternPolicy.weights(Vector2.ZERO, true)
	var leftish: Vector3 = PatternPolicy.weights(Vector2(8, 2), true)
	check(close_to(neutral, Vector3(0.3, 0.3, 0.4)), "neutral odds: %s" % neutral)
	check(close_to(leftish, Vector3(0.5, 0.1, 0.4)), "eight left, two right: %s" % leftish)
	check(close_to(PatternPolicy.weights(Vector2(5, 0), true), neutral), "under six dodges stays neutral")
	check(close_to(PatternPolicy.weights(Vector2(100, 0), true), Vector3(0.5, 0.1, 0.4)), "bias is capped")
	check(close_to(PatternPolicy.weights(Vector2(8, 2), false), neutral), "learning off is neutral")
	check(PatternPolicy.select_lane(neutral, 0.4, 0, 0) == 1, "0.40 picks right when neutral")
	check(PatternPolicy.select_lane(leftish, 0.4, 0, 0) == -1, "0.40 picks left once learned")
	check(PatternPolicy.select_lane(leftish, 0.4, -1, 2) == 0, "after two lefts it becomes a pulse")
	var reversed: Vector2 = PatternPolicy.finish_round(Vector2(8, 2), Vector2(2, 8))
	check(reversed == Vector2(6, 9), "old fights halve: %s" % reversed)
	var after: Vector3 = PatternPolicy.weights(reversed, true)
	check(after.y > after.x, "and the odds now favour right")


func test_hundred_seeds_shift_with_a_habit() -> void:
	var learned: int = 0
	var balanced: int = 0
	var rng := RandomNumberGenerator.new()
	for seed_number: int in 100:
		rng.seed = seed_number
		var streaks: Array[Array] = [[0, 0], [0, 0]]  # [previous, streak] per boss
		for draw: int in 20:
			var roll: float = rng.randf()
			var odds: Array[Vector3] = [
				PatternPolicy.weights(Vector2(8, 2), true), PatternPolicy.weights(Vector2(8, 2), false)]
			for boss: int in 2:
				var lane: int = PatternPolicy.select_lane(odds[boss], roll, streaks[boss][0], streaks[boss][1])
				streaks[boss] = [lane, streaks[boss][1] + 1 if lane == streaks[boss][0] else 1]
				if lane == -1:
					learned += int(boss == 0)
					balanced += int(boss == 1)
	print("      100 seeds x 20 draws: %d left sweeps learned, %d neutral" % [learned, balanced])
	check(learned > balanced + 200, "left %d learned vs %d neutral" % [learned, balanced])


func test_no_third_identical_sweep() -> void:
	var forced: int = 0
	for counts: Vector2 in [Vector2(100, 0), Vector2(0, 100)]:
		for seed_number: int in 100:
			var policy := AdaptivePolicy.new(counts, seed_number)
			var previous: Array[int] = [0, 0]
			for i: int in 30:
				var choice: Dictionary = policy.choose(i)
				var lane: int = choice["lane"]
				forced += int(choice["forced"])
				check(lane == 0 or not (previous[0] == lane and previous[1] == lane),
					"three %d sweeps with seed %d" % [lane, seed_number])
				previous = [previous[1], lane]
	check(forced > 0, "the limit was actually exercised")
	var repeat := AdaptivePolicy.new(Vector2(8, 2), 7)
	var first: Array[int] = draws(repeat, 20)
	repeat.reset()
	check(draws(repeat, 20) == first, "a seed reproduces its fight")


func test_adaptive_boss_is_frozen_at_fight_start() -> void:
	var history: History = new_history(fresh_folder("frozen"))
	history.profile.add_fight({"left": 8, "right": 2, "none": 0})
	history.seeds.seed = 1
	var policy := history.make_policy() as AdaptivePolicy
	var odds: Vector3 = policy.weights()
	history.profile.add_fight({"left": 0, "right": 40, "none": 0})
	check(policy.weights() == odds and policy.counts == Vector2(8, 2), "later history does not reach it")


## Same seed, same history, opposite dodging: the boss commits to the same lanes.
func test_dodges_cannot_change_an_adaptive_boss() -> void:
	for seed_number: int in 20:
		var runs: Array[Array] = []
		for direction: int in [-1, 1]:
			var state := CombatState.new(null, AdaptivePolicy.new(Vector2(8, 2), seed_number))
			while not state.is_over():
				var steps: Array[int] = []
				if state.phase == Phase.OPENING and state.phase_tick == 15:
					steps.append(direction)
				state.step(steps)
			runs.append(lanes_of(state))
		var shared: int = mini(runs[0].size(), runs[1].size())
		check(runs[0].slice(0, shared) == runs[1].slice(0, shared),
			"seed %d: %s vs %s" % [seed_number, runs[0], runs[1]])


func test_cold_start_and_erase_are_neutral() -> void:
	var history: History = new_history(fresh_folder("cold"))
	var neutral := Vector3(0.3, 0.3, 0.4)
	check(close_to((history.make_policy() as AdaptivePolicy).weights(), neutral), "no history, no bias")
	history.profile.add_fight({"left": 9, "right": 0, "none": 0})
	check((history.make_policy() as AdaptivePolicy).weights().x > 0.4, "a habit moves the odds")
	history.erase()
	check(close_to((history.make_policy() as AdaptivePolicy).weights(), neutral), "erasing removes it")


func test_modes_pick_the_boss() -> void:
	var history: History = new_history(fresh_folder("modes"))
	check(history.is_adaptive() and history.make_policy() is AdaptivePolicy, "new slots adapt")
	history.cycle_mode()
	check(history.profile.mode == "observe" and not history.make_policy() is AdaptivePolicy,
		"observe plays the fixed pattern")
	var state := CombatState.new(null, history.make_policy())
	play_bot(state)
	history.record_fight(state)
	check(history.profile.fights == 1, "but records")
	history.cycle_mode()
	check(history.profile.mode == "fixed" and not history.make_policy() is AdaptivePolicy, "fixed is fixed")


func test_version_1_save_is_upgraded() -> void:
	var old: String = '{"version": 1, "mode": "%s", "fights": 2, ' \
		+ '"total": {"left": 7, "right": 1, "none": 0}, "effective": {"left": 5.5, "right": 0.5}}'
	for case: Array in [["observe", "adaptive"], ["fixed", "fixed"]]:
		var folder: String = fresh_folder("upgrade")
		var store := ProfileStore.new(folder)
		var text: String = old % case[0]
		write_file(store.path_for(1), text)
		var history: History = new_history(folder)
		check(history.profile.total_left == 7 and history.profile.effective_left == 5.5, "history kept")
		check(history.profile.mode == case[1], "%s becomes %s" % case)
		check(history.notice.contains("adapt") == (case[1] == "adaptive"), "told only if behaviour changes")
		check(store.save_slot(1, history.profile) == OK, "saves")
		check(FileAccess.get_file_as_string(store.path_for(1)).contains('"version": 2'), "as version 2")
		check(FileAccess.get_file_as_string(store.backup_path_for(1)) == text, "old file kept as backup")


func test_learning_follows_and_recovers() -> void:
	var boss := ScriptedPlayers.Boss
	var habit: int = ScriptedPlayers.Style.ALWAYS_LEFT
	var learned: Dictionary = ScriptedPlayers.run_session(habit, 100, false, boss.ADAPTIVE)
	var neutral: Dictionary = ScriptedPlayers.run_session(habit, 100, false, boss.RANDOM)
	var share: Callable = func(t: Dictionary) -> float:
		return float(t["used"][0]) / (t["used"][0] + t["used"][1] + t["used"][2])
	check(share.call(learned) > share.call(neutral) + 0.1,
		"left sweeps: %.2f learned, %.2f neutral" % [share.call(learned), share.call(neutral)])

	var switched: HabitProfile = ScriptedPlayers.run_session(
		ScriptedPlayers.Style.SWITCHING, 5, true, boss.ADAPTIVE)["profile"]
	var odds: Vector3 = PatternPolicy.weights(switched.effective_counts(), true)
	check(odds.y > odds.x, "two fights after switching, the odds have turned: %s" % odds)

	for style: int in ScriptedPlayers.NAMES.size():
		var answered: Dictionary = ScriptedPlayers.run_session(style, 50, true, boss.ADAPTIVE)
		check(answered["hits"] == 0 and answered["wins"] == 50,
			"%s: a quick player is never forced to take a hit" % ScriptedPlayers.NAMES[style])


# --- the battles and the two weapons ------------------------------------------

## Fights one battle with one weapon, reacting `reaction` ticks after each cue.
func fight(stage: int, use_lance: bool, reaction: int = 15, policy: FixedPolicy = null) -> CombatState:
	var state := CombatState.new(null, policy, stage)
	while not state.is_over() and state.tick < 30000:
		var lance: bool = use_lance and Bot.lance(state, reaction)
		var fire: bool = not use_lance and Bot.pulse(state, reaction)
		state.step(Bot.dodge(state, reaction), fire, lance)
	return state


func test_every_stage_is_winnable_with_either_weapon() -> void:
	for stage: int in [1, 2, 3]:
		for use_lance: bool in [false, true]:
			var state: CombatState = fight(stage, use_lance)
			check(state.outcome == Outcome.VICTORY and state.hits_taken == 0,
				"battle %d, %s: outcome %d, %d hits" % [stage, "lance" if use_lance else "pulse",
				state.outcome, state.hits_taken])
			print("      battle %d with %s: %d exchanges, %.0f s" % [stage, "lance" if use_lance else "pulse",
				state.records.size(), state.tick / 60.0])


## A quarter-second player is never hit, whatever the boss draws.
func test_every_pattern_leaves_a_safe_way_out() -> void:
	var hits: int = 0
	var seen_kinds: Dictionary = {}
	for stage: int in [1, 2, 3]:
		for seed_number: int in 60:
			var counts: Vector2 = [Vector2(20, 0), Vector2(0, 20), Vector2.ZERO][seed_number % 3]
			var state: CombatState = fight(stage, false, 15, AdaptivePolicy.new(counts, seed_number))
			hits += state.hits_taken
			for record: CombatState.ExchangeRecord in state.records:
				seen_kinds[record.kind] = true
	check(hits == 0, "%d hits were unavoidable" % hits)
	check(seen_kinds.size() == 4, "all four kinds were played")


func test_patterns_do_not_depend_on_the_player() -> void:
	var kinds: Array[Array] = []
	for use_lance: bool in [false, true]:
		var state: CombatState = fight(3, use_lance)
		kinds.append([])
		for record: CombatState.ExchangeRecord in state.records.slice(0, 3):
			kinds.back().append([record.kind, record.follow_up_lanes])
	check(kinds[0] == kinds[1], "%s vs %s" % [kinds[0], kinds[1]])


## Steps to the start of the first follow-up of the wanted kind.
func to_follow_up(stage: int, kind: int) -> CombatState:
	var state := CombatState.new(null, null, stage)
	while not (state.phase == Phase.FOLLOW_UP and state.phase_tick == 0 and state.current_record().kind == kind) \
			and not state.is_over() and state.tick < 20000:
		state.step(Bot.dodge(state, 0))
	return state


func test_delayed_pulse_blows_after_the_second_lane() -> void:
	var state: CombatState = to_follow_up(2, Stage.Kind.DELAYED)
	var lanes: Array[int] = state.current_record().follow_up_lanes
	check(state.threatened_lanes() == ([lanes[0]] as Array[int]), "only the marked lane at first")
	var landed: Array[int] = []
	while state.phase == Phase.FOLLOW_UP:
		for event: CombatEvent in state.step():
			if event.kind == CombatEvent.Kind.STRIKE:
				landed.append(event.lane)
	check(landed == ([lanes[1], lanes[0]] as Array[int]), "second lane lands first: %s" % [landed])


func test_twin_rails_leave_one_lane() -> void:
	var state: CombatState = to_follow_up(3, Stage.Kind.TWIN)
	var lanes: Array[int] = state.threatened_lanes()
	check(lanes.size() == 2 and lanes[0] != lanes[1], "two lanes marked: %s" % [lanes])
	check(state.phase_length >= 40, "with time for two steps")


func test_lance_needs_a_full_charge() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.VENT)
	state.step([], false, true)
	idle(state, state.config.lance_charge_ticks - 2)
	check(state.boss_health == 30, "nothing until the charge is full")
	state.step()
	check(state.boss_health == 26 and not state.charging, "then four damage")

	state = CombatState.new()
	advance_to(state, Phase.OPENING)
	state.step([], false, true)
	idle(state, state.config.lance_charge_ticks)
	check(state.shots_shielded == 1 and state.boss_health == 30, "a lance into armour is wasted")


func test_moving_cancels_the_charge() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.VENT)
	state.step([], false, true)
	idle(state, 10)
	var kinds: Array[int] = []
	for event: CombatEvent in state.step([1]):
		kinds.append(event.kind)
	check(CombatEvent.Kind.CHARGE_CANCELLED in kinds and not state.charging, "a step drops the charge")
	idle(state, 30)
	check(state.boss_health == 30, "and nothing fires")


func test_late_dodges_earn_nerve() -> void:
	for late: bool in [false, true]:
		var state := CombatState.new()
		advance_to(state, Phase.OPENING)
		idle(state, state.config.opening_ticks - (6 if late else 30))
		state.step([1])
		advance_to(state, Phase.FOLLOW_UP)
		check(state.nerve == (1 if late else 0), "%s dodge gave %d" % ["late" if late else "early", state.nerve])

	var still := CombatState.new()
	advance_to(still, Phase.OPENING)
	idle(still, still.config.opening_ticks - 13)
	still.step([1])
	idle(still, still.config.move_ticks)
	still.step([-1])
	advance_to(still, Phase.VENT)
	check(still.nerve == 0 and still.hits_taken >= 1, "no Nerve for leaving and coming back")


func test_nerve_powers_the_lance() -> void:
	var state := CombatState.new()
	advance_to(state, Phase.VENT)
	state.nerve = 3
	state.step([], false, true)
	idle(state, state.config.lance_charge_ticks)
	check(state.boss_health == 20, "4 plus 3 times 2, got %d" % (30 - state.boss_health))
	check(state.nerve == 0, "spent")


func test_baiting_the_learned_side() -> void:
	for case: Array in [[1, true], [-1, false]]:
		var baited: int = 0
		var vents: Array[int] = []
		for seed_number: int in 40:
			var state := CombatState.new(null, AdaptivePolicy.new(Vector2(20, 0), seed_number))
			advance_to(state, Phase.OPENING)
			state.step([case[0]])
			advance_to(state, Phase.FOLLOW_UP)
			while state.phase == Phase.FOLLOW_UP and not state.is_over():
				state.step(Bot.dodge(state, 15))
			if state.current_record().baited:
				baited += 1
				vents.append(state.phase_length)
				check(state.current_record().follow_up_lane == -1 and state.nerve >= 1, "covered left, gave Nerve")
		check((baited > 0) == case[1], "opening %d baited %d times" % [case[0], baited])
		for length: int in vents:
			check(length == 84, "longer vent")
	var plain := CombatState.new()
	advance_to(plain, Phase.OPENING)
	plain.step([1])
	advance_to(plain, Phase.VENT)
	check(not plain.current_record().baited and plain.phase_length == 54, "the fixed pattern cannot be baited")


func test_shell_closes_at_half_health() -> void:
	var state := CombatState.new(null, null, 3)
	var closed: int = 0
	var broken: int = 0
	var lowest_while_shelled: int = 999
	while not state.is_over() and state.tick < 30000:
		for event: CombatEvent in state.step(Bot.dodge(state, 15), Bot.pulse(state, 15)):
			closed += int(event.kind == CombatEvent.Kind.SHELL_CLOSED)
			broken += int(event.kind == CombatEvent.Kind.SHELL_BROKEN)
		if state.shell_health > 0:
			lowest_while_shelled = mini(lowest_while_shelled, state.boss_health)
	check(closed == 1 and broken == 1, "closed %d, broken %d" % [closed, broken])
	check(lowest_while_shelled == 24, "the core is safe behind the shell")
	check(state.outcome == Outcome.VICTORY, "and can still be beaten")


func test_progress_unlocks_and_erases() -> void:
	var folder: String = fresh_folder("progress")
	var history: History = new_history(folder)
	check(history.unlocked == 1 and history.battle == 1, "a new slot starts at battle 1")
	history.select_battle(3)
	check(history.battle == 1, "locked battles cannot be chosen")
	history.record_fight(fight(1, false))
	check(history.unlocked == 2, "winning opens the next")
	var lost := CombatState.new(null, null, 2)
	idle(lost, 4000)
	history.record_fight(lost)
	check(history.unlocked == 2, "losing does not")
	history = new_history(folder)
	check(history.unlocked == 2 and history.battle == 2, "progress is saved")
	history.erase()
	check(new_history(folder).unlocked == 1, "erasing the slot clears it")


# --- settings, controls and training -----------------------------------------

func pad_event(button: JoyButton, pressed: bool = true) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func pad(button: JoyButton) -> void:
	root.push_input(pad_event(button))
	root.push_input(pad_event(button, false))


func tilt(value: float, axis: JoyAxis = JOY_AXIS_LEFT_X) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func test_settings_round_trip() -> void:
	var path: String = fresh_folder("settings").path_join("settings.json")
	var settings := Settings.new(path)
	settings.load_file()
	check(settings.master == 10 and settings.warning == 0 and settings.writable, "a new player gets defaults")
	settings.master = 4
	settings.music = 0
	settings.effects = 7
	settings.muted = true
	settings.music_on = false
	settings.reduced_motion = true
	settings.warning = 2
	settings.keys = {"lance": [KEY_L]}
	settings.buttons = {"fire": [JOY_BUTTON_B]}
	check(settings.save_file() == OK, "saved")
	var again := Settings.new(path)
	again.load_file()
	check(again.master == 4 and again.music == 0 and again.effects == 7, "volumes come back")
	check(again.muted and not again.music_on and again.reduced_motion, "toggles come back")
	check(again.warning_scale() == 1.5, "warning time comes back")
	check(Bindings.keys_of(again, &"lance") == ([KEY_L] as Array[int]), "a changed key comes back")
	check(Bindings.buttons_of(again, &"fire") == ([JOY_BUTTON_B] as Array[int]), "and a changed button")
	check(Bindings.keys_of(again, &"fire") == ([KEY_SPACE] as Array[int]), "untouched controls stay default")


func test_bad_settings_files() -> void:
	var folder: String = fresh_folder("settings_bad")
	var path: String = folder.path_join("settings.json")
	write_file(path, "{ not json")
	var settings := Settings.new(path)
	settings.load_file()
	check(settings.master == 10 and FileAccess.file_exists(path + ".damaged"), "a damaged file is set aside")
	write_file(path, '{"version": 1, "master": 99, "warning": -3, "music": "loud", "keys": {"fire": ["x"]}}')
	settings.load_file()
	check(settings.master == 10 and settings.warning == 0 and settings.music == 10, "values are clamped")
	check(Bindings.keys_of(settings, &"fire") == ([KEY_SPACE] as Array[int]), "a bad binding is ignored")
	var newer: String = '{"version": 9, "master": 2}'
	write_file(path, newer)
	settings.load_file()
	check(not settings.writable and settings.save_file() != OK, "a newer file is not written")
	check(FileAccess.get_file_as_string(path) == newer, "and stays as it was")
	write_file(path, '{"version": 1, "keys": {"fire": [%d], "lance": [%d]}}' % [KEY_J, KEY_J])
	settings.load_file()
	Bindings.apply(settings)
	check(Bindings.keys_of(settings, &"lance") == Bindings.default_keys(&"lance"),
		"a saved set that uses one key twice falls back to defaults")


func test_rebinding() -> void:
	var settings := Settings.new(fresh_folder("rebind").path_join("settings.json"))
	Bindings.apply(settings)
	check(Bindings.rebind(settings, &"lance", key_event(KEY_J)).is_empty(), "lance moves to J")
	check(key_event(KEY_J).is_action_pressed(&"lance"), "J now charges")
	check(not key_event(KEY_W).is_action_pressed(&"lance"), "W no longer does")
	check(Bindings.rebind(settings, &"fire", key_event(KEY_J)).is_empty(), "giving J to pulse swaps them")
	check(key_event(KEY_J).is_action_pressed(&"fire"), "J pulses")
	check(key_event(KEY_SPACE).is_action_pressed(&"lance"), "and Space charges")
	for key: Key in [KEY_ESCAPE, KEY_ENTER, KEY_T, KEY_1, KEY_TAB]:
		check(not Bindings.rebind(settings, &"fire", key_event(key)).is_empty(), "menu keys are refused")
	check(key_event(KEY_J).is_action_pressed(&"fire"), "a refused press changes nothing")
	check(not Bindings.rebind(settings, &"fire", pad_event(JOY_BUTTON_START)).is_empty(), "Start is refused")
	check(Bindings.rebind(settings, &"fire", pad_event(JOY_BUTTON_X)).is_empty(), "pad buttons swap too")
	check(pad_event(JOY_BUTTON_X).is_action_pressed(&"fire"), "X pulses")
	check(pad_event(JOY_BUTTON_A).is_action_pressed(&"lance"), "A charges")
	check(Bindings.label(settings, &"fire", false) == "J" and Bindings.label(settings, &"fire", true) == "X",
		"prompts name the bound controls")
	settings.reset_to_defaults()
	Bindings.apply(settings)
	check(key_event(KEY_W).is_action_pressed(&"lance") and key_event(KEY_UP).is_action_pressed(&"lance"),
		"defaults restore both keys")
	check(pad_event(JOY_BUTTON_A).is_action_pressed(&"fire"), "and the buttons")


func test_stick_gives_one_step_per_push() -> void:
	var navigation := Navigation.new()
	check(navigation.stick(tilt(0.3)) == Vector2i.ZERO, "a light touch does nothing")
	check(navigation.stick(tilt(0.9)) == Vector2i.RIGHT, "a push is one step")
	check(navigation.stick(tilt(1.0)) == Vector2i.ZERO, "holding does not repeat")
	check(navigation.stick(tilt(0.5)) == Vector2i.ZERO and navigation.stick(tilt(0.8)) == Vector2i.ZERO,
		"wobbling near the edge does not repeat")
	navigation.stick(tilt(0.1))
	check(navigation.stick(tilt(-0.9)) == Vector2i.LEFT, "after centring it steps again")
	check(navigation.stick(tilt(0.9, JOY_AXIS_LEFT_Y)) == Vector2i.DOWN, "down is down")


func test_longer_warnings_never_shorten_and_stay_winnable() -> void:
	for number: int in range(1, Stage.COUNT + 1):
		for scale: float in [0.5, 1.0, 1.25, 1.5, 2.0]:
			var config := CombatConfig.new()
			config.warning_scale = scale
			var state := CombatState.new(config, FixedPolicy.new(), number)
			advance_to(state, Phase.OPENING)
			check(state.phase_length == roundi(config.opening_ticks * maxf(scale, 1.0)),
				"the opening warning follows the setting at %s" % scale)
			var guard: int = 0
			while not state.is_over() and guard < 30000:
				var commands: Array = bot_commands(state)
				state.step(commands[0], commands[1])
				guard += 1
			check(state.outcome == Outcome.VICTORY and state.hits_taken == 0,
				"battle %d can be won untouched at %s" % [number, scale])


func test_training_cannot_be_lost_or_won() -> void:
	for kind: int in Stage.Kind.size():
		var state := CombatState.new(null, FixedPolicy.new(), 3)
		state.practice = true
		state.practice_kind = kind as Stage.Kind
		state.restart()
		var guard: int = 0
		while guard < 6000:
			state.step([], true)
			guard += 1
		check(not state.is_over() and state.player_health == 5, "standing still never loses")
		check(state.hits_taken > 0, "but the hits are counted")
		check(state.records.all(func(record: CombatState.ExchangeRecord) -> bool: return record.kind == kind),
			"every exchange is the chosen attack")
		check(state.shell_health == 0 and state.boss_health > 0 and state.shots_landed > 48,
			"the sentry takes hits, refills and keeps no shell")
	var normal := CombatState.new(null, FixedPolicy.new(), 3)
	check(normal.current_record().kind == Stage.Kind.SWEEP, "a real fight keeps its own order")


func test_scene_settings_menu_and_controls() -> void:
	var folder: String = fresh_folder("scene_settings")
	var game: Node = await open_scene(folder)
	var state: CombatState = game.state
	var view: SettingsView = game.settings_view
	var sfx := game.get_node("Sfx") as Sfx

	press(KEY_TAB)
	check(view.visible, "Tab opens settings from the title")
	press(KEY_LEFT)
	press(KEY_LEFT)
	check(game.settings.master == 8 and is_equal_approx(sfx.effects_gain, 0.8), "left lowers the volume")
	press(KEY_DOWN)
	for i: int in 12:
		press(KEY_LEFT)
	check(game.settings.music == 0 and sfx.music_gain == 0.0, "music can be silenced on its own")
	check(sfx.effects_gain > 0.0, "without silencing effects")
	press(KEY_DOWN)
	press(KEY_DOWN)
	press(KEY_RIGHT)
	check(game.settings.warning == 1, "warning time goes up")
	for i: int in 5:
		press(KEY_DOWN)
	check(view.selected == SettingsView.Row.LANCE, "down reaches the Lance row")
	press(KEY_ENTER)
	press(KEY_R)
	check(view.capturing and not view.message.is_empty(), "a menu key is refused with a reason")
	press(KEY_L)
	check(not view.capturing, "L is taken")
	press(KEY_ENTER)
	press(KEY_ESCAPE)
	check(view.visible and not view.capturing, "Esc cancels a capture without leaving")
	press(KEY_ESCAPE)
	check(not view.visible and not game.is_fighting(), "Esc leaves the menu")

	press(KEY_ENTER)
	check(state.config.warning_scale == 1.25, "the fight uses the longer warnings")
	await frames(100)
	press(KEY_W)
	await frames(2)
	check(not state.charging, "the old key no longer charges")
	press(KEY_L)
	await frames(2)
	check(state.charging, "the new key does")

	press(KEY_TAB)
	check(not view.visible, "settings do not open in the middle of live play")
	press(KEY_ESCAPE)
	var frozen: int = state.tick
	press(KEY_TAB)
	check(view.visible, "they open from pause")
	press(KEY_R)
	await frames(10)
	press(KEY_ESCAPE)
	check(not view.visible and game.paused and state.tick == frozen, "closing returns to the pause screen")
	await close_scene(game)

	game = await open_scene(folder)
	check(game.settings.master == 8 and game.settings.warning == 1, "settings survive a restart")
	check(key_event(KEY_L).is_action_pressed(&"lance"), "so do controls")
	press(KEY_M)
	press(KEY_V)
	await close_scene(game)
	game = await open_scene(folder)
	check((game.get_node("Sfx") as Sfx).muted and game.reduced_motion, "M and V are remembered")
	press(KEY_TAB)
	for i: int in SettingsView.Row.DEFAULTS:
		press(KEY_DOWN)
	press(KEY_ENTER)
	check(game.settings.master == 10 and not game.reduced_motion, "reset restores settings")
	check(key_event(KEY_W).is_action_pressed(&"lance"), "and controls")
	await close_scene(game)


func test_scene_gamepad() -> void:
	var game: Node = await open_scene()
	var state: CombatState = game.state
	var view: SettingsView = game.settings_view

	pad(JOY_BUTTON_BACK)
	check(view.visible, "Back opens settings")
	pad(JOY_BUTTON_DPAD_LEFT)
	check(game.settings.master == 9, "D-pad changes a value")
	root.push_input(tilt(1.0, JOY_AXIS_LEFT_Y))
	root.push_input(tilt(0.0, JOY_AXIS_LEFT_Y))
	check(view.selected == 1, "the stick moves through the menu")
	pad(JOY_BUTTON_B)
	check(not view.visible, "B leaves")

	pad(JOY_BUTTON_A)
	check(game.is_fighting(), "A starts a fight")
	await frames(100)
	check(state.shots_shielded == 0, "the press that starts does not fire")
	root.push_input(tilt(-1.0))
	root.push_input(tilt(-0.95))
	await frames(12)
	check(state.player_lane == -1, "the stick dodges one lane")
	root.push_input(tilt(0.0))
	pad(JOY_BUTTON_DPAD_RIGHT)
	await frames(12)
	check(state.player_lane == 0, "so does the D-pad")
	pad(JOY_BUTTON_X)
	await frames(2)
	check(state.charging, "X charges the Lance")
	check((game.get_node("Hud") as HudView).gamepad, "prompts switch to pad names")
	press(KEY_ESCAPE)
	pad(JOY_BUTTON_START)
	check(not game.paused and (game.get_node("Hud") as HudView).gamepad, "Start resumes a keyboard pause")
	pad(JOY_BUTTON_START)
	check(game.paused, "Start pauses")
	pad(JOY_BUTTON_Y)
	check(not game.paused and state.tick == 0, "Y restarts from pause")
	pad(JOY_BUTTON_START)
	pad(JOY_BUTTON_X)
	check(not game.is_fighting(), "X returns to the title")
	press(KEY_A)
	check(not (game.get_node("Hud") as HudView).gamepad, "a key switches prompts back")
	await close_scene(game)


func test_scene_training() -> void:
	var folder: String = fresh_folder("scene_training")
	var game: Node = await open_scene(folder)
	var state: CombatState = game.state
	var history: History = game.history

	press(KEY_P)
	check(game.is_fighting() and state.practice, "P starts training")
	press(KEY_3)
	check(state.practice_kind == Stage.Kind.DELAYED, "3 picks the delayed pulse")
	await frames(400)
	check(state.current_record().kind == Stage.Kind.DELAYED and not state.is_over(), "it is what arrives")
	check(history.slot == 1, "number keys do not change the save slot here")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(state.practice_kind == Stage.Kind.TWIN, "RB steps to the next attack")
	press(KEY_ESCAPE)
	press(KEY_R)
	check(state.practice and state.tick == 0, "restart stays in training")
	press(KEY_ESCAPE)
	press(KEY_T)
	check(not game.is_fighting() and not state.practice, "T leaves training")
	check(history.profile.fights == 0 and snapshot(folder).is_empty(), "training records nothing")
	press(KEY_ENTER)
	check(not state.practice and state.stage.number == 1, "the next fight is a real one")
	await close_scene(game)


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


func open_scene(folder: String = "") -> Node:
	var game: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	game.save_folder = folder if not folder.is_empty() else fresh_folder("scene")
	root.add_child(game)
	await frames(3)
	return game


## Lets the audio thread release its sounds, so nothing is reported as leaked.
func close_scene(game: Node) -> void:
	(game.get_node("Sfx") as Sfx).stop_all()
	(game.get_node("Sfx") as Sfx).stop_music()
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
	var first_fight: int = state.fight_id
	await frames(100)
	check(state.phase == Phase.OPENING, "the opening cue appears")
	press(KEY_A)
	await frames(3)
	check(state.player_lane == -1, "A dodges left through the real input path")

	press(KEY_R)
	check(state.tick > 0 and state.fight_id == first_fight, "R does nothing during live play")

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
	check(not game.paused and state.fight_id == first_fight + 1 and state.tick == 0, "R restarts from pause")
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
	await frames(HudView.VICTORY_DELAY_TICKS + 30)
	check((game.get_node("Hud") as HudView).results_visible(), "results screen appears")

	press(KEY_R)
	check(state.outcome == Outcome.NONE and state.boss_health == 30, "R rematches")
	while not state.is_over() and guard < 9000:
		await physics_frame
		guard += 1
	check(state.outcome == Outcome.DEFEAT, "standing still is a defeat in the real scene")
	await close_scene(game)


func test_scene_records_only_finished_fights() -> void:
	var folder: String = fresh_folder("scene_records")
	var game: Node = await open_scene(folder)
	var state: CombatState = game.state
	var history: History = game.history

	press(KEY_ENTER)
	await frames(100)
	press(KEY_A)
	await frames(60)
	press(KEY_ESCAPE)
	press(KEY_R)
	check(history.profile.fights == 0, "restarting records nothing")
	await frames(100)
	press(KEY_ESCAPE)
	press(KEY_T)
	check(not game.is_fighting() and state.tick == 0, "T returns to the title")
	check(history.profile.fights == 0 and snapshot(folder).is_empty(), "leaving records nothing")

	press(KEY_ENTER)
	var guard: int = 0
	while not state.is_over() and guard < 4000:
		await physics_frame
		guard += 1
	await frames(HudView.VICTORY_DELAY_TICKS + 60)
	check(history.profile.fights == 1 and history.last_recorded, "one finished fight, one record")
	check(history.profile.total_none == state.records.size(), "its openings were all 'no move'")
	press(KEY_T)
	check(history.profile.fights == 1, "leaving the results screen does not record again")
	await close_scene(game)


func test_scene_title_menu() -> void:
	var folder: String = fresh_folder("scene_menu")
	ProfileStore.new(folder).save_slot(1, seen(3, 1))
	var game: Node = await open_scene(folder)
	var history: History = game.history
	check(history.slot == 1 and history.profile.total_left == 3, "slot 1 is loaded at start")

	press(KEY_2)
	check(history.slot == 2 and history.profile.fights == 0, "2 picks slot 2")
	press(KEY_1)
	press(KEY_O)
	check(history.profile.mode == "observe" and history.is_watching(), "O: adaptive to observe")
	press(KEY_O)
	check(history.profile.mode == "fixed" and not history.is_watching(), "then fixed")
	press(KEY_O)
	check(history.is_adaptive(), "and back to adaptive")

	press(KEY_BACKSPACE)
	press(KEY_2)
	press(KEY_1)
	press(KEY_BACKSPACE)
	check(history.profile.total_left == 3, "another key withdraws the erase request")
	await frames(HudView.ERASE_CONFIRM_TICKS + 5)
	press(KEY_BACKSPACE)
	check(history.profile.total_left == 3, "so does waiting")
	press(KEY_BACKSPACE)
	check(history.profile.fights == 0 and history.profile.total_left == 0, "twice erases")
	check(not game.is_fighting(), "none of this starts a fight")
	check(history.notice.contains("erased"), "erasing is confirmed on screen")
	press(KEY_ENTER)
	check(history.notice.is_empty(), "the message does not follow you into the fight")
	await close_scene(game)


func test_scene_adaptive_rematch() -> void:
	var folder: String = fresh_folder("scene_adaptive")
	ProfileStore.new(folder).save_slot(1, seen(8, 2))
	var game: Node = await open_scene(folder)
	var state: CombatState = game.state
	var history: History = game.history
	history.seeds.seed = 5

	press(KEY_ENTER)
	var policy := state.policy as AdaptivePolicy
	check(policy != null and policy.counts == Vector2(8, 2), "the fight uses the saved history")
	check(state.current_record().follow_up_reason.contains("left 50%"), "first attack drawn from it")

	var guard: int = 0
	while not state.is_over() and guard < 4000:
		var commands: Array = bot_commands(state)
		for direction: int in commands[0]:
			press(KEY_A if direction < 0 else KEY_D)
		if commands[1]:
			press(KEY_SPACE)
		await physics_frame
		guard += 1
	await frames(HudView.VICTORY_DELAY_TICKS + 30)
	check(history.profile.fights == 2, "the fight was added")

	press(KEY_R)
	var rematch := state.policy as AdaptivePolicy
	check(rematch != policy and rematch.counts == history.profile.effective_counts(),
		"the rematch learns from the fight just finished")
	check(rematch.seed_value != policy.seed_value, "with new draws")

	press(KEY_ESCAPE)
	press(KEY_T)
	press(KEY_O)
	press(KEY_ENTER)
	check(not state.policy is AdaptivePolicy, "observe mode plays the fixed pattern")
	check(state.current_record().follow_up_lane == -1, "starting on the left")
	await close_scene(game)


func test_scene_next_battle_and_lance() -> void:
	var folder: String = fresh_folder("scene_campaign")
	var game: Node = await open_scene(folder)
	var state: CombatState = game.state
	var history: History = game.history

	# The whole fight runs with reduced motion, and the settings keys are used.
	press(KEY_V)
	press(KEY_B)
	press(KEY_M)
	check(game.reduced_motion and not (game.get_node("Sfx") as Sfx).music_on, "V and B take effect")
	press(KEY_D)
	check(history.battle == 1, "battle 2 is locked at first")
	press(KEY_ENTER)
	var guard: int = 0
	while not state.is_over() and guard < 8000:
		for direction: int in Bot.dodge(state, 0):
			press(KEY_A if direction < 0 else KEY_D)
		if Bot.lance(state, 0):
			press(KEY_W)
		await physics_frame
		guard += 1
	check(state.outcome == Outcome.VICTORY and state.lances_landed >= 3,
		"W fires the Lance: %d landed" % state.lances_landed)
	await frames(HudView.VICTORY_DELAY_TICKS + 30)
	press(KEY_ENTER)
	check(state.stage.number == 2 and state.outcome == Outcome.NONE and state.boss_health == 40,
		"Enter goes on to the second battle")
	press(KEY_ESCAPE)
	press(KEY_T)
	press(KEY_A)
	check(history.battle == 1 and state.stage.number == 1, "A chooses the first battle again")
	press(KEY_D)
	check(history.battle == 2 and state.stage.number == 2, "D goes back to the second")
	await close_scene(game)
