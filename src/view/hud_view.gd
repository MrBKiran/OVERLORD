extends Node2D
## Health bars, call-outs, the sentry's read on you and the title, pause and
## result screens. Not affected by screen shake.

const Look = preload("res://src/view/look.gd")
const Art = preload("res://src/view/art.gd")
const BossView = preload("res://src/view/boss_view.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const Stage = preload("res://src/core/stage.gd")
const Strike = preload("res://src/core/strike.gd")
const History = preload("res://src/save/history.gd")
const AdaptivePolicy = preload("res://src/core/adaptive_policy.gd")
const PatternPolicy = preload("res://src/core/pattern_policy.gd")
const Settings = preload("res://src/save/settings.gd")
const Bindings = preload("res://src/input/bindings.gd")

enum Screen { TITLE, FIGHT }

const RESULT_DELAY_TICKS := 80
const VICTORY_DELAY_TICKS := 200  ## Longer after a win, to watch it come apart.
const ERASE_CONFIRM_TICKS := 240

const LANE_NAMES: Array[String] = ["LEFT", "CENTRE", "RIGHT"]

var state: CombatState
var history: History
var erase_armed_ticks: int = 0
var screen: Screen = Screen.TITLE
var paused: bool = false
var settings: Settings
var gamepad: bool = false     ## The last press came from a gamepad.
var reduced_motion: bool = false

var _time: int = 0
var _over_ticks: int = 0
var _boss_ghost: float = 30.0


func reset() -> void:
	_over_ticks = 0
	erase_armed_ticks = 0
	_boss_ghost = state.stage.boss_health
	queue_redraw()


func advance() -> void:
	_time += 1
	erase_armed_ticks = maxi(erase_armed_ticks - 1, 0)
	if state.is_over():
		_over_ticks += 1
	_boss_ghost = move_toward(_boss_ghost, state.boss_health, 0.12)
	queue_redraw()


func results_visible() -> bool:
	var delay: int = VICTORY_DELAY_TICKS if state.outcome == CombatState.Outcome.VICTORY else RESULT_DELAY_TICKS
	return state.is_over() and _over_ticks >= delay


func _key(action: StringName) -> String:
	return Bindings.label(settings, action, gamepad)


func _pulse(speed: float = 0.08) -> float:
	return 1.0 if reduced_motion else 0.72 + 0.28 * sin(_time * speed)


func _draw() -> void:
	if screen == Screen.TITLE:
		_draw_title()
		return
	if results_visible():
		_draw_results()
		return
	_draw_boss_bar()
	_draw_battle_panel()
	_draw_mind_panel()
	_draw_player_panel()
	_draw_weapon_panel()
	_draw_callout()
	if paused:
		_draw_pause()


# --- during a fight ----------------------------------------------------------

func _draw_boss_bar() -> void:
	var bar := Rect2(360, 28, 560, 14)
	Look.text(self, Vector2(640, 21), state.stage.name, 18, Look.PALE, Look.FONT_TITLE)
	draw_rect(bar.grow(3), Color(0.02, 0.03, 0.06, 0.92))
	var full: float = state.stage.boss_health
	var lost := Rect2(bar.position, Vector2(bar.size.x * _boss_ghost / full, bar.size.y))
	draw_rect(lost, Color(Look.PALE, 0.85))
	var left := Rect2(bar.position, Vector2(bar.size.x * state.boss_health / full, bar.size.y))
	draw_rect(left, Look.AMBER)
	draw_rect(Rect2(left.position, Vector2(left.size.x, 5)), Color(1, 0.9, 0.6, 0.8))
	for i: int in range(1, state.stage.boss_health / 4):
		var x: float = bar.position.x + bar.size.x * i * 4.0 / full
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.55), 2.0)
	draw_rect(bar.grow(3), Look.STEEL_EDGE, false, 1.5)
	if state.stage.shell_health > 0 and not state.shell_used:
		var half: float = bar.position.x + bar.size.x * 0.5
		draw_line(Vector2(half, bar.position.y - 7), Vector2(half, bar.end.y + 7), Look.VIOLET, 3.0)
	if state.shell_health > 0:
		var shell := Rect2(360, 46, 560.0 * state.shell_health / state.stage.shell_health, 7)
		draw_rect(shell, Look.VIOLET)

	var y: float = 74.0 if state.shell_health > 0 else 65.0
	if not state.is_over():
		# A backing keeps the word readable over the sentry.
		draw_rect(Rect2(530, y - 17, 220, 22), Color(0.02, 0.03, 0.06, 0.72))
	if state.is_core_exposed():
		var word: String = "BREAK THE SHELL" if state.shell_health > 0 else "CORE EXPOSED"
		Look.text(self, Vector2(640, y), word, 22, Look.CYAN, Look.FONT_BOLD)
		var time_left: float = 1.0 - state.phase_progress()
		draw_rect(Rect2(640 - 100 * time_left, y + 6, 200 * time_left, 4), Look.CYAN)
	elif not state.is_over():
		Look.text(self, Vector2(640, y), "ARMOUR SEALED", 17, Look.TEXT_DIM)


