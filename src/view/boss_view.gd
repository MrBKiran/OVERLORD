extends Node2D
## The sentry: three rail cannons, sliding armour plates and the exposed core.

const Look = preload("res://src/view/look.gd")
const CombatState = preload("res://src/core/combat_state.gd")
const CombatEvent = preload("res://src/core/combat_event.gd")

var state: CombatState
var reduced_motion: bool = false

var _time: int = 0
var _armour_open: float = 0.0
var _hurt: int = 0
var _shield_ripple: int = 0
var _fired: Dictionary[int, int] = {}   ## lane -> ticks of recoil left
var _death_tick: int = 0


func reset() -> void:
	_armour_open = 0.0
	_hurt = 0
	_shield_ripple = 0
	_fired.clear()
	_death_tick = 0
	position = Vector2.ZERO
	queue_redraw()


func on_event(event: CombatEvent) -> void:
	match event.kind:
		CombatEvent.Kind.STRIKE:
			_fired[event.lane] = 14
		CombatEvent.Kind.SHOT_HIT:
			_hurt = 8
		CombatEvent.Kind.SHOT_SHIELDED:
			_shield_ripple = 14


func advance() -> void:
	_time += 1
	var target: float = 1.0 if state.phase == CombatState.Phase.VENT else 0.0
	if state.outcome == CombatState.Outcome.VICTORY:
		target = 1.0
		_death_tick += 1
	_armour_open = move_toward(_armour_open, target, 0.12)
	_hurt = maxi(_hurt - 1, 0)
	_shield_ripple = maxi(_shield_ripple - 1, 0)
	for lane: int in _fired.keys():
		_fired[lane] = maxi(_fired[lane] - 1, 0)

	position = Vector2.ZERO
	if not reduced_motion:
		position.y = sin(_time * 0.035) * 3.0
		if _hurt > 0:
			position.x = 5.0 if _hurt % 4 < 2 else -5.0
	position.y += minf(_death_tick * 0.45, 46.0)
	queue_redraw()


func _draw() -> void:
	var dead: float = clampf(_death_tick / 70.0, 0.0, 1.0)
	var steel: Color = Look.STEEL.lerp(Look.STEEL_DARK, dead)
	var light: Color = Look.STEEL_LIGHT.lerp(Look.STEEL_DARK, dead)
	var edge: Color = Look.STEEL_EDGE.lerp(Look.STEEL, dead)
	if _hurt > 4:
		steel = steel.lerp(Look.PALE, 0.35)
		light = light.lerp(Look.PALE, 0.35)

	_draw_struts(steel, edge)

	# Torso.
	Look.plate(self, PackedVector2Array([
		Vector2(560, 122), Vector2(720, 122), Vector2(766, 160), Vector2(748, 236),
		Vector2(682, 262), Vector2(598, 262), Vector2(532, 236), Vector2(514, 160),
	]), steel, edge)

	# Head with its sensor slit.
	Look.plate(self, PackedVector2Array([
		Vector2(590, 122), Vector2(604, 100), Vector2(676, 100), Vector2(690, 122),
		Vector2(676, 134), Vector2(604, 134),
	]), light, edge)
	var eye: Color = Look.STEEL_DARK if dead > 0.5 else (Look.DANGER if state.threatened_lane() != null else Look.AMBER)
	var scan: float = 0.0 if reduced_motion else sin(_time * 0.05) * 22.0
	draw_rect(Rect2(610, 113, 60, 7), Color("04060a"))
	draw_rect(Rect2(632 + scan, 113, 16, 7), eye)

	_draw_core(dead)
	_draw_armour(light, edge)

	for side: int in [-1, 1]:
		_draw_shoulder(side, steel, light, edge)
	_draw_cannon(-1, light, edge)
	_draw_cannon(1, light, edge)
	_draw_cannon(0, light, edge)

	if _shield_ripple > 0:
		_draw_shield(float(_shield_ripple) / 14.0)


func _draw_struts(steel: Color, edge: Color) -> void:
	for side: int in [-1, 1]:
		var s: float = float(side)
		Look.plate(self, PackedVector2Array([
			Vector2(640 + s * 100, 150), Vector2(640 + s * 236, 108), Vector2(640 + s * 252, 122),
			Vector2(640 + s * 122, 190),
		]), steel.darkened(0.25), edge.darkened(0.3))
		Look.plate(self, PackedVector2Array([
			Vector2(640 + s * 224, 102), Vector2(640 + s * 262, 102),
			Vector2(640 + s * 286, 288), Vector2(640 + s * 258, 296),
		]), steel.darkened(0.25), edge.darkened(0.3))


