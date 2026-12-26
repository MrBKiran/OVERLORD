extends Node2D
## Reactor background, the three-lane floor and the hazard warnings on it.

const Look = preload("res://src/view/look.gd")
const CombatState = preload("res://src/core/combat_state.gd")

var state: CombatState
var reduced_motion: bool = false

var _time: int = 0
var _door_open: float = 0.0


func reset() -> void:
	_door_open = 0.0
	queue_redraw()


func advance() -> void:
	_time += 1
	if state.outcome == CombatState.Outcome.VICTORY:
		_door_open = minf(_door_open + 1.0 / 90.0, 1.0)
	queue_redraw()


func _draw() -> void:
	_draw_backdrop()
	_draw_floor()
	var lane: Variant = state.threatened_lane()
	if lane != null:
		_draw_warning(lane)


func _anim_time() -> float:
	return 0.0 if reduced_motion else float(_time)


func _draw_backdrop() -> void:
	# Extends past the screen so screen shake never shows an edge.
	draw_polygon(
		PackedVector2Array([Vector2(-40, -40), Vector2(1320, -40), Vector2(1320, 760), Vector2(-40, 760)]),
		PackedColorArray([Look.BG_TOP, Look.BG_TOP, Look.BG_BOTTOM, Look.BG_BOTTOM]))

	# Coolant conduits on both walls, with slow pulses climbing them.
	for side: int in [-1, 1]:
		for i: int in 4:
			var x: float = 640.0 + side * (400.0 + i * 68.0)
			var width: float = 26.0 - i * 3.0
			draw_rect(Rect2(x - width * 0.5, -40, width, 420 + i * 70), Look.STEEL_DARK)
			draw_line(Vector2(x - width * 0.5, -40), Vector2(x - width * 0.5, 380 + i * 70), Look.STEEL, 2.0)
			for band: int in 5:
				var by: float = 40.0 + band * 74.0 + i * 11.0
				draw_rect(Rect2(x - width * 0.5 - 3, by, width + 6, 7), Look.STEEL)
			var pulse_y: float = 420.0 - fmod(_anim_time() * (1.2 + i * 0.3) + i * 130.0 + (side + 1) * 90.0, 460.0)
			Look.glow(self, Vector2(x, pulse_y), 18.0, Color(Look.AMBER_DEEP, 0.9))

	# Reactor rings turning behind the sentry.
	var hub := Vector2(640, 196)
	Look.glow(self, hub, 250.0, Color(Look.AMBER_DEEP, 0.55))
	for ring: int in 3:
		var radius: float = 148.0 + ring * 38.0
		var spin: float = _anim_time() * 0.004 * (1 if ring % 2 == 0 else -1)
		for seg: int in 10:
			var start: float = spin + TAU * seg / 10.0
			draw_arc(hub, radius, start, start + TAU / 16.0, 12, Color(Look.STEEL, 0.85 - ring * 0.2), 9.0 - ring * 2.0)

	_draw_lift()


## The last way out, behind the sentry. It opens on victory.
func _draw_lift() -> void:
	var frame := Rect2(566, 92, 148, 226)
	draw_rect(frame.grow(10), Look.STEEL_DARK)
	draw_rect(frame, Color("0a0f18"))
	if _door_open > 0.0:
		draw_rect(frame, Color(Look.PALE, 0.55 * _door_open))
	var leaf: float = frame.size.x * 0.5 * (1.0 - _door_open * 0.92)
	for x: float in [frame.position.x, frame.end.x - leaf]:
		draw_rect(Rect2(x, frame.position.y, leaf, frame.size.y), Look.STEEL_DARK)
		draw_rect(Rect2(x, frame.position.y, leaf, frame.size.y), Look.STEEL, false, 2.0)


func _draw_floor() -> void:
	var outer := PackedVector2Array([
		Vector2(Look.floor_x(-1.72, Look.FAR_Y - 10), Look.FAR_Y - 10),
		Vector2(Look.floor_x(1.72, Look.FAR_Y - 10), Look.FAR_Y - 10),
		Vector2(Look.floor_x(1.72, Look.SIZE.y + 40), Look.SIZE.y + 40),
		Vector2(Look.floor_x(-1.72, Look.SIZE.y + 40), Look.SIZE.y + 40),
	])
	Look.plate(self, outer, Look.STEEL_DARK, Look.STEEL)

	for lane: int in [-1, 0, 1]:
		var shade: Color = Color("202a3a") if lane == 0 else Color("1c2534")
		draw_colored_polygon(Look.lane_polygon(lane), shade)

	# Deck plates, closer together toward the far end.
	for i: int in 9:
		var t: float = pow(float(i) / 8.0, 1.6)
		var y: float = lerpf(Look.FAR_Y, Look.NEAR_Y, t)
		draw_line(Vector2(Look.floor_x(-1.5, y), y), Vector2(Look.floor_x(1.5, y), y), Color(Look.STEEL_LIGHT, 0.35), 1.5)

	for edge: float in [-1.5, -0.5, 0.5, 1.5]:
		draw_line(Vector2(Look.floor_x(edge, Look.FAR_Y), Look.FAR_Y),
			Vector2(Look.floor_x(edge, Look.NEAR_Y), Look.NEAR_Y), Color(Look.STEEL_EDGE, 0.8), 3.0, true)

	# Hazard chevrons along the far and near lips.
	for i: int in 18:
		var a: float = -1.5 + i / 6.0
		if i % 2 == 0:
			for band: Array in [[Look.FAR_Y - 9.0, Look.FAR_Y - 1.0], [Look.NEAR_Y + 2.0, Look.NEAR_Y + 14.0]]:
				draw_colored_polygon(PackedVector2Array([
					Vector2(Look.floor_x(a, band[0]), band[0]),
					Vector2(Look.floor_x(a + 1.0 / 6.0, band[0]), band[0]),
					Vector2(Look.floor_x(a + 1.0 / 6.0, band[1]), band[1]),
					Vector2(Look.floor_x(a, band[1]), band[1]),
				]), Color(Look.AMBER_DEEP, 0.8))

	for lane: int in [-1, 0, 1]:
		var label: String = ["LEFT", "CENTRE", "RIGHT"][lane + 1]
		Look.text(self, Vector2(Look.floor_x(lane, 654), 654), label, 13, Color(Look.TEXT_DIM, 0.55))


