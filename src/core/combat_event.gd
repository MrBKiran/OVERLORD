extends RefCounted
## Something the rules did on a tick. Views and sound react to these.

enum Kind {
	PHASE_STARTED,  ## `phase` holds the new phase.
	MOVED,          ## `from_lane` to `lane`.
	STRIKE,         ## `lane` was struck; `hit` says whether the player was in it.
	SHOT_HIT,
	SHOT_SHIELDED,
	FIGHT_ENDED,    ## `hit` is true when the player won.
}

var kind: Kind
var phase: int = 0
var lane: int = 0
var from_lane: int = 0
var hit: bool = false


func _init(event_kind: Kind) -> void:
	kind = event_kind
