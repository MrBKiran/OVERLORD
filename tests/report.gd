extends SceneTree
## Prints how the three bosses treat the scripted players, as Markdown:
##   godot --headless --path . --script res://tests/report.gd

const ScriptedPlayers = preload("res://tests/scripted_players.gd")
const HabitProfile = preload("res://src/core/habit_profile.gd")

const FIGHTS := 6
const LANES: Array[String] = ["left", "centre", "right"]
const COMPARE_FIGHTS := 200
const BOSSES: Array[String] = ["Fixed", "Random, no learning", "Adaptive"]


func _init() -> void:
	for answers: bool in [false, true]:
		print("\n## %s\n" % ("Reacts to the follow-up" if answers else "Dodges by habit, then holds still"))
		print("| Script | Wins | Exchanges | Hits taken | Opening hits | %s | %s | %s | Openings seen (L/R/none) | Faded L/R |"
			% ["Left sweep hit/used", "Centre pulse hit/used", "Right sweep hit/used"])
		print("|---|---|---|---|---|---|---|---|---|---|")
		for style: int in ScriptedPlayers.NAMES.size():
			var t: Dictionary = ScriptedPlayers.run_session(style, FIGHTS, answers)
			var p: HabitProfile = t["profile"]
			var rates: Array[String] = []
			for lane: int in LANES.size():
				rates.append("%d/%d" % [t["landed"][lane], t["used"][lane]])
			print("| %s | %d/%d | %d | %d | %d | %s | %s | %s | %d/%d/%d | %.2f/%.2f |" % [
				ScriptedPlayers.NAMES[style], t["wins"], t["fights"], t["exchanges"], t["hits"],
				t["opening_hits"], rates[0], rates[1], rates[2],
				p.total_left, p.total_right, p.total_none, p.effective_left, p.effective_right])
	_compare()
	_recovery()
	quit()


## Learning against no learning, for players who dodge by habit and hold still.
func _compare() -> void:
	print("\n## Learning on and off (%d fights each, holds still after the opening)\n" % COMPARE_FIGHTS)
	print("| Script | Boss | Player wins | Hits per fight | Follow-ups L / centre / R | Follow-ups that hit |")
	print("|---|---|---|---|---|---|")
	for style: int in ScriptedPlayers.NAMES.size():
		for boss: int in BOSSES.size():
			var t: Dictionary = ScriptedPlayers.run_session(style, COMPARE_FIGHTS, false, boss)
			var used: Array = t["used"]
			var total: float = used[0] + used[1] + used[2]
			var landed: int = t["landed"][0] + t["landed"][1] + t["landed"][2]
			print("| %s | %s | %.0f%% | %.2f | %.0f%% / %.0f%% / %.0f%% | %.0f%% |" % [
				ScriptedPlayers.NAMES[style], BOSSES[boss], 100.0 * t["wins"] / COMPARE_FIGHTS,
				float(t["hits"]) / COMPARE_FIGHTS, 100.0 * used[0] / total, 100.0 * used[1] / total,
				100.0 * used[2] / total, 100.0 * landed / total])


## Bait, then break: the odds going into each fight for the switching player.
func _recovery() -> void:
	print("\n## Bait, then break (left for %d fights, then right)\n" % ScriptedPlayers.SWITCH_AFTER_FIGHTS)
	print("| Going into fight | Player will open | Faded L/R | Left sweep odds | Right sweep odds |")
	print("|---|---|---|---|---|")
	var profile := HabitProfile.new()
	for fight: int in 8:
		var policy := ScriptedPlayers.policy_for(
			ScriptedPlayers.Boss.ADAPTIVE, profile, fight) as ScriptedPlayers.AdaptivePolicy
		var odds: Vector3 = policy.weights()
		var direction: int = ScriptedPlayers.opening_direction(ScriptedPlayers.Style.SWITCHING, fight, 1)
		print("| %d | %s | %.2f / %.2f | %.0f%% | %.0f%% |" % [fight + 1, "left" if direction < 0 else "right",
			profile.effective_left, profile.effective_right, odds.x * 100.0, odds.y * 100.0])
		var state: ScriptedPlayers.CombatState = ScriptedPlayers.play(
			ScriptedPlayers.Style.SWITCHING, fight, true, policy)
		profile.add_fight(HabitProfile.count_dodges(state.records))
