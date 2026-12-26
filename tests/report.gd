extends SceneTree
## Prints the fixed-pattern baseline for the scripted players as Markdown:
##   godot --headless --path . --script res://tests/report.gd

const ScriptedPlayers = preload("res://tests/scripted_players.gd")
const HabitProfile = preload("res://src/core/habit_profile.gd")

const FIGHTS := 6
const LANES: Array[String] = ["left", "centre", "right"]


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
	quit()