func _draw_battle_panel() -> void:
	Look.panel(self, Rect2(16, 14, 232, 78), Look.AMBER)
	if state.practice:
		Look.text(self, Vector2(30, 40), "TRAINING", 22, Look.GOLD, Look.FONT_BOLD, 0.0)
		Look.text(self, Vector2(30, 62), "Exchange %d  ·  hit %d times" % [state.records.size(), state.hits_taken],
			18, Look.TEXT_DIM, Look.FONT, 0.0)
		Look.text(self, Vector2(30, 82), "Nothing is recorded", 15, Look.TEXT_DIM, Look.FONT, 0.0)
		return
	Look.text(self, Vector2(30, 40), "BATTLE %d / %d" % [state.stage.number, Stage.COUNT], 22, Look.PALE,
		Look.FONT_BOLD, 0.0)
	Look.text(self, Vector2(30, 62), "Exchange %d" % state.records.size(), 18, Look.TEXT_DIM, Look.FONT, 0.0)
	Look.text(self, Vector2(30, 82), "Slot %d  ·  %s" % [history.slot,
		"recording" if history.is_watching() else "not recording"], 15, Look.TEXT_DIM, Look.FONT, 0.0)


## What the sentry believes about you, from earlier fights only. It never shows
## which attack is already committed.
func _draw_mind_panel() -> void:
	if state.practice:
		_draw_drill_panel()
		return
	var policy := state.policy as AdaptivePolicy
	var box := Rect2(1004, 14, 260, 112)
	Look.panel(self, box, Look.GOLD if policy != null else Look.STEEL_EDGE)
	if policy == null:
		Look.text(self, Vector2(1134, 44), "FIXED PATTERN", 20, Look.PALE, Look.FONT_BOLD)
		Look.text(self, Vector2(1134, 70), "left · right · centre", 18, Look.TEXT_DIM)
		Look.text(self, Vector2(1134, 96), "It is not learning.", 15, Look.TEXT_DIM)
		return
	Look.text(self, Vector2(1134, 38), "SENTRY'S READ ON YOU", 17, Look.GOLD, Look.FONT_BOLD)
	var odds: Vector3 = policy.weights()
	var values: Array[float] = [odds.x, odds.z, odds.y]
	var expects: int = policy.expects()
	for i: int in 3:
		var x: float = 1052.0 + i * 82.0
		var height: float = 40.0 * values[i] / 0.5
		var favoured: bool = i - 1 == expects and expects != 0
		draw_rect(Rect2(x - 24, 92 - height, 48, height), Color(Look.GOLD if favoured else Look.STEEL_EDGE, 0.85))
		draw_line(Vector2(x - 28, 93), Vector2(x + 28, 93), Look.STEEL_EDGE, 1.5)
		Look.text(self, Vector2(x, 89 - height), "%d%%" % roundi(values[i] * 100.0), 14, Look.PALE)
		Look.text(self, Vector2(x, 108), LANE_NAMES[i], 13, Look.GOLD if favoured else Look.TEXT_DIM)
	var line: String = "No habit seen yet."
	if expects != 0:
		line = "Open %s to bait it." % ("RIGHT" if expects < 0 else "LEFT")
	Look.text(self, Vector2(1134, 122), line, 15, Look.GOLD if expects != 0 else Look.TEXT_DIM, Look.FONT_BOLD)


