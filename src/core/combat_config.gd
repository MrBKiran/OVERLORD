extends RefCounted
## Every gameplay number in one place. Times are physics ticks (60 per second).
##
## Difficulty options (a later milestone) may change these. Learned behaviour
## must never change them.

const TICKS_PER_SECOND: int = 60

var player_max_health: int = 5
var boss_max_health: int = 12
var shot_damage: int = 1

var intro_ticks: int = 90        ## Ready pause before the first exchange.
var ready_ticks: int = 45        ## Reset cue between exchanges.
var opening_ticks: int = 42      ## Centre strike warning.
var follow_up_ticks: int = 36    ## Committed follow-up warning.
var vent_ticks: int = 54         ## Core exposed.

var move_ticks: int = 8          ## One lane step. A second press waits this long.
var shot_cooldown_ticks: int = 18
var shot_buffer_ticks: int = 6   ## A press this close to ready still fires.
