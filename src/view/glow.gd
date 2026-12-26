extends Node2D
## A layer that adds light on top of its parent. The parent decides what to draw
## by giving `painter`.

var painter: Callable = Callable()

static var _dot: GradientTexture2D


func _init() -> void:
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = blend


## A soft round light, used for every glow and spark.
static func dot() -> Texture2D:
	if _dot == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
		gradient.colors = PackedColorArray([
			Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0)])
		_dot = GradientTexture2D.new()
		_dot.gradient = gradient
		_dot.width = 128
		_dot.height = 128
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
	return _dot


static func light(item: CanvasItem, pos: Vector2, radius: float, color: Color) -> void:
	item.draw_texture_rect(dot(), Rect2(pos - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


func _draw() -> void:
	if painter.is_valid():
		painter.call(self)
