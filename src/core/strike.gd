extends RefCounted
## One warned blow: which lanes, when the warning appears and when it lands,
## both counted in ticks from the start of its phase.

var lanes: Array[int] = []
var from_tick: int = 0
var at_tick: int = 0
var delayed: bool = false     ## Drawn with a countdown.
var resolved: bool = false
var hit: bool = false
var close_call: bool = false  ## The player left it at the last moment.


func _init(struck: Array[int], appears: int, lands: int, is_delayed: bool = false) -> void:
	lanes = struck
	from_tick = appears
	at_tick = lands
	delayed = is_delayed


func is_warned(phase_tick: int) -> bool:
	return not resolved and phase_tick >= from_tick


## 0.0 when the warning appears, 1.0 when it lands.
func progress(phase_tick: int) -> float:
	return clampf(float(phase_tick - from_tick) / float(maxi(at_tick - from_tick, 1)), 0.0, 1.0)
