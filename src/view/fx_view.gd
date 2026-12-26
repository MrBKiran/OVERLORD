extends Node2D
## Short-lived effects: rail beams, pulse bolts, the Lance, sparks, shockwaves,
## floating numbers and banners. Purely decorative, with its own random numbers.

const Look = preload("res://src/view/look.gd")
const Glow = preload("res://src/view/glow.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")
const PlayerView = preload("res://src/view/player_view.gd")

const BEAM_TICKS := 20
const BOLT_TICKS := 9
const LANCE_TICKS := 22
const BANNER_TICKS := 70

var state: CombatState
var player: PlayerView
var reduced_motion: bool = false
var shake: float = 0.0

var _rng := RandomNumberGenerator.new()
var _sparks: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _bolts: Array[Dictionary] = []
var _lances: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _labels: Array[Dictionary] = []
var _scorches: Array[Dictionary] = []
var _banner: Dictionary = {}
var _flash: int = 0
var _white: float = 0.0
var _time: int = 0
var _death_tick: int = 0
var _lights: Glow
var _words: Node2D
var _vignette: GradientTexture2D


func _ready() -> void:
	_lights = Glow.new()
	_lights.painter = _draw_lights
	add_child(_lights)
	# Words sit above the light so they stay readable.
	_words = Node2D.new()
	_words.draw.connect(_draw_words)
	add_child(_words)

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.82)])
	_vignette = GradientTexture2D.new()
	_vignette.gradient = gradient
	_vignette.width = 256
	_vignette.height = 144
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.5)
	_vignette.fill_to = Vector2(1.08, 1.0)


func reset() -> void:
	_sparks.clear()
	_beams.clear()
	_bolts.clear()
	_lances.clear()
	_rings.clear()
	_labels.clear()
	_scorches.clear()
	_banner = {}
	_flash = 0
	_white = 0.0
	_death_tick = 0
	shake = 0.0
	_redraw()


func on_event(event: CombatEvent) -> void:
	match event.kind:
		CombatEvent.Kind.MOVED:
			var feet := Vector2(Look.floor_x(event.from_lane, Look.FEET_Y), Look.FEET_Y)
			_burst(feet, 12, Look.CYAN, 3.6, -signf(event.lane - event.from_lane))
		CombatEvent.Kind.STRIKE:
			_beams.append({"lane": event.lane, "age": 0})
			var impact := Vector2(Look.floor_x(event.lane, 600.0), 600.0)
			_burst(impact, 42, Look.AMBER, 9.0)
			_burst(impact, 14, Look.PALE, 5.0)
			_ring(impact, 210.0, Look.AMBER, 0.32)
			_scorches.append({"lane": event.lane, "life": 90})
			shake = maxf(shake, 18.0 if event.hit else 8.0)
			if event.hit:
				_flash = 22
				_label(impact + Vector2(0, -190), "HIT", Look.DANGER, 58)
		CombatEvent.Kind.SHOT_HIT:
			if event.lance:
				_lances.append({"from": player.muzzle_position(), "age": 0, "amount": event.amount, "hit": true})
				_land_hit(event.amount, true)
			else:
				_bolts.append({"from": player.muzzle_position(), "age": 0, "hit": true, "amount": event.amount})
		CombatEvent.Kind.SHOT_SHIELDED:
			if event.lance:
				_lances.append({"from": player.muzzle_position(), "age": 0, "amount": 0, "hit": false})
				_land_block()
			else:
				_bolts.append({"from": player.muzzle_position(), "age": 0, "hit": false, "amount": 0})
		CombatEvent.Kind.CHARGE_CANCELLED:
			_label(Vector2(player.muzzle_position().x - 60.0, 470), "charge lost", Look.TEXT_DIM, 20)
		CombatEvent.Kind.NERVE:
			_label(Vector2(player.muzzle_position().x - 60.0, 430), "+1 NERVE", Look.GOLD, 30)
		CombatEvent.Kind.BAITED:
			_say("BAITED", "It covered the wrong side. Longer opening, +1 Nerve.", Look.GOLD)
			_white = 0.35
		CombatEvent.Kind.SHELL_CLOSED:
			_say("SECOND SHELL", "Break it to reach the core. The Lance bites deepest.", Look.VIOLET)
			_ring(Look.CORE_POS, 260.0, Look.VIOLET, 1.0)
			shake = maxf(shake, 10.0)
		CombatEvent.Kind.SHELL_BROKEN:
			_say("SHELL BROKEN", "The core is bare.", Look.CYAN)
			_burst(Look.CORE_POS, 80, Look.VIOLET, 11.0)
			_burst(Look.CORE_POS, 30, Look.PALE, 7.0)
			_ring(Look.CORE_POS, 380.0, Look.PALE, 1.0)
			_white = 0.4
			shake = maxf(shake, 16.0)
		CombatEvent.Kind.FIGHT_ENDED:
			shake = 22.0
			if event.hit:
				_white = 0.7


