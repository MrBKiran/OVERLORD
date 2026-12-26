extends RefCounted
## Shared colours, fonts, arena geometry and drawing helpers.

const SIZE := Vector2(1280.0, 720.0)

const BG_TOP := Color("05070d")
const BG_BOTTOM := Color("101724")
const STEEL_DARK := Color("161d29")
const STEEL := Color("273244")
const STEEL_LIGHT := Color("46566f")
const STEEL_EDGE := Color("7d91ad")
const AMBER := Color("ffb02e")
const AMBER_DEEP := Color("c96a10")
const DANGER := Color("ff4d3a")
const PALE := Color("e6f6ff")
const CYAN := Color("5ce7ff")
const VIOLET := Color("c78bff")
const GOLD := Color("ffd45e")
const TEXT_DIM := Color("93a4c0")

## The floor is a trapezoid seen in perspective, far edge at the boss. The
## background renders use the same camera (tools/art/render.py).
const FAR_Y := 318.0
const NEAR_Y := 668.0
const FAR_HALF := 252.0
const NEAR_HALF := 560.0
const PLAYER_Y := 576.0
const FEET_Y := 622.0

const CORE_POS := Vector2(640.0, 188.0)

const FONT: Font = preload("res://assets/fonts/Rajdhani-Medium.ttf")
const FONT_BOLD: Font = preload("res://assets/fonts/Rajdhani-Bold.ttf")
const FONT_TITLE: Font = preload("res://assets/fonts/Orbitron-ExtraBold.ttf")


static func floor_half_width(y: float) -> float:
	return lerpf(FAR_HALF, NEAR_HALF, (y - FAR_Y) / (NEAR_Y - FAR_Y))


## x of a lane boundary or centre. `lane_units` is -1.5..1.5 across the floor.
static func floor_x(lane_units: float, y: float) -> float:
	return SIZE.x * 0.5 + lane_units * floor_half_width(y) * 2.0 / 3.0


static func lane_polygon(lane: int, from_y: float = FAR_Y, to_y: float = NEAR_Y,
		inset: float = 0.0) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(floor_x(lane - 0.5 + inset, from_y), from_y),
		Vector2(floor_x(lane + 0.5 - inset, from_y), from_y),
		Vector2(floor_x(lane + 0.5 - inset, to_y), to_y),
		Vector2(floor_x(lane - 0.5 + inset, to_y), to_y),
	])


## Muzzle of the rail cannon that covers a lane.
static func cannon_pos(lane: int) -> Vector2:
	if lane == 0:
		return Vector2(640.0, 290.0)
	return Vector2(640.0 + lane * 152.0, 270.0)


static func text_width(content: String, size: int, font: Font = FONT) -> float:
	return font.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Text with a drop shadow. `align` is 0 for left, 0.5 centred, 1 for right.
static func text(item: CanvasItem, pos: Vector2, content: String, size: int, color: Color,
		font: Font = FONT, align: float = 0.5) -> void:
	var origin := Vector2(pos.x - text_width(content, size, font) * align, pos.y)
	item.draw_string(font, origin + Vector2(0, 2), content, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		Color(0, 0, 0, 0.8 * color.a))
	item.draw_string(font, origin, content, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func outline(item: CanvasItem, points: PackedVector2Array, color: Color, width: float) -> void:
	var closed: PackedVector2Array = points.duplicate()
	closed.append(points[0])
	item.draw_polyline(closed, color, width, true)


## A box with cut corners, the shape of every panel.
static func chamfer(rect: Rect2, cut: float) -> PackedVector2Array:
	var a: Vector2 = rect.position
	var b: Vector2 = rect.end
	return PackedVector2Array([
		Vector2(a.x + cut, a.y), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), Vector2(b.x, b.y - cut),
		Vector2(b.x - cut, b.y), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), Vector2(a.x, a.y + cut)])


static func panel(item: CanvasItem, rect: Rect2, accent: Color, alpha: float = 0.86, cut: float = 12.0) -> void:
	var shape: PackedVector2Array = chamfer(rect, cut)
	item.draw_colored_polygon(shape, Color(0.02, 0.035, 0.065, alpha))
	outline(item, shape, Color(accent, 0.55), 1.5)
	item.draw_line(Vector2(rect.position.x + cut, rect.position.y), Vector2(rect.end.x - cut, rect.position.y),
		accent, 3.0)
