extends Node2D
## Health bars, attack call-outs and the title, pause and result screens.
## Not affected by screen shake.

const Look = preload("res://src/view/look.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const History = preload("res://src/save/history.gd")
const AdaptivePolicy = preload("res://src/core/adaptive_policy.gd")
const PatternPolicy = preload("res://src/core/pattern_policy.gd")

enum Screen { TITLE, FIGHT }

const RESULT_DELAY_TICKS := 80
const ERASE_CONFIRM_TICKS := 240

var state: CombatState
var history: History
var erase_armed_ticks: int = 0
var screen: Screen = Screen.TITLE
var paused: bool = false
var muted: bool = false
var reduced_motion: bool = false

var _time: int = 0
var _over_ticks: int = 0
var _boss_ghost: float = 12.0


func reset() -> void:
	_over_ticks = 0
	erase_armed_ticks = 0
	_boss_ghost = state.config.boss_max_health
	queue_redraw()


func advance() -> void:
	_time += 1
	erase_armed_ticks = maxi(erase_armed_ticks - 1, 0)
	if state.is_over():
		_over_ticks += 1
	_boss_ghost = move_toward(_boss_ghost, state.boss_health, 0.05)
	queue_redraw()


func results_visible() -> bool:
	return state.is_over() and _over_ticks >= RESULT_DELAY_TICKS


func _draw() -> void:
	if screen == Screen.TITLE:
		_draw_title()
		return
	_draw_boss_bar()
	_draw_player_status()
	_draw_controls_hint()
	_draw_callout()
	if paused:
		_draw_pause()
	elif results_visible():
		_draw_results()


func _draw_boss_bar() -> void:
	var bar := Rect2(340, 30, 600, 18)
	Look.text(self, Vector2(640, 22), "SENTRY K-3", 16, Look.PALE)
	draw_rect(bar.grow(4), Color(Look.BG_TOP, 0.9))
	draw_rect(bar.grow(4), Look.STEEL, false, 2.0)
	var segments: int = state.config.boss_max_health
	var w: float = bar.size.x / segments
	for i: int in segments:
		var cell := Rect2(bar.position.x + i * w + 2, bar.position.y, w - 4, bar.size.y)
		if i < state.boss_health:
			draw_rect(cell, Look.AMBER)
		elif i < ceili(_boss_ghost):
			draw_rect(cell, Color(Look.PALE, 0.8))
		else:
			draw_rect(cell, Look.STEEL_DARK)

	if state.is_core_exposed():
		Look.text(self, Vector2(640, 70), "CORE EXPOSED", 18, Look.CYAN)
		var left: float = 1.0 - state.phase_progress()
		draw_rect(Rect2(640 - 90 * left, 76, 180 * left, 5), Look.CYAN)
	elif state.outcome != CombatState.Outcome.VICTORY:
		Look.text(self, Vector2(640, 70), "ARMOUR SEALED", 15, Look.TEXT_DIM)

	var exchange: int = state.records.size()
	draw_string(Look.font(), Vector2(30, 34), "EXCHANGE %d" % exchange, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Look.TEXT_DIM)
	var kind: String = "ADAPTIVE" if state.policy is AdaptivePolicy else "FIXED PATTERN"
	draw_string(Look.font(), Vector2(30, 56), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Look.TEXT_DIM, 0.7))
	var watching: String = "RECORDING" if history.is_watching() else "NOT RECORDING"
	draw_string(Look.font(), Vector2(30, 76), "SLOT %d  ·  %s" % [history.slot, watching],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Look.TEXT_DIM, 0.7))