func advance() -> void:
	_time += 1
	_flash = maxi(_flash - 1, 0)
	_white = maxf(_white - 0.03, 0.0)
	shake = 0.0 if reduced_motion else maxf(shake * 0.86 - 0.15, 0.0)

	for list: Array in [_beams, _bolts, _lances, _rings]:
		for item: Dictionary in list:
			item["age"] += 1
	_beams = _beams.filter(func(b: Dictionary) -> bool: return b["age"] < BEAM_TICKS)
	for bolt: Dictionary in _bolts:
		if bolt["age"] == BOLT_TICKS:
			if bolt["hit"]:
				_land_hit(bolt["amount"], false)
			else:
				_land_block()
	_bolts = _bolts.filter(func(b: Dictionary) -> bool: return b["age"] < BOLT_TICKS)
	_lances = _lances.filter(func(b: Dictionary) -> bool: return b["age"] < LANCE_TICKS)
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r["age"] < 24)

	for spark: Dictionary in _sparks:
		spark["pos"] += spark["vel"]
		spark["vel"] = spark["vel"] * 0.93 + Vector2(0, spark["gravity"])
		spark["life"] -= 1
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["life"] > 0)

	for label: Dictionary in _labels:
		label["pos"] += Vector2(0, -0.9)
		label["life"] -= 1
	_labels = _labels.filter(func(l: Dictionary) -> bool: return l["life"] > 0)
	for scorch: Dictionary in _scorches:
		scorch["life"] -= 1
	_scorches = _scorches.filter(func(s: Dictionary) -> bool: return s["life"] > 0)

	if not _banner.is_empty():
		_banner["age"] += 1
		if _banner["age"] >= BANNER_TICKS:
			_banner = {}

	# Steam from the open vents.
	if state.is_core_exposed() and _time % (10 if reduced_motion else 3) == 0:
		var side: float = -1.0 if _rng.randf() < 0.5 else 1.0
		_sparks.append({
			"pos": Look.CORE_POS + Vector2(side * _rng.randf_range(46, 90), _rng.randf_range(-24, 40)),
			"vel": Vector2(side * _rng.randf_range(1.2, 3.4), _rng.randf_range(-2.6, -0.8)),
			"color": Color(0.7, 0.85, 1.0, 0.3), "life": 30, "size": _rng.randf_range(10, 24), "gravity": -0.05,
		})

	if state.outcome == CombatState.Outcome.VICTORY:
		_death_tick += 1
		if _death_tick < 130 and _death_tick % 9 == 0:
			var at: Vector2 = Look.CORE_POS + Vector2(_rng.randf_range(-170, 170), _rng.randf_range(-70, 100))
			_burst(at, 30, Look.AMBER, 9.0)
			_burst(at, 10, Look.PALE, 5.0)
			_ring(at, _rng.randf_range(90, 180), Look.AMBER, 1.0)
			shake = 0.0 if reduced_motion else 11.0
		if _death_tick == 130:
			_ring(Look.CORE_POS, 700.0, Look.PALE, 1.0)
			_burst(Look.CORE_POS, 120, Look.AMBER, 15.0)
			_white = 0.8
			shake = 0.0 if reduced_motion else 24.0
	_redraw()


func _redraw() -> void:
	queue_redraw()
	if _lights != null:
		_lights.queue_redraw()
		_words.queue_redraw()


func _land_hit(amount: int, lance: bool) -> void:
	var at: Vector2 = Look.CORE_POS
	_burst(at, 60 if lance else 20, Look.CYAN, 11.0 if lance else 6.5)
	if lance:
		_burst(at, 30, Look.GOLD, 8.0)
		_ring(at, 240.0, Look.CYAN, 1.0)
	_label(at + Vector2(_rng.randf_range(70, 120), -4), "-%d" % amount, Look.GOLD if lance else Look.PALE,
		52 if lance else 34)
	shake = maxf(shake, 14.0 if lance else 4.0)


func _land_block() -> void:
	_burst(Look.CORE_POS + Vector2(0, 62), 14, Look.STEEL_EDGE, 4.5)
	_label(Look.CORE_POS + Vector2(110, 46), "BLOCKED", Look.TEXT_DIM, 24)


