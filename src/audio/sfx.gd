extends Node
## Small synthesised sound effects, built at start-up. No audio files.

const RATE := 22050

var muted: bool = false

var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	# name: [seconds, start Hz, end Hz, noise mix, volume, fade shape]
	_add(&"warn_opening", 0.70, 180.0, 420.0, 0.05, 0.32, 0.2)
	_add(&"warn_left", 0.60, 250.0, 620.0, 0.05, 0.32, 0.2)
	_add(&"warn_right", 0.60, 250.0, 620.0, 0.05, 0.32, 0.2)
	_add(&"warn_pulse", 0.60, 520.0, 190.0, 0.05, 0.36, 0.2)
	_add(&"strike", 0.34, 130.0, 46.0, 0.55, 0.65, 2.0)
	_add(&"hurt", 0.36, 300.0, 70.0, 0.25, 0.60, 1.5)
	_add(&"dodge", 0.11, 700.0, 260.0, 0.65, 0.22, 1.5)
	_add(&"shot", 0.13, 1150.0, 380.0, 0.08, 0.30, 1.5)
	_add(&"core_hit", 0.20, 900.0, 1500.0, 0.20, 0.34, 2.0)
	_add(&"shield", 0.16, 240.0, 215.0, 0.10, 0.40, 2.5)
	_add(&"vent", 0.55, 90.0, 90.0, 0.92, 0.20, 1.2)
	_add(&"victory", 0.90, 330.0, 990.0, 0.02, 0.40, 0.8)
	_add(&"defeat", 1.00, 260.0, 40.0, 0.18, 0.50, 0.8)


func _exit_tree() -> void:
	stop_all()


## Panned cues help tell a left sweep from a right sweep by ear.
func play(sound: StringName) -> void:
	if muted or not _players.has(sound):
		return
	_players[sound].play()


func set_paused(value: bool) -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stream_paused = value


func stop_all() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stream_paused = false
		player.stop()


func _add(sound: StringName, seconds: float, from_hz: float, to_hz: float, noise: float,
		volume: float, fade: float) -> void:
	var pan: float = 0.0
	if sound == &"warn_left":
		pan = -0.8
	elif sound == &"warn_right":
		pan = 0.8
	var player := AudioStreamPlayer.new()
	player.stream = _synth(seconds, from_hz, to_hz, noise, volume, fade, pan)
	add_child(player)
	_players[sound] = player


func _synth(seconds: float, from_hz: float, to_hz: float, noise: float, volume: float,
		fade: float, pan: float) -> AudioStreamWAV:
	var frames: int = int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(frames * 4)
	var phase: float = 0.0
	var held_noise: float = 0.0
	for i: int in frames:
		var t: float = float(i) / frames
		phase += TAU * lerpf(from_hz, to_hz, t) / RATE
		if i % 3 == 0:
			held_noise = _rng.randf_range(-1.0, 1.0)
		var tone: float = sin(phase) * 0.8 + signf(sin(phase)) * 0.2
		var envelope: float = pow(1.0 - t, fade) * minf(i / (RATE * 0.005), 1.0)
		var value: float = lerpf(tone, held_noise, noise) * envelope * volume
		data.encode_s16(i * 4, int(clampf(value * minf(1.0 - pan, 1.0), -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, int(clampf(value * minf(1.0 + pan, 1.0), -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = true
	stream.data = data
	return stream
