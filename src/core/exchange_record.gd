extends RefCounted
## What happened in one exchange. Kept in memory only until Milestone 2.

var fight_id: int = 0
var number: int = 0                 ## 1-based exchange number in the fight.
var decision_tick: int = -1         ## When the follow-up lane was locked.
var follow_up_lane: int = 0
var follow_up_reason: String = ""
var follow_up_forced: bool = false  ## The streak limit turned a sweep into centre.
var opening_dodge: int = 0          ## -1 left, +1 right, 0 unknown (never left centre).
var opening_impact_tick: int = -1
var follow_up_impact_tick: int = -1
var opening_hit: bool = false
var follow_up_hit: bool = false
var shots_landed: int = 0
