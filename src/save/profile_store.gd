extends RefCounted
## Reads and writes one profile file per save slot.
##
## A save keeps the previous good file as a backup. A damaged file is renamed,
## never deleted. A file from a newer version of the game is left untouched.

const HabitProfile = preload("res://src/core/habit_profile.gd")

const SLOTS := 3

enum Status {
	NEW,        ## No save yet.
	LOADED,
	RECOVERED,  ## The save was damaged; the backup was used.
	DAMAGED,    ## The save was damaged and no backup worked; starting empty.
	TOO_NEW,    ## Written by a newer game. Do not write to this slot.
}

var folder: String


func _init(save_folder: String = "user://profiles") -> void:
	folder = save_folder


func path_for(slot: int) -> String:
	return folder.path_join("slot_%d.json" % slot)


func backup_path_for(slot: int) -> String:
	return folder.path_join("slot_%d.bak.json" % slot)


## Returns {"profile": HabitProfile, "status": Status}.
func load_slot(slot: int) -> Dictionary:
	var profile := HabitProfile.new()
	var path: String = path_for(slot)
	var backup: String = backup_path_for(slot)
	var status: Status = Status.NEW

	if FileAccess.file_exists(path):
		var data: Variant = _read(path)
		if _is_too_new(data):
			return {"profile": profile, "status": Status.TOO_NEW}
		if profile.load_dict(data):
			var upgraded: bool = int(data["version"]) < HabitProfile.VERSION
			return {"profile": profile, "status": Status.LOADED, "upgraded": upgraded}
		_set_aside(path)
		status = Status.DAMAGED

	# Also covers a save interrupted between removing and renaming.
	if FileAccess.file_exists(backup):
		var data: Variant = _read(backup)
		if _is_too_new(data):
			return {"profile": profile, "status": Status.TOO_NEW}
		if profile.load_dict(data):
			return {"profile": profile, "status": Status.RECOVERED}
		_set_aside(backup)
		status = Status.DAMAGED

	return {"profile": profile, "status": status}


## Writes to a temporary file first, so a crash never leaves half a save.
func save_slot(slot: int, profile: HabitProfile) -> Error:
	var path: String = path_for(slot)
	if FileAccess.file_exists(path) and _is_too_new(_read(path)):
		return ERR_FILE_UNRECOGNIZED
	var error: Error = DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		return error
	var temporary: String = path + ".tmp"
	error = _write(temporary, JSON.stringify(profile.to_dict(), "\t"))
	if error != OK:
		return error
	if FileAccess.file_exists(path):
		# Only a readable save may replace the backup.
		if HabitProfile.new().load_dict(_read(path)):
			error = DirAccess.copy_absolute(path, backup_path_for(slot))
			if error != OK:
				return error
		else:
			_set_aside(path)
		if FileAccess.file_exists(path):
			error = DirAccess.remove_absolute(path)
			if error != OK:
				return error
	return DirAccess.rename_absolute(temporary, path)


## Erases the history for real: the backup goes too, so it cannot come back.
func erase_slot(slot: int, profile: HabitProfile) -> Error:
	var path: String = path_for(slot)
	if FileAccess.file_exists(path) and _is_too_new(_read(path)):
		return ERR_FILE_UNRECOGNIZED
	profile.erase_history()
	var error: Error = save_slot(slot, profile)
	if error == OK and FileAccess.file_exists(progress_path_for(slot)):
		error = DirAccess.remove_absolute(progress_path_for(slot))
	if error == OK and FileAccess.file_exists(backup_path_for(slot)):
		error = DirAccess.remove_absolute(backup_path_for(slot))
	return error


func progress_path_for(slot: int) -> String:
	return folder.path_join("slot_%d.progress.json" % slot)


## Campaign progress is kept apart from the habit history, so that it is saved
## in every mode. Returns {"unlocked": highest battle open, "cleared": times won}.
func load_progress(slot: int, battles: int) -> Dictionary:
	var progress: Dictionary = {"unlocked": 1, "cleared": 0}
	var data: Variant = _read(progress_path_for(slot))
	if data is Dictionary:
		var unlocked: Variant = (data as Dictionary).get("unlocked")
		var cleared: Variant = (data as Dictionary).get("cleared")
		if unlocked is float and is_finite(unlocked):
			progress["unlocked"] = clampi(int(unlocked), 1, battles)
		if cleared is float and is_finite(cleared):
			progress["cleared"] = maxi(int(cleared), 0)
	return progress


func save_progress(slot: int, progress: Dictionary) -> Error:
	var error: Error = DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		return error
	return _write(progress_path_for(slot), JSON.stringify(progress, "\t"))


func load_selected_slot() -> int:
	var data: Variant = _read(folder.path_join("selected.json"))
	if data is Dictionary and (data as Dictionary).get("slot") is float:
		return clampi(int(data["slot"]), 1, SLOTS)
	return 1


func save_selected_slot(slot: int) -> void:
	if DirAccess.make_dir_recursive_absolute(folder) == OK:
		_write(folder.path_join("selected.json"), JSON.stringify({"slot": slot}))


## Parsed JSON, or null if the file is missing or is not JSON.
func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	return json.data


func _write(path: String, text: String) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	var error: Error = file.get_error()
	file.close()
	return error


func _is_too_new(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var version: Variant = (data as Dictionary).get("version")
	return version is float and version > HabitProfile.VERSION


## Renames a damaged file to the first free "name.damaged-N".
func _set_aside(path: String) -> void:
	var number: int = 1
	while FileAccess.file_exists("%s.damaged-%d" % [path, number]):
		number += 1
	DirAccess.rename_absolute(path, "%s.damaged-%d" % [path, number])