## Which attack training will send, and how to change it.
func _draw_drill_panel() -> void:
	Look.panel(self, Rect2(1004, 14, 260, 136), Look.GOLD)
	Look.text(self, Vector2(1134, 38), "LB / RB  change attack" if gamepad else "1 - 4  change attack",
		15, Look.TEXT_DIM, Look.FONT_BOLD)
	for kind: int in Stage.Kind.size():
		var chosen: bool = kind == state.practice_kind
		var line: String = "%d   %s" % [kind + 1, Stage.KIND_NAMES[kind]]
		Look.text(self, Vector2(1040, 62 + kind * 22), line, 18 if chosen else 16,
			Look.GOLD if chosen else Look.TEXT_DIM, Look.FONT_BOLD if chosen else Look.FONT, 0.0)


## The two bottom panels sit below the runner's feet and outside the lanes.
func _draw_player_panel() -> void:
	Look.panel(self, Rect2(12, 664, 262, 46), Look.CYAN, 0.86, 8.0)
	Look.text(self, Vector2(24, 694), "HULL", 19, Look.PALE, Look.FONT_BOLD, 0.0)
	for i: int in state.config.player_max_health:
		var x: float = 80.0 + i * 37.0
		var pip := PackedVector2Array([
			Vector2(x + 8, 677), Vector2(x + 33, 677), Vector2(x + 25, 698), Vector2(x, 698)])
		if i < state.player_health:
			var color: Color = Look.CYAN
			if state.player_health <= 2:
				color = Color(Look.DANGER, _pulse(0.2))
			draw_colored_polygon(pip, color)
		Look.outline(self, pip, Look.STEEL_EDGE, 1.5)


func _draw_weapon_panel() -> void:
	Look.panel(self, Rect2(1036, 662, 232, 52), Look.GOLD if state.nerve > 0 else Look.CYAN, 0.86, 8.0)
	Look.text(self, Vector2(1048, 683), "%s  Pulse" % _key(&"fire"), 17, Look.PALE, Look.FONT_BOLD, 0.0)
	var ready: float = 1.0 - float(state.shot_cooldown) / state.config.shot_cooldown_ticks
	draw_rect(Rect2(1178, 673, 78, 8), Look.STEEL_DARK)
	draw_rect(Rect2(1178, 673, 78 * ready, 8), Look.CYAN if state.shot_cooldown == 0 else Look.STEEL_EDGE)

	Look.text(self, Vector2(1048, 706), "%s  Lance %d" % [_key(&"lance"), state.lance_damage()], 17, Look.GOLD, Look.FONT_BOLD, 0.0)
	draw_rect(Rect2(1178, 696, 78, 8), Look.STEEL_DARK)
	draw_rect(Rect2(1178, 696, 78 * state.charge_progress(), 8), Look.GOLD)


## One line that says what is about to happen and what to do about it.
func _draw_callout() -> void:
	if state.is_over() or paused:
		return
	var title: String = ""
	var detail: String = ""
	var color: Color = Look.AMBER
	match state.phase:
		CombatState.Phase.READY:
			title = "READY"
			detail = "Floor safe. You reset to centre."
			color = Look.PALE
		CombatState.Phase.OPENING:
			title = "CENTRE STRIKE"
			detail = "Leave the centre lane"
		CombatState.Phase.FOLLOW_UP:
			var words: Array = _follow_up_words()
			title = words[0]
			detail = words[1]
			color = words[2]
		CombatState.Phase.VENT:
			title = "STRIKE BACK"
			detail = "%s quick pulse   ·   %s charge the Lance" % [_key(&"fire"), _key(&"lance")]
			color = Look.CYAN
	var width: float = maxf(Look.text_width(title, 30, Look.FONT_BOLD), Look.text_width(detail, 18)) + 56.0
	Look.panel(self, Rect2(640 - width * 0.5, 328, width, 62), color, 0.8)
	Look.text(self, Vector2(640, 360), title, 30, color, Look.FONT_BOLD)
	Look.text(self, Vector2(640, 382), detail, 18, Look.PALE)