func _burst(at: Vector2, count: int, color: Color, speed: float, bias_x: float = 0.0) -> void:
	if reduced_motion:
		count = ceili(count / 3.0)
	for i: int in count:
		var vel: Vector2 = Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(speed * 0.3, speed)
		vel.x += bias_x * speed * 0.6
		_sparks.append({
			"pos": at, "vel": vel, "color": color, "life": _rng.randi_range(16, 40),
			"size": _rng.randf_range(3.0, 7.0), "gravity": 0.17,
		})


func _ring(at: Vector2, radius: float, color: Color, squash: float) -> void:
	if not reduced_motion:
		_rings.append({"pos": at, "radius": radius, "color": color, "squash": squash, "age": 0})


func _label(at: Vector2, content: String, color: Color, size: int) -> void:
	_labels.append({"pos": at, "text": content, "color": color, "size": size, "life": 44})


func _say(title: String, detail: String, color: Color) -> void:
	_banner = {"title": title, "detail": detail, "color": color, "age": 0}


func _draw() -> void:
	for scorch: Dictionary in _scorches:
		var x: float = Look.floor_x(scorch["lane"], 604.0)
		draw_set_transform(Vector2(x, 604.0), 0.0, Vector2(1.0, 0.3))
		Glow.light(self, Vector2.ZERO, 130.0, Color(0, 0, 0, 0.75 * minf(scorch["life"] / 40.0, 1.0)))
		draw_set_transform(Vector2.ZERO)
	draw_texture_rect(_vignette, Rect2(-40, -40, 1360, 800), false)


func _draw_lights(layer: CanvasItem) -> void:
	for scorch: Dictionary in _scorches:
		var x: float = Look.floor_x(scorch["lane"], 604.0)
		var heat: float = clampf((scorch["life"] - 40) / 50.0, 0.0, 1.0)
		layer.draw_set_transform(Vector2(x, 604.0), 0.0, Vector2(1.0, 0.3))
		Glow.light(layer, Vector2.ZERO, 110.0, Color(1.0, 0.35, 0.08, 0.8 * heat))
		layer.draw_set_transform(Vector2.ZERO)

	for beam: Dictionary in _beams:
		_draw_rail(layer, beam["lane"], 1.0 - float(beam["age"]) / BEAM_TICKS)

	for bolt: Dictionary in _bolts:
		var t: float = float(bolt["age"]) / BOLT_TICKS
		var target: Vector2 = Look.CORE_POS if bolt["hit"] else Look.CORE_POS + Vector2(0, 62)
		var head: Vector2 = (bolt["from"] as Vector2).lerp(target, t)
		var tail: Vector2 = (bolt["from"] as Vector2).lerp(target, maxf(t - 0.35, 0.0))
		layer.draw_line(tail, head, Color(Look.CYAN, 0.5), 13.0, true)
		layer.draw_line(tail, head, Look.PALE, 4.0, true)
		Glow.light(layer, head, 34.0, Color(Look.CYAN, 1.0))

	for lance: Dictionary in _lances:
		_draw_lance(layer, lance)

	for ring: Dictionary in _rings:
		var t: float = ring["age"] / 24.0
		layer.draw_set_transform(ring["pos"], 0.0, Vector2(1.0, ring["squash"]))
		layer.draw_arc(Vector2.ZERO, ring["radius"] * (1.0 - pow(1.0 - t, 2.0)), 0.0, TAU, 64,
			Color(ring["color"], 1.0 - t), 11.0 * (1.0 - t) + 1.0, true)
		layer.draw_set_transform(Vector2.ZERO)

	for spark: Dictionary in _sparks:
		var color: Color = spark["color"]
		var fade: float = minf(spark["life"] / 16.0, 1.0)
		var vel: Vector2 = spark["vel"]
		var at: Vector2 = spark["pos"]
		if spark["gravity"] > 0.0:
			layer.draw_line(at - vel * 2.0, at, Color(color, color.a * fade), spark["size"] * 0.45, true)
		Glow.light(layer, at, spark["size"] * 1.7, Color(color, color.a * fade))

	if _white > 0.0:
		var amount: float = _white * (0.25 if reduced_motion else 1.0)
		layer.draw_rect(Rect2(-40, -40, 1360, 800), Color(0.8, 0.9, 1.0, amount * 0.26))