func _draw_player_status() -> void:
	draw_rect(Rect2(20, 664, 300, 46), Color(Look.BG_TOP, 0.88))
	draw_string(Look.font(), Vector2(30, 682), "INTEGRITY  %d/%d" % [state.player_health, state.config.player_max_health],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Look.PALE)
	for i: int in state.config.player_max_health:
		var x: float = 30.0 + i * 30.0
		var pip := PackedVector2Array([
			Vector2(x + 6, 690), Vector2(x + 26, 690), Vector2(x + 20, 702), Vector2(x, 702)])
		if i < state.player_health:
			draw_colored_polygon(pip, Look.PALE if state.player_health > 1 else Look.DANGER)
		Look.outline(self, pip, Look.STEEL_EDGE, 1.5)

	var ready: float = 1.0 - float(state.shot_cooldown) / state.config.shot_cooldown_ticks
	draw_string(Look.font(), Vector2(204, 682), "PULSE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Look.PALE)
	draw_rect(Rect2(204, 690, 100, 12), Look.STEEL_DARK)
	draw_rect(Rect2(204, 690, 100 * ready, 12), Look.CYAN if state.shot_cooldown == 0 else Look.STEEL_EDGE)


func _draw_controls_hint() -> void:
	draw_rect(Rect2(806, 682, 456, 28), Color(Look.BG_TOP, 0.88))
	Look.text(self, Vector2(1034, 701), "A/←  D/→ dodge     SPACE fire     ESC pause", 15, Look.TEXT_DIM)


## One line that says what is about to happen and what to do about it.
func _draw_callout() -> void:
	if state.is_over() or paused:
		return
	var title: String = ""
	var detail: String = ""
	var color: Color = Look.AMBER
	var arrow: int = 0
	match state.phase:
		CombatState.Phase.READY:
			title = "READY"
			detail = "Floor safe — you reset to centre"
			color = Look.PALE
		CombatState.Phase.OPENING:
			title = "CENTRE STRIKE"
			detail = "Leave the centre lane"
		CombatState.Phase.FOLLOW_UP:
			match state.current_record().follow_up_lane:
				-1:
					title = "LEFT SWEEP"
					detail = "Get out of the left lane"
					arrow = -1
				1:
					title = "RIGHT SWEEP"
					detail = "Get out of the right lane"
					arrow = 1
				_:
					title = "CENTRE PULSE"
					detail = "Stay out of the centre lane"
		CombatState.Phase.VENT:
			title = "VENTING"
			detail = "Press SPACE to fire at the core"
			color = Look.CYAN

	draw_rect(Rect2(490, 330, 300, 62), Color(Look.BG_TOP, 0.86))
	draw_rect(Rect2(490, 330, 300, 3), color)
	Look.text(self, Vector2(640, 362), title, 28, color)
	Look.text(self, Vector2(640, 383), detail, 15, Look.PALE)
	if arrow != 0:
		var tip := Vector2(640 + arrow * 132, 353)
		draw_colored_polygon(PackedVector2Array([
			tip, tip + Vector2(-arrow * 20, -14), tip + Vector2(-arrow * 20, 14)]), color)


func _panel(rect: Rect2, accent: Color) -> void:
	draw_rect(Rect2(Vector2.ZERO, Look.SIZE), Color(0.01, 0.015, 0.03, 0.72))
	draw_rect(rect, Color(Look.BG_BOTTOM, 0.97))
	draw_rect(rect, Look.STEEL_LIGHT, false, 2.0)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 6)), accent)


func _draw_title() -> void:
	_panel(Rect2(290, 56, 700, 608), Look.AMBER)
	Look.text(self, Vector2(640, 138), "OVERLORD", 72, Look.PALE)
	Look.text(self, Vector2(640, 170), "A sentry guards the last lift out of a failing reactor.", 18, Look.TEXT_DIM)

	var rows: Array[Array] = [
		["A / D  or  ← / →", "Dodge one lane"],
		["SPACE", "Fire a pulse at the core"],
		["ESC", "Pause"],
		["M  /  V", "Mute  /  reduced motion"],
	]
	for i: int in rows.size():
		var y: float = 214.0 + i * 28.0
		Look.text(self, Vector2(490, y), rows[i][0], 17, Look.AMBER)
		draw_string(Look.font(), Vector2(600, y), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Look.PALE)

	Look.text(self, Vector2(640, 344), "Dodge the centre strike, then the follow-up.", 17, Look.PALE)
	Look.text(self, Vector2(640, 368), "Fire while the armour vents. Twelve hits bring it down.", 17, Look.PALE)
	draw_rect(Rect2(340, 388, 600, 2), Look.STEEL)
	_draw_slot_section()

	var pulse: float = 1.0 if reduced_motion else 0.7 + 0.3 * sin(_time * 0.08)
	Look.text(self, Vector2(640, 608), "Press ENTER or SPACE to engage", 24, Color(Look.CYAN, pulse))
	Look.text(self, Vector2(640, 642), "Q quits     %s" % _settings_line(), 13, Look.TEXT_DIM)