## Returns [title, detail, colour] for the warning on the floor now.
func _follow_up_words() -> Array:
	var record: CombatState.ExchangeRecord = state.current_record()
	var lanes: Array[int] = record.follow_up_lanes
	var first: String = LANE_NAMES[lanes[0] + 1]
	match record.kind:
		Stage.Kind.DOUBLE:
			if state.phase_tick < state.strikes[0].at_tick:
				return ["DOUBLE SWEEP: %s" % first, "A second one follows", Look.AMBER]
			return ["NOW %s" % LANE_NAMES[lanes[1] + 1], "Get out of that lane", Look.AMBER]
		Stage.Kind.DELAYED:
			if state.phase_tick < state.strikes[1].from_tick:
				return ["DELAYED PULSE: %s" % first, "It blows late. Remember it.", Look.VIOLET]
			if state.phase_tick < state.strikes[1].at_tick:
				return ["QUICK SWEEP: %s" % LANE_NAMES[lanes[1] + 1], "Dodge it, and mind the clock", Look.AMBER]
			return ["STILL ARMED: %s" % first, "Stay out until the clock ends", Look.VIOLET]
		Stage.Kind.TWIN:
			for lane: int in [-1, 0, 1]:
				if not state.strikes[0].lanes.has(lane):
					return ["TWIN RAILS", "Only the %s lane is safe" % LANE_NAMES[lane + 1], Look.AMBER]
	if lanes[0] == 0:
		return ["CENTRE PULSE", "Stay out of the centre lane", Look.AMBER]
	return ["%s SWEEP" % first, "Get out of the %s lane" % first.to_lower(), Look.AMBER]


# --- title -------------------------------------------------------------------

func _draw_title() -> void:
	var battle: int = history.battle
	draw_texture_rect(Art.background(battle), Art.BACKDROP, false)
	draw_rect(Rect2(Vector2.ZERO, Look.SIZE), Color(0.01, 0.015, 0.035, 0.35))

	# The sentry of the chosen battle, waiting.
	var hover: float = 0.0 if reduced_motion else sin(_time * 0.035) * 5.0
	var zoom: float = 1.18
	draw_set_transform(Vector2(640, 300 + hover) - Vector2(640, 185) * zoom, 0.0, Vector2(zoom, zoom))
	var parts: Dictionary = Art.parts("sentry%d" % battle)
	Art.draw(self, parts["body"])
	for name: String in BossView.DRAW_ORDER:
		Art.draw(self, parts[name])
	draw_set_transform(Vector2.ZERO)

	draw_rect(Rect2(0, 0, 1280, 128), Color(0.01, 0.015, 0.035, 0.55))
	Look.text(self, Vector2(640, 92), "OVERLORD", 84, Look.PALE, Look.FONT_TITLE)
	Look.text(self, Vector2(640, 120), "The sentry remembers how you dodge.", 21, Look.GOLD)

	draw_rect(Rect2(0, 468, 1280, 252), Color(0.01, 0.015, 0.035, 0.86))
	draw_line(Vector2(0, 468), Vector2(1280, 468), Color(Look.STEEL_EDGE, 0.6), 2.0)
	_draw_battle_cards()
	_draw_slot_section()

	var menu: String = "ENTER  fight       A / D  choose battle       P  practise       TAB  settings"
	if gamepad:
		menu = "A  fight       D-pad  choose battle       Y  practise       BACK  settings"
	Look.text(self, Vector2(640, 688), menu, 24, Color(Look.CYAN, _pulse()), Look.FONT_BOLD)
	Look.text(self, Vector2(640, 711),
		"In the fight:  %s / %s dodge  ·  %s pulse  ·  %s lance  ·  %s pause        %s%s" % [
			_key(&"move_left"), _key(&"move_right"), _key(&"fire"), _key(&"lance"),
			"START" if gamepad else "ESC", "" if gamepad else "Q quit  ·  ", _settings_line()],
		14, Look.TEXT_DIM)


