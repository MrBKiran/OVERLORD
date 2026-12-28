extends RefCounted
## The player's options, saved in one small file beside the save slots.
##
## Nothing here is learned from play. The warning time is the only option that
## touches the rules, and it can only make warnings longer.

const VERSION := 1
const VOLUME_STEPS := 10
const WARNING_SCALES: Array[float] = [1.0, 1.25, 1.5, 2.0]
const WARNING_NAMES: Array[String] = ["Normal", "+25% longer", "+50% longer", "Twice as long"]

var path: String
var writable: bool = true    ## False for a file written by a newer game.

var master: int = VOLUME_STEPS
var music: int = VOLUME_STEPS
var effects: int = VOLUME_STEPS
var muted: bool = false
var music_on: bool = true
var reduced_motion: bool = false
var warning: int = 0         ## Index into WARNING_SCALES.

## Bindings the player changed, by action. Anything missing uses the default.
var keys: Dictionary = {}    ## action name -> Array of physical keycodes
var buttons: Dictionary = {} ## action name -> Array of gamepad buttons


func _init(file_path: String = "user://profiles/settings.json") -> void:
	path = file_path


func warning_scale() -> float:
	return WARNING_SCALES[warning]


func reset_to_defaults() -> void:
	master = VOLUME_STEPS
	music = VOLUME_STEPS
	effects = VOLUME_STEPS
	muted = false
	music_on = true
	reduced_motion = false
	warning = 0
	keys = {}
	buttons = {}


func load_file() -> void:
	reset_to_defaults()
	writable = true
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		DirAccess.rename_absolute(path, path + ".damaged")
		return
	var data: Dictionary = json.data
	if _number(data, "version", VERSION) > VERSION:
		writable = false
		return
	master = clampi(_number(data, "master", master), 0, VOLUME_STEPS)
	music = clampi(_number(data, "music", music), 0, VOLUME_STEPS)
	effects = clampi(_number(data, "effects", effects), 0, VOLUME_STEPS)
	warning = clampi(_number(data, "warning", warning), 0, WARNING_SCALES.size() - 1)
	muted = data.get("muted") == true
	music_on = data.get("music_on") != false
	reduced_motion = data.get("reduced_motion") == true
	keys = _bindings(data.get("keys"))
	buttons = _bindings(data.get("buttons"))


func save_file() -> Error:
	if not writable:
		return ERR_FILE_UNRECOGNIZED
	var error: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return error
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({
		"version": VERSION, "master": master, "music": music, "effects": effects,
		"muted": muted, "music_on": music_on, "reduced_motion": reduced_motion,
		"warning": warning, "keys": keys, "buttons": buttons,
	}, "\t"))
	error = file.get_error()
	file.close()
	return error


func _number(data: Dictionary, key: String, fallback: int) -> int:
	var value: Variant = data.get(key)
	if value is float and is_finite(value):
		return int(value)
	return fallback


func _bindings(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not value is Dictionary:
		return result
	for action: Variant in (value as Dictionary):
		var list: Variant = (value as Dictionary)[action]
		if not action is String or not list is Array:
			continue
		var codes: Array[int] = []
		for code: Variant in (list as Array):
			if code is float and is_finite(code) and code >= 0:
				codes.append(int(code))
		if not codes.is_empty():
			result[action] = codes
	return result
