extends RefCounted
## Every gameplay number in one place. Times are physics ticks (60 per second).
##
## Difficulty options (a later milestone) may change these. Learned behaviour
## must never change them.

const TICKS_PER_SECOND: int = 60

var player_max_health: int = 5

## The warning-time accessibility option. Below 1 is treated as 1.
var warning_scale: float = 1.0

var intro_ticks: int = 90        ## Ready pause before the first exchange.
var ready_ticks: int = 30        ## Reset cue between exchanges.
var opening_ticks: int = 42      ## Centre strike warning.
var vent_ticks: int = 54         ## Core exposed.
var bait_vent_bonus: int = 30    ## Extra exposure after baiting the sentry.

var move_ticks: int = 8          ## One lane step. A second press waits this long.

# Pulse: quick, small and safe to use while moving.
var shot_damage: int = 1
var shot_cooldown_ticks: int = 18
var shot_buffer_ticks: int = 6   ## A press this close to ready still fires.

# Lance: a deliberate charge. Moving cancels it.
var lance_damage: int = 4
var lance_charge_ticks: int = 30

# Nerve: earned by dodging late or by baiting, spent by the next Lance that lands.
var nerve_max: int = 3
var nerve_bonus_damage: int = 2  ## Extra Lance damage per point of Nerve.
var late_dodge_ticks: int = 14   ## Leaving this close to impact counts as late.