## Which save slot is in use, what it holds and how to change that.
func _draw_slot_section() -> void:
	Look.text(self, Vector2(500, 424), "SAVE SLOT", 16, Look.TEXT_DIM)
	for i: int in 3:
		var box := Rect2(570 + i * 52, 402, 40, 32)
		var chosen: bool = history.slot == i + 1
		draw_rect(box, Look.STEEL_LIGHT if chosen else Look.STEEL_DARK)
		draw_rect(box, Look.AMBER if chosen else Look.STEEL, false, 2.0)
		Look.text(self, box.get_center() + Vector2(0, 7), str(i + 1), 19, Look.PALE if chosen else Look.TEXT_DIM)
	Look.text(self, Vector2(790, 424), "press 1, 2 or 3", 14, Look.TEXT_DIM)

	var modes: Dictionary = {
		"adaptive": "ADAPTIVE, it uses your earlier fights",
		"observe": "OBSERVE, records you but keeps its fixed pattern",
		"fixed": "FIXED, records nothing",
	}
	Look.text(self, Vector2(640, 466), "O   Sentry: %s" % modes[history.profile.mode], 17,
		Look.CYAN if history.is_watching() else Look.TEXT_DIM)

	var profile: History.HabitProfile = history.profile
	var summary: String = "Nothing recorded in this slot yet."
	if profile.fights > 0:
		summary = "Opened  %s   (%d %s)" % [
			_counts(profile.total_left, profile.total_right, profile.total_none),
			profile.fights, "fight" if profile.fights == 1 else "fights"]
	Look.text(self, Vector2(640, 494), summary, 17, Look.PALE)
	if history.is_adaptive():
		Look.text(self, Vector2(640, 517), _lean(profile.effective_counts()), 14, Look.TEXT_DIM)

	if erase_armed_ticks > 0:
		Look.text(self, Vector2(640, 542), "Press BACKSPACE again to erase slot %d" % history.slot, 17, Look.DANGER)
	else:
		Look.text(self, Vector2(640, 542), "BACKSPACE erases this slot's history", 14, Look.TEXT_DIM)
	if not history.notice.is_empty():
		Look.text(self, Vector2(640, 566), history.notice, 15, Look.AMBER)


func _counts(left: int, right: int, none: int) -> String:
	return "left %d  ·  right %d  ·  no move %d" % [left, right, none]


func _settings_line() -> String:
	return "Sound %s  ·  Reduced motion %s" % ["off" if muted else "on", "on" if reduced_motion else "off"]


func _draw_pause() -> void:
	_panel(Rect2(420, 190, 440, 344), Look.CYAN)
	Look.text(self, Vector2(640, 254), "PAUSED", 44, Look.PALE)
	var rows: Array[String] = [
		"ESC   resume", "R   restart fight", "T   title screen", "M   sound", "V   reduced motion",
		"Q   quit game"]
	for i: int in rows.size():
		Look.text(self, Vector2(640, 298 + i * 30), rows[i], 20, Look.PALE)
	Look.text(self, Vector2(640, 488), "Leaving now does not record this fight.", 14, Look.TEXT_DIM)
	Look.text(self, Vector2(640, 514), _settings_line(), 14, Look.TEXT_DIM)


