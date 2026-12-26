extends RefCounted
## What the sentry has seen across finished fights. Pure data, no files.
##
## Only opening dodges are counted. `total_*` are straight counts for the player
## to read. `effective_*` halve on every recorded fight so that old habits fade;
## in adaptive mode a copy of them sets the odds of the next fight's follow-ups.

const ExchangeRecord = preload("res://src/core/exchange_record.gd")
const PatternPolicy = preload("res://src/core/pattern_policy.gd")

const VERSION := 2                  ## 2 added the adaptive mode.
const MODE_ADAPTIVE := "adaptive"   ## Records, and uses earlier fights.
const MODE_OBSERVE := "observe"     ## Records, still plays the fixed pattern.
const MODE_FIXED := "fixed"         ## Never records.
const MODES: Array[String] = [MODE_ADAPTIVE, MODE_OBSERVE, MODE_FIXED]

var mode: String = MODE_ADAPTIVE
var fights: int = 0
var total_left: int = 0
var total_right: int = 0
var total_none: int = 0
var effective_left: float = 0.0
var effective_right: float = 0.0


## Straight counts of one fight: at most one opening dodge per exchange.
## Returns {"left": int, "right": int, "none": int}.
static func count_dodges(records: Array[ExchangeRecord]) -> Dictionary:
	var counts: Dictionary = {"left": 0, "right": 0, "none": 0}
	for record: ExchangeRecord in records:
		# An exchange whose opening never struck was not completed.
		if record.opening_impact_tick < 0:
			continue
		if record.opening_dodge < 0:
			counts["left"] += 1
		elif record.opening_dodge > 0:
			counts["right"] += 1
		else:
			counts["none"] += 1
	return counts


## Fold one finished fight into the history.
func add_fight(counts: Dictionary) -> void:
	var left: int = counts["left"]
	var right: int = counts["right"]
	var none: int = counts["none"]
	fights += 1
	total_left += left
	total_right += right
	total_none += none
	var faded: Vector2 = PatternPolicy.finish_round(effective_counts(), Vector2(left, right))
	effective_left = faded.x
	effective_right = faded.y


func effective_counts() -> Vector2:
	return Vector2(effective_left, effective_right)


## Forget what was seen. The chosen mode is a setting, so it stays.
func erase_history() -> void:
	fights = 0
	total_left = 0
	total_right = 0
	total_none = 0
	effective_left = 0.0
	effective_right = 0.0


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"mode": mode,
		"fights": fights,
		"total": {"left": total_left, "right": total_right, "none": total_none},
		"effective": {"left": effective_left, "right": effective_right},
	}


## Fills this profile from saved data. Returns false, changing nothing, if the
## data is not a complete and sensible profile of this or an earlier version.
func load_dict(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var root: Dictionary = data
	if not _is_count(root.get("version")):
		return false
	var version: int = int(root["version"])
	if version < 1 or version > VERSION:
		return false
	var saved_mode: Variant = root.get("mode")
	if not saved_mode is String or not MODES.has(saved_mode):
		return false
	var total: Variant = root.get("total")
	var effective: Variant = root.get("effective")
	if not _is_count(root.get("fights")) or not total is Dictionary or not effective is Dictionary:
		return false
	for key: String in ["left", "right", "none"]:
		if not _is_count((total as Dictionary).get(key)):
			return false
	for key: String in ["left", "right"]:
		if not _is_amount((effective as Dictionary).get(key)):
			return false

	mode = saved_mode
	# Version 1 had no adaptive mode; its "watching on" becomes adaptive.
	if version == 1 and mode == MODE_OBSERVE:
		mode = MODE_ADAPTIVE
	fights = int(root["fights"])
	total_left = int(total["left"])
	total_right = int(total["right"])
	total_none = int(total["none"])
	effective_left = float(effective["left"])
	effective_right = float(effective["right"])
	return true


## A finite number that is not negative.
static func _is_amount(value: Variant) -> bool:
	if not (value is float or value is int):
		return false
	var number: float = value
	return is_finite(number) and number >= 0.0


## JSON has only one number type, so whole numbers arrive as floats.
static func _is_count(value: Variant) -> bool:
	return _is_amount(value) and float(value) == floorf(float(value))
