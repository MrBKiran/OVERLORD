extends RefCounted
## The non-learning follow-up pattern: left, right, centre, repeat.
##
## A policy only answers "which lane next, and why". It never sees live input
## and cannot touch timing or damage. The adaptive policy will use this shape.

const CYCLE: Array[int] = [-1, 1, 0]


## `exchange_index` starts at 0. Returns {"lane": -1|0|1, "reason": String}.
func choose(exchange_index: int) -> Dictionary:
	var step: int = exchange_index % CYCLE.size()
	return {
		"lane": CYCLE[step],
		"reason": "Fixed pattern, step %d of %d" % [step + 1, CYCLE.size()],
	}