func _draw_battle_cards() -> void:
	for number: int in range(1, Stage.COUNT + 1):
		var stage: Stage = Stage.make(number)
		var box := Rect2(184 + (number - 1) * 312, 482, 288, 66)
		var open: bool = number <= history.unlocked
		var chosen: bool = number == history.battle
		var accent: Color = Look.GOLD if chosen else Look.STEEL_EDGE
		Look.panel(self, box, accent, 0.95)
		if chosen:
			Look.outline(self, Look.chamfer(box, 12), Color(Look.GOLD, _pulse()), 3.0)
		var name: String = "%d   %s" % [number, stage.name if open else "LOCKED"]
		Look.text(self, Vector2(box.get_center().x, box.position.y + 30), name, 21,
			Look.PALE if open else Look.TEXT_DIM, Look.FONT_TITLE)
		var detail: String = stage.title if open else "Win battle %d to open it" % (number - 1)
		Look.text(self, Vector2(box.get_center().x, box.position.y + 53), detail, 17, Look.TEXT_DIM)
	if history.cleared > 0:
		Look.text(self, Vector2(1180, 572), "Lift opened x%d" % history.cleared, 16, Look.GOLD)


## Which save slot is in use, what it holds and how to change that.
func _draw_slot_section() -> void:
	Look.text(self, Vector2(316, 582), "SAVE SLOT", 17, Look.TEXT_DIM, Look.FONT_BOLD)
	for i: int in 3:
		var box := Rect2(372 + i * 40, 564, 32, 26)
		var chosen: bool = history.slot == i + 1
		draw_rect(box, Look.STEEL_LIGHT if chosen else Look.STEEL_DARK)
		draw_rect(box, Look.AMBER if chosen else Look.STEEL, false, 2.0)
		Look.text(self, box.get_center() + Vector2(0, 7), str(i + 1), 19, Look.PALE if chosen else Look.TEXT_DIM,
			Look.FONT_BOLD)

	var modes: Dictionary = {
		"adaptive": "ADAPTIVE: it uses your earlier fights",
		"observe": "OBSERVE: records you, keeps a fixed pattern",
		"fixed": "FIXED: records nothing",
	}
	Look.text(self, Vector2(514, 582), "O   Sentry  %s" % modes[history.profile.mode], 19,
		Look.CYAN if history.is_watching() else Look.TEXT_DIM, Look.FONT, 0.0)

	var profile: History.HabitProfile = history.profile
	var summary: String = "Nothing recorded in this slot yet."
	if profile.fights > 0:
		summary = "Opened  %s   (%d %s)" % [
			_counts(profile.total_left, profile.total_right, profile.total_none),
			profile.fights, "fight" if profile.fights == 1 else "fights"]
		if history.is_adaptive():
			summary += "     " + _lean(profile.effective_counts())
	Look.text(self, Vector2(640, 614), summary, 17, Look.PALE)

	if erase_armed_ticks > 0:
		Look.text(self, Vector2(640, 640), "Press BACKSPACE again to erase slot %d, history and progress" % history.slot,
			18, Look.DANGER, Look.FONT_BOLD)
	elif not history.notice.is_empty():
		Look.text(self, Vector2(640, 640), history.notice, 17, Look.AMBER)
	else:
		Look.text(self, Vector2(640, 640), "1 2 3 change slot  ·  BACKSPACE erase this slot  ·  M sound  ·  B music  ·  V reduced motion",
			15, Look.TEXT_DIM)


func _counts(left: int, right: int, none: int) -> String:
	return "left %d  ·  right %d  ·  no move %d" % [left, right, none]


