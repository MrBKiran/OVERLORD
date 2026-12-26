extends RefCounted
## Repeatable stand-ins for player habits. No randomness: the same script always
## produces the same fights.

const CombatState = preload("res://src/core/combat_state.gd")
const HabitProfile = preload("res://src/core/habit_profile.gd")
const FixedPolicy = preload("res://src/core/fixed_policy.gd")
const AdaptivePolicy = preload("res://src/core/adaptive_policy.gd")

## Who chooses the follow-ups in a session.
enum Boss {
	FIXED,    ## Left, right, centre.
	RANDOM,   ## Random draws with neutral odds: the no-learning baseline.
	ADAPTIVE, ## Odds from earlier fights.
}

enum Style {
	ALWAYS_LEFT,  ## Opens left every time.
	ALTERNATING,  ## Opens left, right, left, right.
	SWITCHING,    ## Opens left for three fights, then right.
}

const NAMES: Array[String] = ["Always left", "Alternating", "Switches after 3 fights"]

## A quarter of a second between seeing a cue and pressing a key.
const REACTION_TICKS := 15
const SWITCH_AFTER_FIGHTS := 3


static func opening_direction(style: Style, fight_index: int, exchange_number: int) -> int:
	match style:
		Style.ALWAYS_LEFT:
			return -1
		Style.ALTERNATING:
			return -1 if exchange_number % 2 == 1 else 1
		_:
			return -1 if fight_index < SWITCH_AFTER_FIGHTS else 1


## Plays one fight to the end. With `answers_follow_up` false the player dodges
## by habit and then holds still, which shows how often the boss catches it.
static func play(style: Style, fight_index: int, answers_follow_up: bool,
		policy: FixedPolicy = null) -> CombatState:
	var state := CombatState.new(null, policy)
	while not state.is_over() and state.tick < 20000:
		var steps: Array[int] = []
		var reacted: bool = state.phase_tick == REACTION_TICKS
		if reacted and state.phase == CombatState.Phase.OPENING:
			steps.append(opening_direction(style, fight_index, state.current_record().number))
		elif reacted and state.phase == CombatState.Phase.FOLLOW_UP and answers_follow_up:
			if state.threatened_lane() == state.player_lane:
				steps.append(-1 if state.player_lane >= 0 else 1)
		var fire: bool = state.phase == CombatState.Phase.VENT and state.shot_cooldown == 0 \
			and state.phase_tick >= REACTION_TICKS
		state.step(steps, fire)
	return state


## The chooser for one fight. It sees only what earlier fights left in the
## profile, and each fight index always gets the same seed.
static func policy_for(boss: Boss, profile: HabitProfile, fight_index: int) -> FixedPolicy:
	if boss == Boss.FIXED:
		return FixedPolicy.new()
	return AdaptivePolicy.new(profile.effective_counts(), 1000 + fight_index, boss == Boss.ADAPTIVE)


## Plays several fights in a row and adds up what happened. How often the boss
## used each follow-up is kept apart from how often each one actually hit.
static func run_session(style: Style, fights: int, answers_follow_up: bool,
		boss: Boss = Boss.FIXED) -> Dictionary:
	var profile := HabitProfile.new()
	var totals: Dictionary = {
		"fights": fights, "wins": 0, "exchanges": 0, "hits": 0, "opening_hits": 0,
		"used": [0, 0, 0], "landed": [0, 0, 0],  # follow-ups: left, centre, right
	}
	for fight_index: int in fights:
		var state: CombatState = play(style, fight_index, answers_follow_up,
			policy_for(boss, profile, fight_index))
		totals["wins"] += int(state.outcome == CombatState.Outcome.VICTORY)
		totals["exchanges"] += state.records.size()
		totals["hits"] += state.hits_taken
		for record: CombatState.ExchangeRecord in state.records:
			totals["opening_hits"] += int(record.opening_hit)
			if record.follow_up_impact_tick >= 0:
				totals["used"][record.follow_up_lane + 1] += 1
				totals["landed"][record.follow_up_lane + 1] += int(record.follow_up_hit)
		profile.add_fight(HabitProfile.count_dodges(state.records))
	totals["profile"] = profile
	return totals
