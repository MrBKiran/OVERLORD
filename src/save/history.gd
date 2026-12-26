extends RefCounted
## The player's current save slot: its profile, the last fight's counts and any
## message about the save. The rules and the attack policy never see this.

const CombatState = preload("res://src/core/combat_state.gd")
const HabitProfile = preload("res://src/core/habit_profile.gd")
const ProfileStore = preload("res://src/save/profile_store.gd")
const FixedPolicy = preload("res://src/core/fixed_policy.gd")
const AdaptivePolicy = preload("res://src/core/adaptive_policy.gd")
const Stage = preload("res://src/core/stage.gd")

var store: ProfileStore
var slot: int = 1
var profile: HabitProfile
var notice: String = ""           ## Something the player should know about the save.
var writable: bool = true
var seeds := RandomNumberGenerator.new()  ## Seeds each fight's draws.

var last_counts: Dictionary = {}  ## Dodges of the last finished fight.
var last_recorded: bool = false   ## Whether that fight went into the history.

var battle: int = 1               ## The battle chosen on the title screen.
var unlocked: int = 1             ## The furthest battle open in this slot.
var cleared: int = 0              ## Times the last battle has been won.

var _handled_fight: int = -1


func _init(profile_store: ProfileStore) -> void:
	store = profile_store
	seeds.randomize()
	_load(store.load_selected_slot())


## Drop a message once it has been seen. A read-only slot keeps its warning.
func dismiss_notice() -> void:
	if writable:
		notice = ""


func select_slot(number: int) -> void:
	_load(clampi(number, 1, ProfileStore.SLOTS))
	store.save_selected_slot(slot)


## Choose a battle that is open in this slot.
func select_battle(number: int) -> void:
	battle = clampi(number, 1, unlocked)


func is_watching() -> bool:
	return profile.mode != HabitProfile.MODE_FIXED


func is_adaptive() -> bool:
	return profile.mode == HabitProfile.MODE_ADAPTIVE


## Adaptive, then Observe, then Fixed, and round again.
func cycle_mode() -> void:
	if not writable:
		return
	var next: int = (HabitProfile.MODES.find(profile.mode) + 1) % HabitProfile.MODES.size()
	profile.mode = HabitProfile.MODES[next]
	_report(store.save_slot(slot, profile))


## The attack chooser for a fight about to start. An adaptive one gets a copy of
## what earlier fights showed.
func make_policy() -> FixedPolicy:
	if not is_adaptive():
		return FixedPolicy.new()
	return AdaptivePolicy.new(profile.effective_counts(), seeds.randi())


func erase() -> void:
	if not writable:
		return
	var error: Error = store.erase_slot(slot, profile)
	last_counts = {}
	last_recorded = false
	_load_progress()
	_report(error)
	if error == OK:
		notice = "Slot %d erased: history and progress." % slot


## Call when a fight ends. Unfinished fights are never passed here, and calling
## twice for the same fight does nothing.
func record_fight(state: CombatState) -> void:
	if not state.is_over() or state.fight_id == _handled_fight:
		return
	_handled_fight = state.fight_id
	last_counts = HabitProfile.count_dodges(state.records)
	last_recorded = false
	if writable and state.outcome == CombatState.Outcome.VICTORY:
		_record_win(state.stage.number)
	if not is_watching() or not writable:
		return
	profile.add_fight(last_counts)
	var error: Error = store.save_slot(slot, profile)
	last_recorded = error == OK
	_report(error)


func _record_win(number: int) -> void:
	unlocked = maxi(unlocked, mini(number + 1, Stage.COUNT))
	if number == Stage.COUNT:
		cleared += 1
	_report(store.save_progress(slot, {"unlocked": unlocked, "cleared": cleared}))


## Picks up the campaign where this slot left it.
func _load_progress() -> void:
	var progress: Dictionary = store.load_progress(slot, Stage.COUNT)
	unlocked = progress["unlocked"]
	cleared = progress["cleared"]
	battle = unlocked


func _load(number: int) -> void:
	slot = number
	var result: Dictionary = store.load_slot(slot)
	profile = result["profile"]
	writable = true
	notice = ""
	last_counts = {}
	last_recorded = false
	_load_progress()
	if result.get("upgraded", false) and is_adaptive():
		notice = "Slot %d: the sentry can now adapt. Press O to change that." % slot
	match result["status"]:
		ProfileStore.Status.RECOVERED:
			notice = "Slot %d was damaged. Restored the previous save." % slot
			_report(store.save_slot(slot, profile))
		ProfileStore.Status.DAMAGED:
			notice = "Slot %d was damaged. The old file was kept; starting empty." % slot
		ProfileStore.Status.TOO_NEW:
			notice = "Slot %d is from a newer version. It will not be changed." % slot
			profile.mode = HabitProfile.MODE_FIXED
			writable = false


func _report(error: Error) -> void:
	if error != OK:
		notice = "Could not write the save (%s)." % error_string(error)