func _settings_line() -> String:
	var line: String = "sound %s  ·  music %s  ·  reduced motion %s" % [
		"off" if settings.muted else "on", "on" if settings.music_on else "off",
		"on" if reduced_motion else "off"]
	if settings.warning > 0:
		line += "  ·  warnings %s" % Settings.WARNING_NAMES[settings.warning].to_lower()
	return line


func _draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO, Look.SIZE), Color(0.01, 0.015, 0.03, 0.72))
	Look.panel(self, Rect2(360, 150, 560, 430), Look.CYAN, 0.97, 18.0)
	Look.text(self, Vector2(640, 218), "PAUSED", 42, Look.PALE, Look.FONT_TITLE)
	var rows: Array[Array] = [
		["ESC", "resume"], ["R", "restart"], ["T", "title screen"], ["TAB", "settings and controls"],
		["M", "sound"], ["B", "music"], ["V", "reduced motion"], ["Q", "quit game"]]
	if gamepad:
		rows = [["START", "resume"], ["Y", "restart"], ["X", "title screen"], ["BACK", "settings and controls"]]
	for i: int in rows.size():
		Look.text(self, Vector2(590, 264 + i * 32), rows[i][0], 22, Look.AMBER, Look.FONT_BOLD, 1.0)
		Look.text(self, Vector2(614, 264 + i * 32), rows[i][1], 22, Look.PALE, Look.FONT, 0.0)
	var note: String = "Leaving now does not record this fight."
	if state.practice:
		note = "Training is never recorded."
	Look.text(self, Vector2(640, 532), note, 16, Look.TEXT_DIM)
	Look.text(self, Vector2(640, 562), _settings_line(), 16, Look.TEXT_DIM)


# --- results -----------------------------------------------------------------

func _draw_results() -> void:
	var won: bool = state.outcome == CombatState.Outcome.VICTORY
	var ending: bool = won and state.stage.number == Stage.COUNT
	var accent: Color = Look.GOLD if ending else (Look.CYAN if won else Look.DANGER)
	draw_rect(Rect2(Vector2.ZERO, Look.SIZE), Color(0.01, 0.015, 0.03, 0.7))
	Look.panel(self, Rect2(240, 34, 800, 652), accent, 0.96, 22.0)

	var title: String = "THE LIFT IS OPEN" if ending else (
		"%s DOWN" % state.stage.name if won else "SYSTEM FAILURE")
	Look.text(self, Vector2(640, 102), title, 46, accent, Look.FONT_TITLE)
	var subtitle: String = "The Overlord is scrap. You outran the reactor." if ending else (
		"The way up is clear." if won else "%s holds the lift." % state.stage.name.capitalize())
	Look.text(self, Vector2(640, 132), subtitle, 21, Look.TEXT_DIM)

	var stats: Array[Array] = [
		["%.0f s" % (float(state.tick) / state.config.TICKS_PER_SECOND), "time"],
		[str(state.hits_taken), "hits taken"],
		[str(state.close_calls), "late dodges"],
		[str(state.baits), "baits"],
		[str(state.lances_landed), "lances landed"],
	]
	for i: int in stats.size():
		var x: float = 340.0 + i * 150.0
		Look.text(self, Vector2(x, 180), stats[i][0], 34, Look.PALE, Look.FONT_BOLD)
		Look.text(self, Vector2(x, 202), stats[i][1], 16, Look.TEXT_DIM)

	_section(224.0, "YOUR OPENING DODGES")
	_draw_counts()
	_section(348.0, "HOW THE SENTRY ATTACKED")
	_draw_attacks()
	_section(474.0, "WHAT IT WILL DO NEXT TIME")
	_draw_next()

	if not history.notice.is_empty():
		Look.text(self, Vector2(640, 616), history.notice, 17, Look.AMBER)
	var again: String = "Y" if gamepad else "R"
	var title_key: String = "X" if gamepad else "T"
	var keys: String = "%s  retry          %s  title" % [again, title_key]
	if won:
		keys = "%s  next battle          %s  again          %s  title" % [
			"A" if gamepad else "ENTER", again, title_key]
		if ending:
			keys = "%s  fight the Overlord again          %s  title" % [again, title_key]
	Look.text(self, Vector2(640, 660), keys, 26, Color(Look.PALE, _pulse()), Look.FONT_BOLD)