## Outline, moving stripes, an advancing front and a symbol: the warning reads
## without relying on colour. The front reaches the near edge at impact.
func _draw_warning(lane: int) -> void:
	var progress: float = state.phase_progress()
	var is_pulse: bool = state.phase == CombatState.Phase.FOLLOW_UP and lane == 0
	var area: PackedVector2Array = Look.lane_polygon(lane)
	draw_colored_polygon(area, Color(Look.AMBER, 0.10 + 0.14 * progress))

	if is_pulse:
		_draw_rings(lane, area)
	else:
		_draw_stripes(area)

	# The travelling front.
	var front_y: float = lerpf(Look.FAR_Y, Look.NEAR_Y, progress)
	draw_colored_polygon(Look.lane_polygon(lane, Look.FAR_Y, front_y), Color(Look.AMBER, 0.16))
	var band: PackedVector2Array = Look.lane_polygon(lane, maxf(front_y - 26.0, Look.FAR_Y), maxf(front_y, Look.FAR_Y + 4.0))
	draw_colored_polygon(band, Color(Look.PALE, 0.55))

	var flash: float = 1.0 if reduced_motion else 0.65 + 0.35 * sin(_time * (0.25 + 0.45 * progress))
	Look.outline(self, area, Color(Look.AMBER, flash), 5.0 + 3.0 * progress)

	var symbol := Vector2(Look.floor_x(lane, 440), 440)
	_draw_hazard_symbol(symbol, is_pulse, flash)


func _draw_stripes(area: PackedVector2Array) -> void:
	var offset: float = fmod(_anim_time() * 2.2, 64.0)
	var y: float = Look.FAR_Y - 64.0 + offset
	while y < Look.NEAR_Y + 200.0:
		var stripe := PackedVector2Array([
			Vector2(0, y), Vector2(Look.SIZE.x, y - 190.0),
			Vector2(Look.SIZE.x, y - 164.0), Vector2(0, y + 26.0),
		])
		for part: PackedVector2Array in Geometry2D.intersect_polygons(stripe, area):
			if part.size() >= 3 and not Geometry2D.triangulate_polygon(part).is_empty():
				draw_colored_polygon(part, Color(Look.AMBER_DEEP, 0.55))
		y += 64.0


func _draw_rings(lane: int, area: PackedVector2Array) -> void:
	var centre_y: float = Look.PLAYER_Y - 30.0
	var centre := Vector2(Look.floor_x(lane, centre_y), centre_y)
	var offset: float = fmod(_anim_time() * 1.6, 46.0)
	for i: int in 6:
		var r: float = 24.0 + i * 46.0 - offset
		if r < 6.0:
			continue
		var diamond := PackedVector2Array([
			centre + Vector2(0, -r * 1.1), centre + Vector2(r, 0),
			centre + Vector2(0, r * 1.1), centre + Vector2(-r, 0),
		])
		for edge: int in 4:
			var clipped: Array[PackedVector2Array] = Geometry2D.intersect_polyline_with_polygon(
				PackedVector2Array([diamond[edge], diamond[(edge + 1) % 4]]), area)
			for line: PackedVector2Array in clipped:
				draw_polyline(line, Color(Look.AMBER, 0.75), 7.0, true)


func _draw_hazard_symbol(pos: Vector2, is_pulse: bool, alpha: float) -> void:
	var shape: PackedVector2Array
	if is_pulse:
		shape = PackedVector2Array([pos + Vector2(0, -34), pos + Vector2(34, 0), pos + Vector2(0, 34), pos + Vector2(-34, 0)])
	else:
		shape = PackedVector2Array([pos + Vector2(0, -34), pos + Vector2(36, 28), pos + Vector2(-36, 28)])
	draw_colored_polygon(shape, Color(Look.BG_TOP, 0.92))
	Look.outline(self, shape, Color(Look.AMBER, alpha), 4.0)
	draw_rect(Rect2(pos.x - 4, pos.y - 15, 8, 23), Look.PALE)
	draw_rect(Rect2(pos.x - 4, pos.y + 13, 8, 8), Look.PALE)
