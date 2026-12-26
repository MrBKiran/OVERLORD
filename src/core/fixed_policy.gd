extends RefCounted
## The non-learning follow-up pattern: left, right, centre, repeat.
##
## A policy only answers "which lane next, and why". It never sees live input
## and cannot touch timing or damage. The adaptive policy extends this one.

const CYCLE: Array[int] = [-1, 1, 0]


## Forget anything committed during a fight. The fixed cycle has nothing to forget.
func reset() -> void:
	pass


## `exchange_index` counts committed lanes, starting at 0. Returns
## {"lane": -1|0|1, "reason": String, "forced": bool}, plus "expects" when the
## policy has learned a side.
func choose(exchange_index: int) -> Dictionary:
	var step: int = exchange_index % CYCLE.size()
	return {
		"lane": CYCLE[step],
		"reason": "Fixed pattern, step %d of %d" % [step + 1, CYCLE.size()],
		"forced": false,
	}
