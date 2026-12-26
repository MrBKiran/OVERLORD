extends Node2D
## The reactor hall, the lift and the hazard warnings painted on the floor.

const Look = preload("res://src/view/look.gd")
const Art = preload("res://src/view/art.gd")
const Glow = preload("res://src/view/glow.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const Strike = preload("res://src/core/strike.gd")

var state: CombatState
var reduced_motion: bool = false

var _time: int = 0
var _door_open: float = 0.0
var _lights: Glow
var _embers: Array[Vector3] = []   ## x, y, phase of drifting motes.


func _ready() -> void:
	_lights = Glow.new()
	_lights.painter = _draw_lights
	add_child(_lights)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i: int in 46:
		_embers.append(Vector3(rng.randf_range(0.0, 1280.0), rng.randf_range(0.0, 720.0), rng.randf_range(0.0, TAU)))


func reset() -> void:
	_door_open = 0.0
	queue_redraw()
	_lights.queue_redraw()


func advance() -> void:
	_time += 1
	if state.outcome == CombatState.Outcome.VICTORY:
		_door_open = minf(_door_open + 1.0 / 110.0, 1.0)
	queue_redraw()
	_lights.queue_redraw()


func _anim_time() -> float:
	return 0.0 if reduced_motion else float(_time)


func _draw() -> void:
	draw_texture_rect(Art.background(state.stage.number), Art.BACKDROP, false)
	# The lift doors slide apart once the sentry is down.
	if _door_open > 0.0:
		var frame := Rect2(568, 94, 144, 222)
		var half: float = frame.size.x * _door_open * 0.5
		var high := Color(0.35, 0.55, 0.8, 0.95)
		var low := Color(0.95, 0.98, 1.0, 0.95)
		draw_polygon(PackedVector2Array([Vector2(640 - half, frame.position.y), Vector2(640 + half, frame.position.y),
			Vector2(640 + half, frame.end.y), Vector2(640 - half, frame.end.y)]),
			PackedColorArray([high, high, low, low]))
	for strike: Strike in state.strikes:
		if not state.is_over() and strike.is_warned(state.phase_tick):
			for lane: int in strike.lanes:
				_draw_warning(lane, strike)


func _draw_lights(layer: CanvasItem) -> void:
	# Motes rising through the hall.
	for ember: Vector3 in _embers:
		var y: float = fposmod(ember.y - _anim_time() * (0.25 + ember.z * 0.05), 720.0)
		var x: float = ember.x + sin(_anim_time() * 0.012 + ember.z) * 14.0
		var tint: Color = Look.AMBER if state.stage.number == 1 else (
			Color("4dffc0") if state.stage.number == 2 else Color("ff5a7a"))
		Glow.light(layer, Vector2(x, y), 3.5 + ember.z * 0.6, Color(tint, 0.35))
	if _door_open > 0.0:
		Glow.light(layer, Vector2(640, 205), 260.0 * _door_open, Color(0.8, 0.93, 1.0, 0.8 * _door_open))
	for strike: Strike in state.strikes:
		if state.is_over() or not strike.is_warned(state.phase_tick):
			continue
		var progress: float = strike.progress(state.phase_tick)
		var front_y: float = lerpf(Look.FAR_Y, Look.NEAR_Y, progress)
		var color: Color = _color(strike)
		for lane: int in strike.lanes:
			var x: float = Look.floor_x(lane, front_y)
			layer.draw_set_transform(Vector2(x, front_y), 0.0, Vector2(1.0, 0.2))
			Glow.light(layer, Vector2.ZERO, Look.floor_half_width(front_y) * 0.55, Color(color, 0.55))
			layer.draw_set_transform(Vector2.ZERO)


func _color(strike: Strike) -> Color:
	return Look.VIOLET if strike.delayed else Look.AMBER


## Outline, moving stripes or rings, an advancing front and a symbol: the warning
## reads without relying on colour. The front reaches the near edge at impact.
func _draw_warning(lane: int, strike: Strike) -> void:
	var progress: float = strike.progress(state.phase_tick)
	var color: Color = _color(strike)
	var is_pulse: bool = state.phase == CombatState.Phase.FOLLOW_UP and lane == 0 and not strike.delayed
	var area: PackedVector2Array = Look.lane_polygon(lane, Look.FAR_Y, Look.NEAR_Y, 0.04)
	draw_colored_polygon(area, Color(color, 0.08 + 0.14 * progress))

	if strike.delayed:
		_draw_clockwork(lane, color)
	elif is_pulse:
		_draw_rings(lane, area, color)
	else:
		_draw_chevrons(lane, color)

	var front_y: float = lerpf(Look.FAR_Y, Look.NEAR_Y, progress)
	draw_colored_polygon(Look.lane_polygon(lane, Look.FAR_Y, maxf(front_y, Look.FAR_Y + 2.0), 0.04), Color(color, 0.14))
	var band: PackedVector2Array = Look.lane_polygon(lane, maxf(front_y - 16.0, Look.FAR_Y),
		maxf(front_y, Look.FAR_Y + 4.0), 0.04)
	draw_colored_polygon(band, Color(Look.PALE, 0.6))

	var flash: float = 1.0 if reduced_motion else 0.7 + 0.3 * sin(_time * (0.25 + 0.45 * progress))
	Look.outline(self, area, Color(color, flash), 4.0 + 3.0 * progress)

	var y: float = 428.0 if strike.delayed else 452.0
	_draw_hazard_symbol(Vector2(Look.floor_x(lane, y), y), strike, is_pulse, flash)


func _draw_chevrons(lane: int, color: Color) -> void:
	var offset: float = fmod(_anim_time() * 0.02, 1.0)
	for i: int in 7:
		var t: float = (float(i) + offset) / 7.0
		var y: float = lerpf(Look.FAR_Y + 8.0, Look.NEAR_Y - 30.0, t * t)
		var thick: float = 5.0 + 20.0 * t
		var mid: float = Look.floor_x(lane, y + thick * 2.0)
		var half: float = Look.floor_half_width(y) * 0.2
		draw_colored_polygon(PackedVector2Array([
			Vector2(mid - half, y), Vector2(mid, y + thick * 1.6), Vector2(mid + half, y),
			Vector2(mid + half, y + thick), Vector2(mid, y + thick * 2.6), Vector2(mid - half, y + thick)]),
			Color(color, 0.42))


func _draw_rings(lane: int, area: PackedVector2Array, color: Color) -> void:
	var centre := Vector2(Look.floor_x(lane, 540.0), 540.0)
	var offset: float = fmod(_anim_time() * 1.6, 46.0)
	for i: int in 6:
		var r: float = 24.0 + i * 46.0 - offset
		if r < 6.0:
			continue
		var diamond := PackedVector2Array([
			centre + Vector2(0, -r * 1.1), centre + Vector2(r, 0),
			centre + Vector2(0, r * 1.1), centre + Vector2(-r, 0)])
		for edge: int in 4:
			for line: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(
					PackedVector2Array([diamond[edge], diamond[(edge + 1) % 4]]), area):
				draw_polyline(line, Color(color, 0.8), 6.0, true)


## A delayed charge: crossed braces down the lane, unlike any other warning.
func _draw_clockwork(lane: int, color: Color) -> void:
	for i: int in 6:
		var y0: float = lerpf(Look.FAR_Y, Look.NEAR_Y, pow(i / 6.0, 1.5))
		var y1: float = lerpf(Look.FAR_Y, Look.NEAR_Y, pow((i + 1) / 6.0, 1.5))
		for side: int in [-1, 1]:
			draw_line(Vector2(Look.floor_x(lane - 0.42 * side, y0), y0),
				Vector2(Look.floor_x(lane + 0.42 * side, y1), y1), Color(color, 0.45), 3.0, true)


func _draw_hazard_symbol(pos: Vector2, strike: Strike, is_pulse: bool, alpha: float) -> void:
	var color: Color = _color(strike)
	if strike.delayed:
		# A clock face that empties, with the seconds left.
		var left: float = 1.0 - strike.progress(state.phase_tick)
		draw_circle(pos, 34.0, Color(Look.BG_TOP, 0.92))
		draw_arc(pos, 34.0, -PI / 2.0, -PI / 2.0 + TAU * left, 40, Color(color, alpha), 7.0, true)
		var seconds: float = float(strike.at_tick - state.phase_tick) / state.config.TICKS_PER_SECOND
		Look.text(self, pos + Vector2(0, 10), "%.1f" % seconds, 30, Look.PALE, Look.FONT_BOLD)
		return
	var shape: PackedVector2Array
	if is_pulse:
		shape = PackedVector2Array([pos + Vector2(0, -30), pos + Vector2(30, 0), pos + Vector2(0, 30), pos + Vector2(-30, 0)])
	else:
		shape = PackedVector2Array([pos + Vector2(0, -30), pos + Vector2(32, 25), pos + Vector2(-32, 25)])
	draw_colored_polygon(shape, Color(Look.BG_TOP, 0.92))
	Look.outline(self, shape, Color(color, alpha), 4.0)
	draw_rect(Rect2(pos.x - 3, pos.y - 13, 7, 21), Look.PALE)
	draw_rect(Rect2(pos.x - 3, pos.y + 12, 7, 7), Look.PALE)
