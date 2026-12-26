extends RefCounted
## The three battles. A stage sets the sentry's toughness and which kinds of
## follow-up it uses, in a fixed order that does not depend on the player.
## Which lanes those follow-ups strike is the policy's decision.

enum Kind {
	SWEEP,    ## One lane.
	DOUBLE,   ## One lane, then another.
	DELAYED,  ## A lane is marked to blow later; a second strikes before it.
	TWIN,     ## Two lanes at once. One lane stays safe.
}

const COUNT := 3

const KIND_NAMES: Array[String] = ["SWEEP", "DOUBLE SWEEP", "DELAYED PULSE", "TWIN RAILS"]

var number: int = 1
var name: String = ""
var title: String = ""       ## What this battle teaches, for the menu.
var boss_health: int = 0
var shell_health: int = 0    ## Armour that closes over the core at half health.
var pattern: Array[Kind] = []


static func make(stage_number: int) -> Object:
	var stage := new()
	stage.number = clampi(stage_number, 1, COUNT)
	match stage.number:
		1:
			stage.name = "GATEKEEPER"
			stage.title = "Learn the rails"
			stage.boss_health = 30
			stage.pattern = [Kind.SWEEP]
		2:
			stage.name = "WARDEN"
			stage.title = "Delayed pulses and double sweeps"
			stage.boss_health = 40
			stage.pattern = [Kind.SWEEP, Kind.DELAYED, Kind.SWEEP, Kind.DOUBLE]
		3:
			stage.name = "OVERLORD"
			stage.title = "Twin rails and a second shell"
			stage.boss_health = 48
			stage.shell_health = 14
			stage.pattern = [Kind.SWEEP, Kind.TWIN, Kind.DELAYED, Kind.DOUBLE]
	return stage


func kind_for(exchange_index: int) -> Kind:
	return pattern[exchange_index % pattern.size()]
