extends RefCounted
## Shared colours, arena geometry and drawing helpers.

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
const TEXT_DIM := Color("8ea0ba")

## The floor is a trapezoid seen in perspective, far edge at the boss.
const FAR_Y := 318.0
const NEAR_Y := 668.0
const FAR_HALF := 252.0
const NEAR_HALF := 560.0
const PLAYER_Y := 576.0

const CORE_POS := Vector2(640.0, 188.0)


static func floor_half_width(y: float) -> float:
	return lerpf(FAR_HALF, NEAR_HALF, (y - FAR_Y) / (NEAR_Y - FAR_Y))


## x of a lane boundary or centre. `lane_units` is -1.5..1.5 across the floor.
static func floor_x(lane_units: float, y: float) -> float:
	return SIZE.x * 0.5 + lane_units * floor_half_width(y) * 2.0 / 3.0


static func lane_polygon(lane: int, from_y: float = FAR_Y, to_y: float = NEAR_Y) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(floor_x(lane - 0.5, from_y), from_y),
		Vector2(floor_x(lane + 0.5, from_y), from_y),
		Vector2(floor_x(lane + 0.5, to_y), to_y),
		Vector2(floor_x(lane - 0.5, to_y), to_y),
	])


## Muzzle of the rail cannon that covers a lane.
static func cannon_pos(lane: int) -> Vector2:
	if lane == 0:
		return Vector2(640.0, 282.0)
	return Vector2(640.0 + lane * 152.0, 262.0)


static func font() -> Font:
	return ThemeDB.fallback_font


## Text centred horizontally on `pos`, with a dark drop shadow.
static func text(item: CanvasItem, pos: Vector2, content: String, size: int, color: Color) -> void:
	var width: float = font().get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var origin := Vector2(pos.x - width * 0.5, pos.y)
	item.draw_string(font(), origin + Vector2(2, 2), content, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		Color(0, 0, 0, 0.75 * color.a))
	item.draw_string(font(), origin, content, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func outline(item: CanvasItem, points: PackedVector2Array, color: Color, width: float) -> void:
	var closed: PackedVector2Array = points.duplicate()
	closed.append(points[0])
	item.draw_polyline(closed, color, width, true)


static func plate(item: CanvasItem, points: PackedVector2Array, fill: Color, edge: Color) -> void:
	item.draw_colored_polygon(points, fill)
	outline(item, points, edge, 2.0)


## Soft glow made of stacked translucent discs (works on the Compatibility renderer).
static func glow(item: CanvasItem, pos: Vector2, radius: float, color: Color) -> void:
	for i: int in 4:
		var k: float = 1.0 - float(i) * 0.22
		item.draw_circle(pos, radius * k, Color(color, color.a * 0.16))