func _draw_shoulder(side: int, steel: Color, light: Color, edge: Color) -> void:
	var s: float = float(side)
	Look.plate(self, PackedVector2Array([
		Vector2(640 + s * 104, 146), Vector2(640 + s * 176, 140), Vector2(640 + s * 196, 176),
		Vector2(640 + s * 188, 218), Vector2(640 + s * 116, 222), Vector2(640 + s * 100, 188),
	]), steel, edge)
	Look.plate(self, PackedVector2Array([
		Vector2(640 + s * 118, 152), Vector2(640 + s * 168, 148), Vector2(640 + s * 180, 172),
		Vector2(640 + s * 116, 178),
	]), light, edge)
	for i: int in 3:
		draw_line(Vector2(640 + s * (126 + i * 16), 188), Vector2(640 + s * (122 + i * 16), 208), Look.AMBER_DEEP, 5.0)


func _draw_cannon(lane: int, light: Color, edge: Color) -> void:
	var muzzle: Vector2 = Look.cannon_pos(lane)
	var charging: bool = state.threatened_lane() == lane
	var progress: float = state.phase_progress() if charging else 0.0
	# Wind-up pulls the barrel back; firing kicks it further.
	var recoil: float = progress * 9.0 + _fired.get(lane, 0) * 1.3
	var m: Vector2 = muzzle - Vector2(0, recoil)
	Look.plate(self, PackedVector2Array([
		m + Vector2(-20, -46), m + Vector2(20, -46), m + Vector2(14, 0), m + Vector2(-14, 0),
	]), light, edge)
	for i: int in 3:
		var y: float = -38.0 + i * 11.0
		var lit: bool = charging and progress > (i + 1) * 0.25
		draw_line(m + Vector2(-13, y), m + Vector2(13, y), Look.AMBER if lit else Look.STEEL_DARK, 4.0)
	draw_circle(m + Vector2(0, 2), 9.0, Color("04060a"))

	if charging:
		var tip: Vector2 = m + Vector2(0, 4)
		Look.glow(self, tip, 18.0 + 46.0 * progress, Color(Look.AMBER, 1.0))
		draw_circle(tip, 3.0 + 9.0 * progress, Look.PALE)
		var spin: float = 0.0 if reduced_motion else _time * 0.14
		for i: int in 4:
			var dir := Vector2.from_angle(spin + TAU * i / 4.0)
			var far: float = lerpf(54.0, 16.0, progress)
			draw_line(tip + dir * far, tip + dir * (far - 11.0), Look.AMBER, 3.0, true)


func _draw_core(dead: float) -> void:
	var c: Vector2 = Look.CORE_POS
	draw_circle(c, 46.0, Color("04060a"))
	if dead >= 0.5:
		return
	var throb: float = 1.0 if reduced_motion else 1.0 + 0.07 * sin(_time * 0.22)
	Look.glow(self, c, 100.0 * _armour_open * throb, Color(Look.CYAN, 1.0))
	draw_circle(c, 31.0 * throb, Look.CYAN.darkened(0.25))
	draw_circle(c, 20.0 * throb, Look.CYAN)
	draw_circle(c, 10.0, Look.PALE)
	if _hurt > 0:
		Look.glow(self, c, 90.0, Color(Look.PALE, 1.0))


## Two plates that close over the core and slide apart while it vents.
func _draw_armour(light: Color, edge: Color) -> void:
	var slide: float = _armour_open * 50.0
	for side: int in [-1, 1]:
		var s: float = float(side)
		var x: float = 640.0 + s * slide
		Look.plate(self, PackedVector2Array([
			Vector2(x, 140), Vector2(x + s * 34, 146), Vector2(x + s * 54, 188),
			Vector2(x + s * 34, 232), Vector2(x, 238),
		]), light.darkened(0.08), edge)
		draw_line(Vector2(x + s * 14, 164), Vector2(x + s * 30, 188), Look.AMBER_DEEP, 4.0)
		draw_line(Vector2(x + s * 30, 188), Vector2(x + s * 14, 214), Look.AMBER_DEEP, 4.0)


func _draw_shield(amount: float) -> void:
	var c: Vector2 = Look.CORE_POS
	for ring: int in 2:
		var r: float = 62.0 + ring * 16.0 + (1.0 - amount) * 18.0
		var hex := PackedVector2Array()
		for i: int in 6:
			hex.append(c + Vector2.from_angle(TAU * i / 6.0) * r)
		Look.outline(self, hex, Color(Look.PALE, amount * (1.0 - ring * 0.4)), 3.0)
