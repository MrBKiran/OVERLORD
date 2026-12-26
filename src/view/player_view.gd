extends Node2D
## The runner: a small pale-lit exo-suit seen from behind.

const Look = preload("res://src/view/look.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")

var state: CombatState
var reduced_motion: bool = false

var _time: int = 0
var _x: float = 640.0
var _lean: float = 0.0
var _hurt: int = 0
var _recoil: int = 0
var _trail: Array[float] = []


func reset() -> void:
	_x = 640.0
	_lean = 0.0
	_hurt = 0
	_recoil = 0
	_trail.clear()
	queue_redraw()


func on_event(event: CombatEvent) -> void:
	match event.kind:
		CombatEvent.Kind.STRIKE:
			if event.hit:
				_hurt = 30
		CombatEvent.Kind.SHOT_HIT, CombatEvent.Kind.SHOT_SHIELDED:
			_recoil = 8


func muzzle_position() -> Vector2:
	return Vector2(_x, Look.PLAYER_Y - 66.0)


func advance() -> void:
	_time += 1
	_hurt = maxi(_hurt - 1, 0)
	_recoil = maxi(_recoil - 1, 0)

	# Ease across the lane over the same ticks the rules hold the next step.
	var t: float = 1.0 - float(state.move_lock) / float(state.config.move_ticks)
	var eased: float = 1.0 - pow(1.0 - t, 3.0)
	var from_x: float = Look.floor_x(state.previous_lane, Look.PLAYER_Y)
	var to_x: float = Look.floor_x(state.player_lane, Look.PLAYER_Y)
	var new_x: float = lerpf(from_x, to_x, eased)

	_lean = lerpf(_lean, clampf((new_x - _x) * 0.012, -0.35, 0.35), 0.5)
	_x = new_x
	_trail.push_front(_x)
	if _trail.size() > 7:
		_trail.pop_back()
	queue_redraw()


func _draw() -> void:
	var down: bool = state.outcome == CombatState.Outcome.DEFEAT
	if not reduced_motion:
		for i: int in range(_trail.size() - 1, 0, -1):
			if absf(_trail[i] - _x) > 14.0:
				_draw_body(Vector2(_trail[i], Look.PLAYER_Y), Color(Look.CYAN, 0.22 * (1.0 - float(i) / 7.0)), true)

	var base := Vector2(_x, Look.PLAYER_Y)
	# Ground shadow and the marker that shows which lane counts.
	draw_set_transform(base + Vector2(0, 40), 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, 54.0, Color(0, 0, 0, 0.45))
	draw_arc(Vector2.ZERO, 62.0, 0.0, TAU, 32, Color(Look.CYAN, 0.5), 4.0)
	draw_set_transform(Vector2.ZERO)

	var tint: Color = Look.PALE
	if _hurt > 0 and (reduced_motion or _hurt % 8 < 4):
		tint = Look.DANGER
	if down:
		tint = Look.STEEL_LIGHT
	_draw_body(base, tint, false)


func _draw_body(base: Vector2, tint: Color, ghost: bool) -> void:
	var bob: float = 0.0 if reduced_motion or ghost else sin(_time * 0.09) * 2.5
	var down: bool = state.outcome == CombatState.Outcome.DEFEAT
	var angle: float = 1.35 if down else _lean
	draw_set_transform(base + Vector2(0, bob + (24.0 if down else 0.0) + _recoil * 0.7), angle)
	var dark: Color = tint if ghost else Look.STEEL.lerp(tint, 0.12)
	var mid: Color = tint if ghost else Look.STEEL_LIGHT.lerp(tint, 0.35)

	for side: int in [-1, 1]:
		var s: float = float(side)
		# Legs, then pauldrons.
		draw_colored_polygon(PackedVector2Array([
			Vector2(s * 7, 4), Vector2(s * 22, 6), Vector2(s * 26, 38), Vector2(s * 12, 40)]), dark)
		draw_colored_polygon(PackedVector2Array([
			Vector2(s * 18, -30), Vector2(s * 38, -24), Vector2(s * 36, -4), Vector2(s * 20, -8)]), mid)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-23, -32), Vector2(23, -32), Vector2(16, 10), Vector2(-16, 10)]), mid)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -52), Vector2(12, -52), Vector2(15, -36), Vector2(-15, -36)]), tint)
	# Pulse rifle over the right shoulder.
	draw_rect(Rect2(20, -66, 9, 40), dark)

	if not ghost:
		draw_rect(Rect2(-4, -24, 8, 26), Look.CYAN if not down else Look.STEEL_DARK)
		draw_rect(Rect2(-9, -46, 18, 4), Look.STEEL_DARK)
		if not down:
			var flare: float = 6.0 if reduced_motion else 5.0 + 3.0 * sin(_time * 0.6)
			for side: int in [-1, 1]:
				Look.glow(self, Vector2(side * 9.0, 14.0), 10.0 + flare + absf(_lean) * 30.0, Color(Look.CYAN, 0.9))
			draw_circle(Vector2(24.5, -68), 3.0, Look.CYAN if state.shot_cooldown == 0 else Look.STEEL_EDGE)
	draw_set_transform(Vector2.ZERO)
