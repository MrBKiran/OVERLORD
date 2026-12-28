extends Node
## Sound effects and music. The files are made by tools/art/make_audio.py.

const SOUNDS: Array[StringName] = [
	&"warn_opening", &"warn_left", &"warn_right", &"warn_pulse", &"warn_delay", &"warn_twin",
	&"strike", &"hurt", &"dodge", &"shot", &"core_hit", &"shield", &"vent", &"charge", &"charge_cancel",
	&"lance", &"nerve", &"baited", &"shell_close", &"shell_break", &"victory", &"defeat",
	&"ui_move", &"ui_confirm"]

## Music layers, all the same length, played together and faded in by intensity.
const LAYERS: Array[StringName] = [&"music_base", &"music_drums", &"music_lead"]
const SILENT_DB := -60.0
const EFFECTS_DB := -4.0
const MUSIC_DB := -9.0

var muted: bool = false
var music_on: bool = true
var intensity: int = 1       ## How many layers should be heard.
var music_gain: float = 1.0  ## 0.0 to 1.0, after the master volume.
var effects_gain: float = 1.0

var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _music: Array[AudioStreamPlayer] = []


func _ready() -> void:
	for sound: StringName in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = load("res://assets/audio/%s.wav" % sound)
		player.volume_db = EFFECTS_DB
		# Rapid pulses and dodges may overlap their own tails.
		player.max_polyphony = 3
		add_child(player)
		_players[sound] = player
	for layer: StringName in LAYERS:
		var stream: AudioStreamWAV = (load("res://assets/audio/%s.wav" % layer) as AudioStreamWAV).duplicate()
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = SILENT_DB
		add_child(player)
		_music.append(player)
	start_music()


func _exit_tree() -> void:
	stop_all()
	stop_music()


func _process(delta: float) -> void:
	for i: int in _music.size():
		var audible: bool = i < intensity and music_on and not muted and music_gain > 0.0
		var target: float = MUSIC_DB + linear_to_db(music_gain) if audible else SILENT_DB
		_music[i].volume_db = move_toward(_music[i].volume_db, target, delta * 60.0)


## Volumes as fractions, each already scaled by the master volume.
func set_mix(music: float, effects: float) -> void:
	music_gain = clampf(music, 0.0, 1.0)
	effects_gain = clampf(effects, 0.0, 1.0)
	for player: AudioStreamPlayer in _players.values():
		player.volume_db = EFFECTS_DB + linear_to_db(effects_gain) if effects_gain > 0.0 else SILENT_DB


func play(sound: StringName) -> void:
	if muted or effects_gain <= 0.0 or not _players.has(sound):
		return
	_players[sound].play()


func stop(sound: StringName) -> void:
	if _players.has(sound):
		_players[sound].stop()


func set_paused(value: bool) -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stream_paused = value
	for player: AudioStreamPlayer in _music:
		player.stream_paused = value


## Effects only. The music carries on across fights.
func stop_all() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stream_paused = false
		player.stop()


func start_music() -> void:
	for player: AudioStreamPlayer in _music:
		player.play()


func stop_music() -> void:
	for player: AudioStreamPlayer in _music:
		player.stream_paused = false
		player.stop()
