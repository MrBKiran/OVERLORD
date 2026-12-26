extends RefCounted
## Something the rules did on a tick. Views and sound react to these.

enum Kind {
	PHASE_STARTED,  ## `phase` holds the new phase.
	MOVED,          ## `from_lane` to `lane`.
	WARNING,        ## A new strike marked `lane` partway through a phase.
	STRIKE,         ## `lane` was struck; `hit` says whether the player was in it.
	SHOT_HIT,       ## `amount` damage; `lance` says which weapon.
	SHOT_SHIELDED,  ## `lance` says which weapon.
	CHARGE_STARTED,
	CHARGE_CANCELLED,
	NERVE,          ## The player gained a point; `amount` is the new total.
	BAITED,         ## The sentry covered the side the player pretended to favour.
	SHELL_CLOSED,   ## Armour closed over the core.
	SHELL_BROKEN,
	FIGHT_ENDED,    ## `hit` is true when the player won.
}

var kind: Kind
var phase: int = 0
var lane: int = 0
var from_lane: int = 0
var amount: int = 0
var hit: bool = false
var lance: bool = false


func _init(event_kind: Kind) -> void:
	kind = event_kind
