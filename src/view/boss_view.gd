extends Node2D
## The sentry, assembled from its rendered parts and moved by what the rules do.

const Look = preload("res://src/view/look.gd")
const Art = preload("res://src/view/art.gd")
const Glow = preload("res://src/view/glow.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")
const Strike = preload("res://src/core/strike.gd")

const EYES: Array[Color] = [Color("ffb02e"), Color("35ffc0"), Color("ff3652")]
const DRAW_ORDER: Array[String] = [
	"plate_left", "plate_right", "pod_left", "pod_right", "visor", "cannon_left", "cannon_right", "cannon_centre"]

var state: CombatState
var reduced_motion: bool = false

var _time: int = 0
var _armour_open: float = 0.0
var _hurt: int = 0
var _shield_ripple: int = 0
var _shell: float = 0.0
var _fired: Dictionary[int, int] = {}   ## lane -> ticks of recoil left
var _death_tick: int = 0
var _lights: Glow


func _ready() -> void:
	_lights = Glow.new()
	_lights.painter = _draw_lights
	add_child(_lights)


func reset() -> void:
	_armour_open = 0.0
	_hurt = 0
	_shield_ripple = 0
	_shell = 0.0
	_fired.clear()
	_death_tick = 0
	position = Vector2.ZERO
	queue_redraw()
	_lights.queue_redraw()


func on_event(event: CombatEvent) -> void:
	match event.kind:
		CombatEvent.Kind.STRIKE:
			_fired[event.lane] = 16
		CombatEvent.Kind.SHOT_HIT:
			_hurt = 18 if event.lance else 8
		CombatEvent.Kind.SHOT_SHIELDED:
			_shield_ripple = 16
		CombatEvent.Kind.SHELL_BROKEN:
			_hurt = 30


func advance() -> void:
	_time += 1
	var target: float = 1.0 if state.phase == CombatState.Phase.VENT else 0.0
	if state.outcome == CombatState.Outcome.VICTORY:
		target = 1.0
		_death_tick += 1
	_armour_open = move_toward(_armour_open, target, 0.1)
	_shell = move_toward(_shell, 1.0 if state.shell_health > 0 else 0.0, 0.06)
	_hurt = maxi(_hurt - 1, 0)
	_shield_ripple = maxi(_shield_ripple - 1, 0)
	for lane: int in _fired.keys():
		_fired[lane] = maxi(_fired[lane] - 1, 0)

	position = Vector2.ZERO
	if not reduced_motion:
		position.y = sin(_time * 0.035) * 3.0
		if _hurt > 0:
			position.x = sin(_hurt * 2.4) * minf(_hurt, 12.0) * 0.6
	queue_redraw()
	_lights.queue_redraw()


## How hard the cannon over `lane` is winding up, from 0 to 1.
func _charge(lane: int) -> float:
	var charge: float = 0.0
	if state.is_over():
		return charge
	for strike: Strike in state.strikes:
		if strike.is_warned(state.phase_tick) and strike.lanes.has(lane):
			charge = maxf(charge, strike.progress(state.phase_tick))
	return charge


## Where a part sits this frame, relative to where it was rendered.
func _offset(name: String) -> Vector2:
	var side: float = -1.0 if name.ends_with("left") else (1.0 if name.ends_with("right") else 0.0)
	var breathe: float = 0.0 if reduced_motion else sin(_time * 0.045 + side) * 2.5
	if name.begins_with("plate"):
		return Vector2(side * _armour_open * 58.0, -_armour_open * 4.0)
	if name.begins_with("pod"):
		return Vector2(side * _armour_open * 14.0, breathe)
	if name.begins_with("cannon"):
		var lane: int = int(side)
		var kick: float = float(_fired.get(lane, 0))
		var recoil: float = -_charge(lane) * 12.0 + (kick * kick * 0.09)
		return Vector2(side * _armour_open * 14.0, recoil + breathe)
	if name == "visor":
		# The visor glances toward the side it has learned to expect.
		var lean: int = state.records.back().expects if not state.records.is_empty() else 0
		return Vector2(lean * 7.0, 0.0)
	return Vector2.ZERO


func _draw() -> void:
	var parts: Dictionary = Art.parts("sentry%d" % state.stage.number)
	var dead: float = clampf((_death_tick - 40) / 90.0, 0.0, 1.0)
	var tint := Color.WHITE
	if _hurt > 4:
		tint = Color(1.9, 1.9, 2.0) if _hurt % 4 < 2 else Color(1.25, 1.2, 1.2)
	tint = tint.lerp(Color(0.25, 0.22, 0.22), dead)

	Art.draw(self, parts["body"], _wreck(0), 0.0, tint)
	_draw_core_socket()
	var number: int = 1
	for name: String in DRAW_ORDER:
		var angle: float = 0.0
		if dead > 0.0:
			angle = dead * (0.5 + 0.17 * number) * (-1.0 if number % 2 == 0 else 1.0)
		Art.draw(self, parts[name], _offset(name) + _wreck(number), angle, tint)
		number += 1


## Once it dies the pieces come apart and fall.
func _wreck(number: int) -> Vector2:
	if _death_tick <= 40:
		return Vector2.ZERO
	var t: float = float(_death_tick - 40)
	if number == 0:
		return Vector2(0, minf(t * 0.5, 40.0))
	var side: float = -1.0 if number % 2 == 0 else 1.0
	return Vector2(side * minf(t * (0.3 + 0.16 * number), 30.0 + 14.0 * number),
		minf(t * t * 0.02 * (0.6 + 0.1 * number), 80.0 + 9.0 * number))


