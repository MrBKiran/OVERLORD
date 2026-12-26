extends RefCounted
## What happened in one exchange. Kept in memory only; saves hold totals.

var fight_id: int = 0
var number: int = 0                 ## 1-based exchange number in the fight.
var decision_tick: int = -1         ## When the follow-up lanes were locked.
var kind: int = 0                   ## Stage.Kind of the follow-up.
var follow_up_lane: int = 0         ## The first committed lane.
var follow_up_lanes: Array[int] = []  ## Every committed lane, in order.
var follow_up_reason: String = ""
var follow_up_forced: bool = false  ## The streak limit turned a sweep into centre.
var expects: int = 0                ## Side the policy had learned: -1, 0 or +1.
var baited: bool = false            ## It covered that side and was fooled.
var opening_dodge: int = 0          ## -1 left, +1 right, 0 unknown (never left centre).
var opening_impact_tick: int = -1
var follow_up_impact_tick: int = -1  ## When the last follow-up strike landed.
var opening_hit: bool = false
var follow_up_hit: bool = false     ## Any follow-up strike caught the player.
var shots_landed: int = 0
