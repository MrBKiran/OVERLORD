extends RefCounted
## Turns arrows, WASD, the D-pad and the left stick into single steps. A held
## stick gives one step until it comes back towards the middle.

const PRESS := 0.6
const RELEASE := 0.35

var _stick := Vector2i.ZERO


## One step from the left stick, or zero.
func stick(event: InputEventJoypadMotion) -> Vector2i:
	if event.axis != JOY_AXIS_LEFT_X and event.axis != JOY_AXIS_LEFT_Y:
		return Vector2i.ZERO
	var horizontal: bool = event.axis == JOY_AXIS_LEFT_X
	var held: int = _stick.x if horizontal else _stick.y
	var next: int = held
	if absf(event.axis_value) >= PRESS:
		next = int(signf(event.axis_value))
	elif absf(event.axis_value) <= RELEASE:
		next = 0
	if horizontal:
		_stick.x = next
	else:
		_stick.y = next
	if next == held or next == 0:
		return Vector2i.ZERO
	return Vector2i(next, 0) if horizontal else Vector2i(0, next)


## One step from a key or D-pad press, or zero.
static func step(event: InputEvent) -> Vector2i:
	if not event.is_pressed() or event.is_echo():
		return Vector2i.ZERO
	if event is InputEventKey:
		match (event as InputEventKey).physical_keycode:
			KEY_LEFT, KEY_A: return Vector2i.LEFT
			KEY_RIGHT, KEY_D: return Vector2i.RIGHT
			KEY_UP, KEY_W: return Vector2i.UP
			KEY_DOWN, KEY_S: return Vector2i.DOWN
	elif event is InputEventJoypadButton:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_LEFT: return Vector2i.LEFT
			JOY_BUTTON_DPAD_RIGHT: return Vector2i.RIGHT
			JOY_BUTTON_DPAD_UP: return Vector2i.UP
			JOY_BUTTON_DPAD_DOWN: return Vector2i.DOWN
	return Vector2i.ZERO
