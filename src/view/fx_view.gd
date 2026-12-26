extends Node2D
## Short-lived effects: rail beams, pulse bolts, sparks, vent steam and numbers.
## Purely decorative. Uses its own random generator.

const Look = preload("res://src/view/look.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")
const PlayerView = preload("res://src/view/player_view.gd")

const BEAM_TICKS := 16
const BOLT_TICKS := 9

var state: CombatState
var player: PlayerView
var reduced_motion: bool = false
var shake: float = 0.0

var _rng := RandomNumberGenerator.new()
var _sparks: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _bolts: Array[Dictionary] = []
var _labels: Array[Dictionary] = []
var _flash: int = 0
var _time: int = 0
var _death_tick: int = 0


func reset() -> void:
	_sparks.clear()
	_beams.clear()
	_bolts.clear()
	_labels.clear()
	_flash = 0
	_death_tick = 0
	shake = 0.0
	queue_redraw()


func on_event(event: CombatEvent) -> void:
	match event.kind:
		CombatEvent.Kind.MOVED:
			var feet := Vector2(Look.floor_x(event.from_lane, Look.PLAYER_Y), Look.PLAYER_Y + 34.0)
			_burst(feet, 10, Look.CYAN, 3.2, -signf(event.lane - event.from_lane))
		CombatEvent.Kind.STRIKE:
			_beams.append({"lane": event.lane, "age": 0})
			var impact := Vector2(Look.floor_x(event.lane, Look.PLAYER_Y), Look.PLAYER_Y + 20.0)
			_burst(impact, 30, Look.AMBER, 7.0)
			shake = maxf(shake, 16.0 if event.hit else 6.0)
			if event.hit:
				_flash = 18
				_label(impact + Vector2(0, -100), "HIT", Look.DANGER, 36)
			else:
				_label(Vector2(player.muzzle_position().x, Look.PLAYER_Y - 96.0), "CLEAR", Look.CYAN, 20)
		CombatEvent.Kind.SHOT_HIT:
			_bolts.append({"from": player.muzzle_position(), "age": 0, "hit": true})
		CombatEvent.Kind.SHOT_SHIELDED:
			_bolts.append({"from": player.muzzle_position(), "age": 0, "hit": false})
		CombatEvent.Kind.FIGHT_ENDED:
			shake = 20.0


func advance() -> void:
	_time += 1
	_flash = maxi(_flash - 1, 0)
	shake = 0.0 if reduced_motion else maxf(shake * 0.86 - 0.15, 0.0)

	for beam: Dictionary in _beams:
		beam["age"] += 1
	_beams = _beams.filter(func(b: Dictionary) -> bool: return b["age"] < BEAM_TICKS)

	for bolt: Dictionary in _bolts:
		bolt["age"] += 1
		if bolt["age"] == BOLT_TICKS:
			_land_bolt(bolt["hit"])
	_bolts = _bolts.filter(func(b: Dictionary) -> bool: return b["age"] < BOLT_TICKS)

	for spark: Dictionary in _sparks:
		spark["pos"] += spark["vel"]
		spark["vel"] = spark["vel"] * 0.93 + Vector2(0, spark["gravity"])
		spark["life"] -= 1
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["life"] > 0)

	for label: Dictionary in _labels:
		label["pos"] += Vector2(0, -0.8)
		label["life"] -= 1
	_labels = _labels.filter(func(l: Dictionary) -> bool: return l["life"] > 0)

	if state.is_core_exposed() and _time % (10 if reduced_motion else 3) == 0:
		var side: float = -1.0 if _rng.randf() < 0.5 else 1.0
		_sparks.append({
			"pos": Look.CORE_POS + Vector2(side * _rng.randf_range(40, 70), _rng.randf_range(-20, 30)),
			"vel": Vector2(side * _rng.randf_range(1.0, 3.0), _rng.randf_range(-2.4, -0.8)),
			"color": Color(Look.PALE, 0.35), "life": 26, "size": _rng.randf_range(4, 9), "gravity": -0.04,
		})

	if state.outcome == CombatState.Outcome.VICTORY:
		_death_tick += 1
		if _death_tick < 80 and _death_tick % 9 == 0:
			var at: Vector2 = Look.CORE_POS + Vector2(_rng.randf_range(-130, 130), _rng.randf_range(-60, 90))
			_burst(at, 26, Look.AMBER, 8.0)
			_burst(at, 8, Look.PALE, 4.0)
			shake = 0.0 if reduced_motion else 9.0
	queue_redraw()