func _draw_results() -> void:
	var won: bool = state.outcome == CombatState.Outcome.VICTORY
	var accent: Color = Look.CYAN if won else Look.DANGER
	_panel(Rect2(270, 60, 740, 600), accent)
	Look.text(self, Vector2(640, 126), "SENTRY DOWN" if won else "SYSTEM FAILURE", 44, accent)
	Look.text(self, Vector2(640, 156), "The lift is open." if won else "The sentry holds the lift.", 18, Look.TEXT_DIM)
	Look.text(self, Vector2(640, 196), "%d exchanges  ·  %.1f s  ·  hits taken %d" % [
		state.records.size(), float(state.tick) / state.config.TICKS_PER_SECOND, state.hits_taken], 18, Look.PALE)
	Look.text(self, Vector2(640, 220), "pulses landed %d  ·  shielded %d" % [
		state.shots_landed, state.shots_shielded], 18, Look.PALE)

	_section(240.0, "YOUR OPENING DODGES")
	_draw_counts()
	_section(358.0, "HOW THE SENTRY ATTACKED")
	_draw_attacks()
	_section(474.0, "WHAT COMES NEXT")
	_draw_next()

	if not history.notice.is_empty():
		Look.text(self, Vector2(640, 590), history.notice, 15, Look.AMBER)
	Look.text(self, Vector2(640, 634), "R  rematch        T  title        Q  quit", 22, Look.PALE)


func _section(y: float, title: String) -> void:
	draw_rect(Rect2(330, y, 620, 2), Look.STEEL)
	Look.text(self, Vector2(640, y + 26), title, 16, Look.AMBER)


## Straight counts, for this fight and for the slot.
func _draw_counts() -> void:
	var counts: Dictionary = history.last_counts
	if not counts.is_empty():
		Look.text(self, Vector2(640, 294),
			"This fight:  %s" % _counts(counts["left"], counts["right"], counts["none"]), 18, Look.PALE)

	var profile: History.HabitProfile = history.profile
	if profile.fights > 0:
		Look.text(self, Vector2(640, 320), "Slot %d, %d %s:  %s" % [
			history.slot, profile.fights, "fight" if profile.fights == 1 else "fights",
			_counts(profile.total_left, profile.total_right, profile.total_none)], 18, Look.PALE)
	if not history.last_recorded:
		var why: String = "Fixed mode: this fight was not recorded." if not history.is_watching() \
			else "This fight was not recorded."
		Look.text(self, Vector2(640, 344), why, 14, Look.TEXT_DIM)


## Shown only now, after the fight: what it chose, in order, and from what odds.
func _draw_attacks() -> void:
	var lanes: Array[String] = []
	var forced: bool = false
	for record: CombatState.ExchangeRecord in state.records:
		var label: String = ["left", "centre", "right"][record.follow_up_lane + 1]
		if record.follow_up_forced:
			label += "*"
			forced = true
		lanes.append(label)
	var shown: Array[String] = lanes.slice(0, 8)
	var more: String = "  …" if lanes.size() > shown.size() else ""
	Look.text(self, Vector2(640, 410), "Follow-ups:  %s%s" % ["  ·  ".join(shown), more], 17, Look.PALE)

	var policy := state.policy as AdaptivePolicy
	var basis: String = "The fixed pattern: left, right, centre, repeating."
	if policy != null:
		basis = "Odds used: %s. Each was locked before you moved." % _odds(policy.weights())
	Look.text(self, Vector2(640, 434), basis, 15, Look.TEXT_DIM)
	if policy != null:
		var note: String = "* no third sweep the same way, so centre     " if forced else ""
		Look.text(self, Vector2(640, 456), "%sseed %d" % [note, policy.seed_value], 12, Color(Look.TEXT_DIM, 0.7))


func _draw_next() -> void:
	if not history.is_adaptive():
		var line: String = "Observe mode: the sentry keeps its fixed pattern."
		if not history.is_watching():
			line = "Fixed mode: the sentry learns nothing."
		Look.text(self, Vector2(640, 532), line, 17, Look.PALE)
		return
	var counts: Vector2 = history.profile.effective_counts()
	Look.text(self, Vector2(640, 528), _lean(counts), 17, Look.PALE)
	Look.text(self, Vector2(640, 554), "Next fight:  %s" % _odds(PatternPolicy.weights(counts, true)), 17, Look.CYAN)
	Look.text(self, Vector2(640, 576), "Recent fights count most. Change your habit and it has to catch up.", 13, Look.TEXT_DIM)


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
	return "It expects you to open %s, so it covers %s more often." % [side, side]