func _draw_core_socket() -> void:
	draw_circle(Look.CORE_POS, 38.0, Color(0.015, 0.02, 0.03))


func _draw_lights(layer: CanvasItem) -> void:
	var eye: Color = EYES[state.stage.number - 1]
	var dead: bool = _death_tick > 55
	if dead:
		return
	var warned: bool = not state.threatened_lanes().is_empty()
	var throb: float = 1.0 if reduced_motion else 1.0 + 0.08 * sin(_time * 0.22)

	# Visor.
	var visor: Vector2 = Vector2(640, 115.5) + _offset("visor")
	layer.draw_set_transform(visor, 0.0, Vector2(1.0, 0.42))
	Glow.light(layer, Vector2.ZERO, 62.0 if warned else 44.0, Color(Look.DANGER if warned else eye, 0.8))
	layer.draw_set_transform(Vector2.ZERO)

	# The core, seen only while the plates are apart.
	var c: Vector2 = Look.CORE_POS
	var core_color: Color = Look.CYAN
	if _armour_open > 0.05:
		var shine: float = _armour_open * (1.0 - 0.55 * _shell)
		Glow.light(layer, c, 120.0 * throb, Color(core_color, 0.75 * shine))
		layer.draw_circle(c, 27.0 * throb, Color(core_color, 0.65 * shine))
		layer.draw_circle(c, 14.0, Color(Look.PALE, shine))
		if not reduced_motion:
			for i: int in 3:
				var spin: float = _time * (0.05 + 0.02 * i) * (1.0 if i % 2 == 0 else -1.0) + i * 2.1
				layer.draw_arc(c, 34.0 + i * 7.0, spin, spin + 1.7, 14, Color(core_color, 0.8 * shine), 2.5, true)
	else:
		# A thin seam of light between the closed plates.
		layer.draw_line(c + Vector2(0, -44), c + Vector2(0, 46), Color(eye, 0.25 * throb), 2.0)

	for lane: int in [-1, 0, 1]:
		var muzzle: Vector2 = Look.cannon_pos(lane) + _offset(["cannon_left", "cannon_centre", "cannon_right"][lane + 1])
		var charge: float = _charge(lane)
		if charge > 0.0:
			_draw_charge(layer, muzzle, charge)
		var kick: int = _fired.get(lane, 0)
		if kick > 0:
			Glow.light(layer, muzzle, 30.0 + kick * 8.0, Color(Look.AMBER, kick / 16.0))

	if _shell > 0.01:
		_draw_shell(layer)
	if _shield_ripple > 0:
		_draw_shield(layer, _shield_ripple / 16.0)


func _draw_charge(layer: CanvasItem, muzzle: Vector2, charge: float) -> void:
	Glow.light(layer, muzzle, 26.0 + 56.0 * charge, Color(Look.AMBER, 0.95))
	layer.draw_circle(muzzle, 3.0 + 9.0 * charge, Color(1.0, 0.95, 0.85))
	var spin: float = 0.0 if reduced_motion else _time * 0.13
	# Motes pulled into the barrel.
	for i: int in 7:
		var k: float = fposmod(float(i) * 0.37 + (0.0 if reduced_motion else _time * 0.031), 1.0)
		var direction := Vector2.from_angle(spin + TAU * i / 7.0)
		var from: float = lerpf(70.0, 10.0, k)
		layer.draw_line(muzzle + direction * from, muzzle + direction * (from - 12.0 * charge - 3.0),
			Color(Look.AMBER, k), 2.5, true)


## The second shell: a hexagonal field that cracks as it is worn down.
func _draw_shell(layer: CanvasItem) -> void:
	var c: Vector2 = Look.CORE_POS
	var whole: float = float(state.shell_health) / maxf(state.stage.shell_health, 1.0)
	var radius: float = 66.0 + (1.0 - _shell) * 60.0
	var hex := PackedVector2Array()
	for i: int in 6:
		hex.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * radius)
	layer.draw_colored_polygon(hex, Color(Look.VIOLET, 0.16 * _shell))
	Look.outline(layer, hex, Color(Look.VIOLET, 0.9 * _shell), 4.0)
	for i: int in 6:
		layer.draw_line(c, hex[i], Color(Look.VIOLET, 0.25 * _shell), 1.5, true)
	var cracks: int = int((1.0 - whole) * 9.0)
	for i: int in cracks:
		var a: float = i * 2.39996
		var mid: Vector2 = c + Vector2.from_angle(a + 0.3) * radius * 0.55
		layer.draw_polyline(PackedVector2Array([
			c + Vector2.from_angle(a) * 14.0, mid, c + Vector2.from_angle(a - 0.15) * radius * 0.95]),
			Color(Look.PALE, 0.8 * _shell), 2.0, true)


func _draw_shield(layer: CanvasItem, amount: float) -> void:
	var c: Vector2 = Look.CORE_POS
	for ring: int in 2:
		var r: float = 60.0 + ring * 18.0 + (1.0 - amount) * 22.0
		var hex := PackedVector2Array()
		for i: int in 6:
			hex.append(c + Vector2.from_angle(TAU * i / 6.0) * r)
		Look.outline(layer, hex, Color(Look.PALE, amount * (0.8 - ring * 0.3)), 3.0)
