extends "res://src/core/fixed_policy.gd"
## Draws each follow-up using odds learned from earlier, finished fights.
##
## It is given a copy of the two faded counts when the fight starts and never
## sees anything again: no keys, no position, not even this fight's dodges. Its
## only memory inside a fight is which lanes it has already committed to.

const PatternPolicy = preload("res://src/core/pattern_policy.gd")

var counts: Vector2          ## Faded left and right dodges, frozen for the fight.
var learning: bool           ## False gives neutral odds, for comparisons.
var seed_value: int          ## Kept so a fight's draws can be reproduced.

var _rng := RandomNumberGenerator.new()
var _previous: int = 0
var _streak: int = 0


func _init(snapshot: Vector2, draw_seed: int, use_learning: bool = true) -> void:
	counts = snapshot
	seed_value = draw_seed
	learning = use_learning
	reset()


func reset() -> void:
	_rng.seed = seed_value
	_previous = 0
	_streak = 0


## Odds of a left sweep (x), right sweep (y) and centre pulse (z).
func weights() -> Vector3:
	return PatternPolicy.weights(counts, learning)


func choose(_exchange_index: int) -> Dictionary:
	var odds: Vector3 = weights()
	var roll: float = _rng.randf()
	var lane: int = PatternPolicy.select_lane(odds, roll, _previous, _streak)
	# A streak of zero cannot block, so this shows what the draw alone picked.
	var drawn: int = PatternPolicy.select_lane(odds, roll, 0, 0)
	var forced: bool = lane != drawn
	_streak = _streak + 1 if lane == _previous else 1
	_previous = lane
	var reason: String = "Drawn from left %d%%, right %d%%, centre %d%%" % [
		roundi(odds.x * 100.0), roundi(odds.y * 100.0), roundi(odds.z * 100.0)]
	if forced:
		reason = "No third sweep the same way, so centre"
	return {"lane": lane, "reason": reason, "forced": forced, "expects": expects()}


## The side it has learned to expect, or 0 while its odds are even.
func expects() -> int:
	var odds: Vector3 = weights()
	if is_equal_approx(odds.x, odds.y):
		return 0
	return -1 if odds.x > odds.y else 1
