extends RefCounted
## Which keys and gamepad buttons do what. Dodge and weapon controls can be
## changed; menu keys are fixed so that no choice can lock you out of a menu.
## The left stick always dodges.

const Settings = preload("res://src/save/settings.gd")

const REMAPPABLE: Array[StringName] = [&"move_left", &"move_right", &"fire", &"lance"]

const DEFAULT_BUTTONS: Dictionary = {
	&"move_left": [JOY_BUTTON_DPAD_LEFT],
	&"move_right": [JOY_BUTTON_DPAD_RIGHT],
	&"fire": [JOY_BUTTON_A],
	&"lance": [JOY_BUTTON_X],
}

## Menu actions that a gamepad can also reach.
const MENU_BUTTONS: Dictionary = {
	&"confirm": [JOY_BUTTON_A, JOY_BUTTON_START],
	&"pause": [JOY_BUTTON_START],
	&"restart": [JOY_BUTTON_Y],
	&"to_title": [JOY_BUTTON_X],
	&"settings": [JOY_BUTTON_BACK],
	&"training": [JOY_BUTTON_Y],
}

## Keys and buttons that already mean something else.
const RESERVED_KEYS: Array[int] = [
	KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_TAB, KEY_BACKSPACE, KEY_DELETE,
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4,
	KEY_M, KEY_B, KEY_V, KEY_Q, KEY_T, KEY_R, KEY_O, KEY_P]
const RESERVED_BUTTONS: Array[int] = [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE]

const BUTTON_NAMES: Dictionary = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_DPAD_UP: "D-up", JOY_BUTTON_DPAD_DOWN: "D-down",
	JOY_BUTTON_DPAD_LEFT: "D-left", JOY_BUTTON_DPAD_RIGHT: "D-right",
}


static func default_keys(action: StringName) -> Array[int]:
	var codes: Array[int] = []
	var setting: Dictionary = ProjectSettings.get_setting("input/%s" % action)
	for event: InputEvent in setting["events"]:
		if event is InputEventKey:
			codes.append((event as InputEventKey).physical_keycode)
	return codes


static func keys_of(settings: Settings, action: StringName) -> Array[int]:
	var codes: Array[int] = []
	codes.assign(settings.keys.get(String(action), default_keys(action)))
	return codes


static func buttons_of(settings: Settings, action: StringName) -> Array[int]:
	var codes: Array[int] = []
	codes.assign(settings.buttons.get(String(action), DEFAULT_BUTTONS[action]))
	return codes


## Puts the player's bindings into the engine's input map. A saved set that uses
## a reserved key, or one key twice, is dropped in favour of the defaults.
static func apply(settings: Settings) -> void:
	if not _is_valid(settings, true):
		settings.keys = {}
	if not _is_valid(settings, false):
		settings.buttons = {}
	for action: StringName in REMAPPABLE:
		InputMap.action_erase_events(action)
		for code: int in keys_of(settings, action):
			var event := InputEventKey.new()
			event.device = -1
			event.physical_keycode = code as Key
			InputMap.action_add_event(action, event)
		for button: int in buttons_of(settings, action):
			InputMap.action_add_event(action, _button_event(button))
	for action: StringName in MENU_BUTTONS:
		for button: int in MENU_BUTTONS[action]:
			var event: InputEventJoypadButton = _button_event(button)
			if not InputMap.action_has_event(action, event):
				InputMap.action_add_event(action, event)


## Gives `action` the pressed key or button. Whatever used it before takes over
## the old binding. Returns a message if the press cannot be used.
static func rebind(settings: Settings, action: StringName, event: InputEvent) -> String:
	var is_key: bool = event is InputEventKey
	var code: int = (event as InputEventKey).physical_keycode if is_key \
		else (event as InputEventJoypadButton).button_index
	if code in (RESERVED_KEYS if is_key else RESERVED_BUTTONS):
		return "%s is used by the menus. Pick another." % (key_name(code) if is_key else button_name(code))
	var table: Dictionary = settings.keys if is_key else settings.buttons
	var previous: Array[int] = keys_of(settings, action) if is_key else buttons_of(settings, action)
	previous.erase(code)
	for other: StringName in REMAPPABLE:
		if other == action:
			continue
		var codes: Array[int] = keys_of(settings, other) if is_key else buttons_of(settings, other)
		if codes.has(code):
			codes.erase(code)
			if codes.is_empty():
				codes = previous
			table[String(other)] = codes
	table[String(action)] = [code] as Array[int]
	apply(settings)
	return ""


static func key_name(code: int) -> String:
	return OS.get_keycode_string(code as Key)


static func button_name(button: int) -> String:
	return BUTTON_NAMES.get(button, "button %d" % button)


## The short name shown in prompts, for whichever device was used last.
static func label(settings: Settings, action: StringName, gamepad: bool) -> String:
	if gamepad:
		return button_name(buttons_of(settings, action)[0])
	return key_name(keys_of(settings, action)[0])


static func _is_valid(settings: Settings, keyboard: bool) -> bool:
	var used: Array[int] = []
	var reserved: Array[int] = RESERVED_KEYS if keyboard else RESERVED_BUTTONS
	for action: StringName in REMAPPABLE:
		var codes: Array[int] = keys_of(settings, action) if keyboard else buttons_of(settings, action)
		for code: int in codes:
			if code in reserved or code in used:
				return false
			used.append(code)
	return true


static func _button_event(button: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = -1
	event.button_index = button as JoyButton
	return event
