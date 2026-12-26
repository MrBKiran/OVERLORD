extends RefCounted
## The rendered pictures and where each part belongs on screen.

## One sprite: its texture and the screen rectangle it covers when at rest.
class Part:
	var texture: Texture2D
	var rect: Rect2

	func centre() -> Vector2:
		return rect.get_center()


static var _cache: Dictionary[String, Dictionary] = {}
static var _backgrounds: Dictionary[int, Texture2D] = {}


## Every part in assets/art/<folder>, by name.
static func parts(folder: String) -> Dictionary:
	if _cache.has(folder):
		return _cache[folder]
	var base: String = "res://assets/art/%s/" % folder
	var layout: Dictionary = (load(base + "layout.json") as JSON).data
	var scale: float = layout["scale"]
	var found: Dictionary = {}
	for name: String in layout["parts"]:
		var part := Part.new()
		part.texture = load(base + name + ".png")
		var at: Dictionary = layout["parts"][name]
		part.rect = Rect2(Vector2(at["x"], at["y"]), part.texture.get_size() / scale)
		found[name] = part
	_cache[folder] = found
	return found


## Kept in the cache: a texture nobody holds is freed and draws as white.
static func background(stage: int) -> Texture2D:
	if not _backgrounds.has(stage):
		_backgrounds[stage] = load("res://assets/art/bg%d.jpg" % stage)
	return _backgrounds[stage]


## Where a full-screen background goes, with room for screen shake.
const BACKDROP := Rect2(-40, -40, 1360, 800)


## Draws a part moved by `offset`, turned about its own middle.
static func draw(item: CanvasItem, part: Part, offset: Vector2 = Vector2.ZERO, angle: float = 0.0,
		tint: Color = Color.WHITE) -> void:
	if angle == 0.0:
		item.draw_texture_rect(part.texture, Rect2(part.rect.position + offset, part.rect.size), false, tint)
		return
	item.draw_set_transform(part.centre() + offset, angle)
	item.draw_texture_rect(part.texture, Rect2(-part.rect.size * 0.5, part.rect.size), false, tint)
	item.draw_set_transform(Vector2.ZERO)
