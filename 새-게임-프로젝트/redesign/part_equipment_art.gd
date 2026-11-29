@tool
extends RefCounted
## Equipment art only. State, part effects, input and hit regions live elsewhere.
const ROOT := "res://assets/art/parts_weapon_style_20261121/"
const CARD_SIZE := Vector2i(32,20)
static var enabled := true
static var textures: Dictionary = {}

static func texture(id: String, kind: String) -> Texture2D:
	var key := id + "_" + kind
	if textures.has(key): return textures[key]
	var path := ROOT + key + ".png"
	if not ResourceLoader.exists(path): return null
	var found := load(path) as Texture2D
	if found != null: textures[key] = found
	return found

static func draw(canvas: CanvasItem, id: String, center: Vector2, factor: float, pixel_step: bool = true) -> bool:
	if not enabled or id == "none": return false
	var compact := factor < 0.75 or not pixel_step
	var image := texture(id, "badge" if compact else "card")
	if image == null: return false
	var unit := factor if not pixel_step else (1.0 if compact else (3.0 if image.get_size().x <= 32 else 2.0))
	if canvas is Control and not compact:
		var control := canvas as Control
		var available := Vector2(minf(center.x, control.size.x-center.x)*2.0-8.0, minf(center.y, control.size.y-center.y)*2.0-4.0)
		# Keep the established card/badge choice envelope even though the new
		# coarse card grid has a slightly shorter transparent canvas.
		if 96.0 > available.x or 64.0 > available.y:
			image = texture(id, "badge")
			if image == null: return false
			unit = 2.0 if available.x >= 64.0 and available.y >= 48.0 else 1.0
	var extent := image.get_size()*unit
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_texture_rect(image, Rect2((center-extent*0.5).floor(), extent), false)
	return true
