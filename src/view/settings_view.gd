extends Node2D
## The settings menu, drawn over the title, pause or result screen. It edits the
## Settings object and says so; the game applies and saves the change.

signal changed
signal closed

const Look = preload("res://src/view/look.gd")
const Settings = preload("res://src/save/settings.gd")
const Bindings = preload("res://src/input/bindings.gd")
const Navigation = preload("res://src/input/navigation.gd")

enum Row { MASTER, MUSIC, EFFECTS, WARNING, MOTION, LEFT, RIGHT, FIRE, LANCE, DEFAULTS, BACK }

const LABELS: Array[String] = [
	"Master volume", "Music volume", "Effects volume", "Warning time", "Reduced motion",
	"Dodge left", "Dodge right", "Pulse", "Lance", "Reset to defaults", "Back"]

const ACTIONS: Dictionary = {
	Row.LEFT: &"move_left", Row.RIGHT: &"move_right", Row.FIRE: &"fire", Row.LANCE: &"lance"}

var settings: Settings
var selected: int = 0
var capturing: bool = false   ## Waiting for the new key or button of a control.
var message: String = ""
var in_fight: bool = false    ## Opened in the middle of a fight.


func open(during_fight: bool) -> void:
	in_fight = during_fight
	selected = 0
	capturing = false
	message = ""
	visible = true
	queue_redraw()


func close() -> void:
	capturing = false
	visible = false
	closed.emit()


func handle(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if capturing:
		_capture(event)
	elif _is_back(event):
		close()
	elif _is_accept(event):
		_activate()
	else:
		navigate(Navigation.step(event))
	queue_redraw()


func navigate(step: Vector2i) -> void:
	if capturing or step == Vector2i.ZERO:
		return
	message = ""
	if step.y != 0:
		selected = posmod(selected + step.y, Row.size())
	else:
		_adjust(step.x)
	queue_redraw()


func _is_accept(event: InputEvent) -> bool:
	if event is InputEventKey:
		return (event as InputEventKey).physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A


func _is_back(event: InputEvent) -> bool:
	if event is InputEventKey:
		return (event as InputEventKey).physical_keycode in [KEY_ESCAPE, KEY_TAB]
	return event is InputEventJoypadButton \
		and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]


func _adjust(direction: int) -> void:
	match selected:
		Row.MASTER:
			settings.master = clampi(settings.master + direction, 0, Settings.VOLUME_STEPS)
			settings.muted = false
		Row.MUSIC:
			settings.music = clampi(settings.music + direction, 0, Settings.VOLUME_STEPS)
			settings.music_on = true
		Row.EFFECTS:
			settings.effects = clampi(settings.effects + direction, 0, Settings.VOLUME_STEPS)
		Row.WARNING:
			settings.warning = clampi(settings.warning + direction, 0, Settings.WARNING_SCALES.size() - 1)
		Row.MOTION:
			settings.reduced_motion = not settings.reduced_motion
		_:
			return
	changed.emit()


func _activate() -> void:
	message = ""
	if ACTIONS.has(selected):
		capturing = true
		return
	match selected:
		Row.MOTION, Row.WARNING:
			if selected == Row.WARNING:
				settings.warning = (settings.warning + 1) % Settings.WARNING_SCALES.size()
			else:
				settings.reduced_motion = not settings.reduced_motion
			changed.emit()
		Row.DEFAULTS:
			settings.reset_to_defaults()
			message = "Back to the default settings and controls."
			changed.emit()
		Row.BACK:
			close()


func _capture(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		capturing = false
		return
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	message = Bindings.rebind(settings, ACTIONS[selected], event)
	if message.is_empty():
		capturing = false
		changed.emit()


func _value(row: int) -> String:
	match row:
		Row.MASTER:
			return "muted (M)" if settings.muted else _bar(settings.master)
		Row.MUSIC:
			return "off (B)" if not settings.music_on else _bar(settings.music)
		Row.EFFECTS:
			return _bar(settings.effects)
		Row.WARNING:
			return Settings.WARNING_NAMES[settings.warning]
		Row.MOTION:
			return "On" if settings.reduced_motion else "Off"
	if ACTIONS.has(row):
		if capturing and row == selected:
			return "press a key or button…"
		var keys: Array[String] = []
		for code: int in Bindings.keys_of(settings, ACTIONS[row]):
			keys.append(Bindings.key_name(code))
		var pads: Array[String] = []
		for button: int in Bindings.buttons_of(settings, ACTIONS[row]):
			pads.append(Bindings.button_name(button))
		return "%s    ·    pad %s" % [" or ".join(keys), " or ".join(pads)]
	return ""


func _bar(steps: int) -> String:
	return "%s%s  %d%%" % ["■".repeat(steps), "□".repeat(Settings.VOLUME_STEPS - steps), steps * 10]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Look.SIZE), Color(0.01, 0.015, 0.03, 0.82))
	Look.panel(self, Rect2(270, 34, 740, 652), Look.CYAN, 0.98, 18.0)
	Look.text(self, Vector2(640, 92), "SETTINGS", 38, Look.PALE, Look.FONT_TITLE)
	for row: int in Row.size():
		var y: float = 140.0 + row * 40.0 + (16.0 if row >= Row.LEFT else 0.0) \
			+ (16.0 if row >= Row.DEFAULTS else 0.0)
		var chosen: bool = row == selected
		if chosen:
			draw_rect(Rect2(300, y - 26, 680, 36), Color(Look.STEEL, 0.85))
			draw_rect(Rect2(300, y - 26, 4, 36), Look.GOLD)
		Look.text(self, Vector2(326, y), LABELS[row], 22, Look.PALE if chosen else Look.TEXT_DIM,
			Look.FONT_BOLD, 0.0)
		var value: String = _value(row)
		if chosen and row <= Row.MOTION:
			value = "◀  %s  ▶" % value
		Look.text(self, Vector2(956, y), value, 20, Look.GOLD if chosen else Look.PALE, Look.FONT, 1.0)

	var note: String = message
	if note.is_empty():
		if capturing:
			note = "ESC cancels. The left stick always dodges."
		elif selected == Row.WARNING:
			note = "Longer warnings start with the next fight." if in_fight \
				else "Gives you more time to react. It never changes what the sentry chooses."
	if not note.is_empty():
		Look.text(self, Vector2(640, 636), note, 17, Look.AMBER)
	Look.text(self, Vector2(640, 668), "Up / Down choose   ·   Left / Right change   ·   ENTER select   ·   ESC back",
		15, Look.TEXT_DIM)