func _land_bolt(hit: bool) -> void:
	if hit:
		_burst(Look.CORE_POS, 22, Look.CYAN, 6.5)
		_label(Look.CORE_POS + Vector2(_rng.randf_range(62, 100), -10), "-%d" % state.config.shot_damage, Look.PALE, 30)
		shake = maxf(shake, 4.0)
	else:
		_burst(Look.CORE_POS + Vector2(0, 58), 9, Look.STEEL_EDGE, 3.5)
		_label(Look.CORE_POS + Vector2(96, 40), "SHIELDED", Look.TEXT_DIM, 20)


func _burst(at: Vector2, count: int, color: Color, speed: float, bias_x: float = 0.0) -> void:
	if reduced_motion:
		count = ceili(count / 3.0)
	for i: int in count:
		var vel: Vector2 = Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(speed * 0.3, speed)
		vel.x += bias_x * speed * 0.6
		_sparks.append({
			"pos": at, "vel": vel, "color": color, "life": _rng.randi_range(14, 34),
			"size": _rng.randf_range(2.0, 4.5), "gravity": 0.16,
		})


func _label(at: Vector2, content: String, color: Color, size: int) -> void:
	_labels.append({"pos": at, "text": content, "color": color, "size": size, "life": 36})


func _draw() -> void:
	for beam: Dictionary in _beams:
		var fade: float = 1.0 - float(beam["age"]) / BEAM_TICKS
		var lane: int = beam["lane"]
		var from: Vector2 = Look.cannon_pos(lane)
		var to := Vector2(Look.floor_x(lane, Look.PLAYER_Y + 30.0), Look.PLAYER_Y + 30.0)
		draw_colored_polygon(Look.lane_polygon(lane), Color(Look.PALE, 0.28 * fade * (0.4 if reduced_motion else 1.0)))
		draw_line(from, to, Color(Look.DANGER, 0.45 * fade), 64.0 * fade, true)
		draw_line(from, to, Color(Look.AMBER, 0.9 * fade), 30.0 * fade, true)
		draw_line(from, to, Color(Look.PALE, fade), 10.0 * fade, true)
		Look.glow(self, to, 100.0 * fade, Color(Look.AMBER, 1.0))

	for bolt: Dictionary in _bolts:
		var t: float = float(bolt["age"]) / BOLT_TICKS
		var target: Vector2 = Look.CORE_POS if bolt["hit"] else Look.CORE_POS + Vector2(0, 62)
		var head: Vector2 = (bolt["from"] as Vector2).lerp(target, t)
		var tail: Vector2 = (bolt["from"] as Vector2).lerp(target, maxf(t - 0.35, 0.0))
		draw_line(tail, head, Color(Look.CYAN, 0.45), 14.0, true)
		draw_line(tail, head, Look.PALE, 5.0, true)
		Look.glow(self, head, 26.0, Color(Look.CYAN, 1.0))

	for spark: Dictionary in _sparks:
		var color: Color = spark["color"]
		var size: float = spark["size"]
		draw_rect(Rect2(spark["pos"] - Vector2(size, size) * 0.5, Vector2(size, size)),
			Color(color, color.a * minf(spark["life"] / 14.0, 1.0)))

	for label: Dictionary in _labels:
		Look.text(self, label["pos"], label["text"], label["size"],
			Color(label["color"], minf(label["life"] / 12.0, 1.0)))

	if _flash > 0:
		var amount: float = float(_flash) / 18.0 * (0.4 if reduced_motion else 1.0)
		for i: int in 4:
			draw_rect(Rect2(-40, -40, 1360, 800).grow(-i * 16.0), Color(Look.DANGER, 0.22 * amount), false, 34.0)