## The sentry's rail shot: a thick beam, a white core and arcs along it.
func _draw_rail(layer: CanvasItem, lane: int, fade: float) -> void:
	var from: Vector2 = Look.cannon_pos(lane)
	var to := Vector2(Look.floor_x(lane, 606.0), 606.0)
	layer.draw_colored_polygon(Look.lane_polygon(lane), Color(Look.AMBER, 0.2 * fade * (0.4 if reduced_motion else 1.0)))
	for pass_info: Array in [[96.0, Color(Look.DANGER, 0.28)], [54.0, Color(Look.AMBER, 0.6)], [22.0, Color(1, 0.9, 0.75, 1.0)]]:
		var width: float = pass_info[0] * fade
		var side: Vector2 = (to - from).orthogonal().normalized()
		var color: Color = pass_info[1]
		layer.draw_colored_polygon(PackedVector2Array([
			from + side * width * 0.18, to + side * width * 0.5, to - side * width * 0.5, from - side * width * 0.18]),
			Color(color, color.a * fade))
	if not reduced_motion:
		for strand: int in 2:
			var points := PackedVector2Array()
			for i: int in 9:
				var t: float = i / 8.0
				var wobble: float = 0.0 if i == 0 or i == 8 else _rng.randf_range(-26.0, 26.0) * fade
				points.append(from.lerp(to, t) + Vector2(wobble, 0))
			layer.draw_polyline(points, Color(Look.PALE, 0.8 * fade), 2.0, true)
	Glow.light(layer, from, 90.0 * fade, Color(Look.AMBER, 1.0))
	Glow.light(layer, to, 170.0 * fade, Color(Look.AMBER, 0.95))


func _draw_lance(layer: CanvasItem, lance: Dictionary) -> void:
	var fade: float = 1.0 - float(lance["age"]) / LANCE_TICKS
	var from: Vector2 = lance["from"]
	var to: Vector2 = Look.CORE_POS if lance["hit"] else Look.CORE_POS + Vector2(0, 62)
	var strong: bool = lance["amount"] > 4
	var color: Color = Look.GOLD if strong else Look.CYAN
	var width: float = (30.0 + lance["amount"] * 4.0) * fade
	layer.draw_line(from, to, Color(color, 0.35 * fade), width * 2.0, true)
	layer.draw_line(from, to, Color(color, 0.85 * fade), width, true)
	layer.draw_line(from, to, Color(1, 1, 1, fade), width * 0.34, true)
	Glow.light(layer, from, 90.0 * fade, Color(color, 1.0))
	Glow.light(layer, to, 190.0 * fade, Color(color, 0.95))
	if not reduced_motion:
		var side: Vector2 = (to - from).orthogonal().normalized()
		for i: int in 7:
			var t: float = fposmod(i / 7.0 + lance["age"] * 0.07, 1.0)
			var at: Vector2 = from.lerp(to, t)
			layer.draw_line(at - side * width * (0.7 + t), at + side * width * (0.7 + t), Color(color, 0.7 * fade), 3.0, true)


func _draw_words() -> void:
	for label: Dictionary in _labels:
		var pop: float = 1.0 + maxf(label["life"] - 36, 0) * 0.06
		Look.text(_words, label["pos"], label["text"], int(label["size"] * pop),
			Color(label["color"], minf(label["life"] / 14.0, 1.0)), Look.FONT_BOLD)

	if not _banner.is_empty():
		var age: int = _banner["age"]
		var alpha: float = minf(minf(age / 6.0, (BANNER_TICKS - age) / 14.0), 1.0)
		var slide: float = 0.0 if reduced_motion else maxf(8.0 - age, 0.0) * 24.0
		var color: Color = _banner["color"]
		_words.draw_rect(Rect2(240 - slide, 396, 800, 70), Color(0.02, 0.03, 0.06, 0.72 * alpha))
		_words.draw_rect(Rect2(240 - slide, 396, 800, 2), Color(color, alpha))
		_words.draw_rect(Rect2(240 + slide, 464, 800, 2), Color(color, alpha))
		Look.text(_words, Vector2(640 - slide, 434), _banner["title"], 34, Color(color, alpha), Look.FONT_TITLE)
		Look.text(_words, Vector2(640 + slide, 458), _banner["detail"], 20, Color(Look.PALE, alpha))

	if _flash > 0:
		var amount: float = float(_flash) / 22.0 * (0.4 if reduced_motion else 1.0)
		for i: int in 5:
			_words.draw_rect(Rect2(-40, -40, 1360, 800).grow(-i * 20.0), Color(Look.DANGER, 0.2 * amount), false, 42.0)
