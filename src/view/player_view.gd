extends Node2D
## The runner's exo-suit, its Lance charge and its Nerve.

const Look = preload("res://src/view/look.gd")
const Art = preload("res://src/view/art.gd")
const Glow = preload("res://src/view/glow.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")

## Where the rifle tip is, relative to the middle of the suit.
const RIFLE := Vector2(60.0, 446.0)

var state: CombatState
var reduced_motion: bool = false

var _time: int = 0
var _x: float = 640.0
var _dash: int = 0          ## Signed ticks of dash pose left.
var _hurt: int = 0
var _recoil: int = 0
var _nerve_pop: int = 0
var _trail: Array[float] = []
var _lights: Glow


func _ready() -> void:
	_lights = Glow.new()
	_lights.painter = _draw_lights
	add_child(_lights)


func reset() -> void:
	_x = 640.0
	_dash = 0
	_hurt = 0
	_recoil = 0
	_nerve_pop = 0
	_trail.clear()
	queue_redraw()
	_lights.queue_redraw()


func on_event(event: CombatEvent) -> void:
	match event.kind:
		CombatEvent.Kind.STRIKE:
			if event.hit:
				_hurt = 34
		CombatEvent.Kind.MOVED:
			_dash = signi(event.lane - event.from_lane) * 9
		CombatEvent.Kind.SHOT_HIT, CombatEvent.Kind.SHOT_SHIELDED:
			_recoil = 14 if event.lance else 7
		CombatEvent.Kind.NERVE:
			_nerve_pop = 24


func muzzle_position() -> Vector2:
	return Vector2(_x + RIFLE.x, RIFLE.y)


func advance() -> void:
	_time += 1
	_hurt = maxi(_hurt - 1, 0)
	_recoil = maxi(_recoil - 1, 0)
	_nerve_pop = maxi(_nerve_pop - 1, 0)
	_dash = move_toward(_dash, 0, 1)

	# Ease across the lane over the same ticks the rules hold the next step.
	var t: float = 1.0 - float(state.move_lock) / float(state.config.move_ticks)
	var eased: float = 1.0 - pow(1.0 - t, 3.0)
	var from_x: float = Look.floor_x(state.previous_lane, Look.FEET_Y)
	var to_x: float = Look.floor_x(state.player_lane, Look.FEET_Y)
	_x = lerpf(from_x, to_x, eased)
	_trail.push_front(_x)
	if _trail.size() > 6:
		_trail.pop_back()
	queue_redraw()
	_lights.queue_redraw()


func _down() -> bool:
	return state.outcome == CombatState.Outcome.DEFEAT


func _pose() -> String:
	if _down():
		return "down"
	if _dash > 0:
		return "right"
	if _dash < 0:
		return "left"
	return "fire" if _recoil > 0 else "idle"


func _offset() -> Vector2:
	var bob: float = 0.0 if reduced_motion or _down() else sin(_time * 0.09) * 1.8
	return Vector2(_x - 640.0, bob + _recoil * 0.5)


func _draw() -> void:
	var parts: Dictionary = Art.parts("player")
	# Ground shadow and the ring that shows which lane counts.
	var feet := Vector2(_x, Look.FEET_Y + 2.0)
	draw_set_transform(feet, 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, 62.0, Color(0, 0, 0, 0.55))
	draw_arc(Vector2.ZERO, 74.0, 0.0, TAU, 48, Color(Look.CYAN, 0.6), 4.0, true)
	if state.charging:
		draw_arc(Vector2.ZERO, 86.0, -PI / 2.0, -PI / 2.0 + TAU * state.charge_progress(), 48, Look.PALE, 9.0, true)
	draw_set_transform(Vector2.ZERO)

	if not reduced_motion:
		for i: int in range(_trail.size() - 1, 0, -1):
			if absf(_trail[i] - _x) > 18.0:
				Art.draw(self, parts[_pose()], Vector2(_trail[i] - 640.0, 0), 0.0,
					Color(0.35, 0.9, 1.0, 0.25 * (1.0 - float(i) / 6.0)))

	var tint := Color.WHITE
	if _hurt > 0 and (reduced_motion or _hurt % 8 < 4):
		tint = Color(2.2, 0.55, 0.5)
	if _down():
		tint = Color(0.45, 0.45, 0.55)
	Art.draw(self, parts[_pose()], _offset(), 0.0, tint)

	# Nerve: one diamond for each point held.
	if not state.is_over():
		for i: int in state.config.nerve_max:
			var at := Vector2(_x + (i - 1) * 24.0, Look.FEET_Y + 26.0)
			var size: float = 9.0 + (5.0 * _nerve_pop / 24.0 if i == state.nerve - 1 else 0.0)
			var diamond := PackedVector2Array([
				at + Vector2(0, -size), at + Vector2(size * 0.7, 0), at + Vector2(0, size), at + Vector2(-size * 0.7, 0)])
			draw_colored_polygon(diamond, Look.GOLD if i < state.nerve else Color(0, 0, 0, 0.6))
			Look.outline(self, diamond, Color(Look.GOLD, 0.8), 1.5)


func _draw_lights(layer: CanvasItem) -> void:
	if _down():
		return
	var base: Vector2 = _offset()
	var flare: float = 1.0 if reduced_motion else 1.0 + 0.25 * sin(_time * 0.7) + absf(_dash) * 0.12
	for side: int in [-1, 1]:
		Glow.light(layer, base + Vector2(640 + side * 25.0, 556.0), 17.0 * flare, Color(Look.CYAN, 0.8))
	Glow.light(layer, base + Vector2(640, 520), 34.0, Color(Look.CYAN, 0.3))
	# `base` is how far the suit has moved from the middle, where it was rendered.
	var tip: Vector2 = base + Vector2(640.0 + RIFLE.x, RIFLE.y)
	if state.charging:
		var k: float = state.charge_progress()
		var color: Color = Look.GOLD if state.nerve > 0 else Look.CYAN
		Glow.light(layer, tip, 14.0 + 40.0 * k + state.nerve * 8.0 * k, Color(color, 0.95))
		layer.draw_circle(tip, 2.0 + 6.0 * k, Look.PALE)
		if not reduced_motion:
			for i: int in 6:
				var t: float = fposmod(i * 0.31 + _time * 0.05, 1.0)
				var direction := Vector2.from_angle(TAU * i / 6.0 + _time * 0.1)
				layer.draw_line(tip + direction * lerpf(48, 8, t), tip + direction * lerpf(40, 4, t),
					Color(color, t), 2.0, true)
	elif _recoil > 4:
		Glow.light(layer, tip, 36.0, Color(Look.PALE, 0.9))
