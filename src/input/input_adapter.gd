extends RefCounted
## Turns key presses into combat commands, handed to the rules once per tick.
## Key-repeat echoes are ignored, so one press is always one step.
## Nothing here is visible to the boss policy.

var _steps: Array[int] = []
var _fire: bool = false


func handle(event: InputEvent) -> void:
	if event.is_action_pressed(&"move_left"):
		_steps.append(-1)
	elif event.is_action_pressed(&"move_right"):
		_steps.append(1)
	elif event.is_action_pressed(&"fire"):
		_fire = true


func take_steps() -> Array[int]:
	var steps: Array[int] = _steps
	_steps = []
	return steps


func take_fire() -> bool:
	var fire: bool = _fire
	_fire = false
	return fire


## Drop anything pressed while the fight was not running.
func clear() -> void:
	_steps.clear()
	_fire = false
