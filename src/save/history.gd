extends RefCounted
## The player's current save slot: its profile, the last fight's counts and any
## message about the save. The rules and the attack policy never see this.

const CombatState = preload("res://src/core/combat_state.gd")
const HabitProfile = preload("res://src/core/habit_profile.gd")
const ProfileStore = preload("res://src/save/profile_store.gd")

var store: ProfileStore
var slot: int = 1
var profile: HabitProfile
var notice: String = ""           ## Something the player should know about the save.
var writable: bool = true

var last_counts: Dictionary = {}  ## Dodges of the last finished fight.
var last_recorded: bool = false   ## Whether that fight went into the history.

var _handled_fight: int = -1


func _init(profile_store: ProfileStore) -> void:
	store = profile_store
	_load(store.load_selected_slot())


## Drop a message once it has been seen. A read-only slot keeps its warning.
func dismiss_notice() -> void:
	if writable:
		notice = ""


func select_slot(number: int) -> void:
	_load(clampi(number, 1, ProfileStore.SLOTS))
	store.save_selected_slot(slot)


func is_watching() -> bool:
	return profile.mode != HabitProfile.MODE_FIXED


func toggle_watching() -> void:
	if not writable:
		return
	profile.mode = HabitProfile.MODE_FIXED if is_watching() else HabitProfile.MODE_OBSERVE
	_report(store.save_slot(slot, profile))


func erase() -> void:
	if not writable:
		return
	var error: Error = store.erase_slot(slot, profile)
	last_counts = {}
	last_recorded = false
	_report(error)
	if error == OK:
		notice = "History in slot %d erased." % slot


## Call when a fight ends. Unfinished fights are never passed here, and calling
## twice for the same fight does nothing.
func record_fight(state: CombatState) -> void:
	if not state.is_over() or state.fight_id == _handled_fight:
		return
	_handled_fight = state.fight_id
	last_counts = HabitProfile.count_dodges(state.records)
	last_recorded = false
	if not is_watching() or not writable:
		return
	profile.add_fight(last_counts)
	var error: Error = store.save_slot(slot, profile)
	last_recorded = error == OK
	_report(error)


func _load(number: int) -> void:
	slot = number
	var result: Dictionary = store.load_slot(slot)
	profile = result["profile"]
	writable = true
	notice = ""
	last_counts = {}
	last_recorded = false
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