func _section(y: float, title: String) -> void:
	draw_rect(Rect2(300, y, 680, 1), Look.STEEL_EDGE)
	Look.text(self, Vector2(640, y + 27), title, 19, Look.AMBER, Look.FONT_BOLD)


## Straight counts, for this fight and for the slot.
func _draw_counts() -> void:
	var counts: Dictionary = history.last_counts
	if not counts.is_empty():
		Look.text(self, Vector2(640, 280),
			"This fight:  %s" % _counts(counts["left"], counts["right"], counts["none"]), 20, Look.PALE)

	var profile: History.HabitProfile = history.profile
	if profile.fights > 0:
		Look.text(self, Vector2(640, 308), "Slot %d, %d %s:  %s" % [
			history.slot, profile.fights, "fight" if profile.fights == 1 else "fights",
			_counts(profile.total_left, profile.total_right, profile.total_none)], 20, Look.PALE)
	if not history.last_recorded:
		var why: String = "Fixed mode: this fight was not recorded." if not history.is_watching() \
			else "This fight was not recorded."
		Look.text(self, Vector2(640, 334), why, 16, Look.TEXT_DIM)


## Shown only now, after the fight: what it chose, in order, and from what odds.
func _draw_attacks() -> void:
	var chosen: Array[String] = []
	var forced: bool = false
	for record: CombatState.ExchangeRecord in state.records:
		var names: Array[String] = []
		for lane: int in record.follow_up_lanes:
			names.append(["L", "C", "R"][lane + 1])
		var label: String = "+".join(names)
		if record.follow_up_forced:
			label += "*"
			forced = true
		chosen.append(label)
	var shown: Array[String] = chosen.slice(maxi(chosen.size() - 12, 0))
	var more: String = "…  " if chosen.size() > shown.size() else ""
	Look.text(self, Vector2(640, 404), "Lanes it chose:  %s%s" % [more, "   ".join(shown)], 20, Look.PALE)

	var policy := state.policy as AdaptivePolicy
	var basis: String = "The fixed pattern: left, right, centre, repeating."
	if policy != null:
		basis = "Odds used: %s. Each was locked before you moved." % _odds(policy.weights())
	Look.text(self, Vector2(640, 432), basis, 17, Look.TEXT_DIM)
	if policy != null:
		var note: String = "* no third sweep the same way, so centre     " if forced else ""
		Look.text(self, Vector2(640, 456), "%sseed %d" % [note, policy.seed_value], 14, Color(Look.TEXT_DIM, 0.7))


func _draw_next() -> void:
	if not history.is_adaptive():
		var line: String = "Observe mode: the sentry keeps its fixed pattern."
		if not history.is_watching():
			line = "Fixed mode: the sentry learns nothing."
		Look.text(self, Vector2(640, 540), line, 20, Look.PALE)
		return
	var counts: Vector2 = history.profile.effective_counts()
	Look.text(self, Vector2(640, 532), _lean(counts), 20, Look.PALE)
	Look.text(self, Vector2(640, 560), _odds(PatternPolicy.weights(counts, true)), 20, Look.CYAN)
	Look.text(self, Vector2(640, 588), "Recent fights count most. Change your habit and it has to catch up.",
		16, Look.TEXT_DIM)


func _odds(odds: Vector3) -> String:
	return "left sweep %d%%, right sweep %d%%, centre %d%%" % [
		roundi(odds.x * 100.0), roundi(odds.y * 100.0), roundi(odds.z * 100.0)]


## What the sentry expects, in words, from the faded counts.
func _lean(counts: Vector2) -> String:
	var total: float = counts.x + counts.y
	if total < 6.0:
		return "Not enough to go on yet: %s of 6 recent dodges." % String.num(total, 1)
	if is_equal_approx(counts.x, counts.y):
		return "It sees no favourite side."
	var side: String = "left" if counts.x > counts.y else "right"
	return "It expects you to open %s." % side
