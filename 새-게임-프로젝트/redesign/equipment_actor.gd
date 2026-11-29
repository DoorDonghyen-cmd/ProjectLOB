@tool
extends Control
## The same composed actor as combat; this view only frames it on the room floor.
const ACTOR_SCENE = preload("res://redesign/weapon_actor.tscn")
const WeaponActor = preload("res://redesign/weapon_actor.gd")
const SOURCE_RECT := Rect2(80, 0, 480, 496)
@export_range(0.5, 1.0) var preview_scale := 0.85:
	set(value):
		preview_scale = value
		queue_redraw()
@export var editor_portrait: Texture2D
var actor_viewport: SubViewport
var actor: Node2D
var portrait_layer: Sprite2D

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)
	if Engine.is_editor_hint():
		queue_redraw()
		return
	actor_viewport = ACTOR_SCENE.instantiate()
	add_child(actor_viewport)
	actor = actor_viewport.get_node("Actor")
	# Keep the floor contact outside the light material; only the composed hero
	# receives the work lamp. The approved body/weapon/hand pixels are reused.
	portrait_layer = Sprite2D.new()
	portrait_layer.name = "LitPortrait"
	portrait_layer.centered = false
	portrait_layer.texture = actor_viewport.get_texture()
	portrait_layer.region_enabled = true
	portrait_layer.region_rect = SOURCE_RECT
	var light := ShaderMaterial.new()
	light.shader = preload("res://redesign/indoor_actor_finish.gdshader")
	light.set_shader_parameter("source_origin", SOURCE_RECT.position)
	light.set_shader_parameter("source_extent", SOURCE_RECT.size)
	light.set_shader_parameter("lamp_strength", 0.06)
	portrait_layer.material = light
	add_child(portrait_layer)
	queue_redraw()

func set_loadout(outfit: String, gun: String) -> void:
	actor.set_outfit(outfit)
	actor.configure(gun, "idle", 0.0, -1.0, 0.0)
	queue_redraw()

func display_rect() -> Rect2:
	var factor := minf(size.x / SOURCE_RECT.size.x, size.y / SOURCE_RECT.size.y) * preview_scale
	var extent := SOURCE_RECT.size * factor
	# Align registered boots, not the transparent padding below the source image.
	var foot_y := (WeaponActor.FOOT.y - SOURCE_RECT.position.y) * factor
	return Rect2(Vector2((size.x - extent.x) * 0.5, size.y - foot_y).round(), extent.round())

func _draw() -> void:
	var portrait: Texture2D = actor_viewport.get_texture() if is_instance_valid(actor_viewport) else editor_portrait
	if portrait == null: return
	var rect := display_rect()
	var factor := rect.size.x / SOURCE_RECT.size.x
	var foot := rect.position + (WeaponActor.FOOT - SOURCE_RECT.position) * factor
	# The old 8px-high opaque contact was unscaled while the actor shrank.
	# Two shallow pixel steps let the existing amber floor remain visible.
	var width := roundf(150.0 * factor)
	var depth := maxf(1.0, roundf(4.0 * factor))
	var contact := (foot + Vector2(0, 1)).round()
	draw_rect(Rect2((contact + Vector2(-width * 0.5, 0)).round(), Vector2(width, depth)), Color(0.06, 0.065, 0.06, 0.30))
	draw_rect(Rect2((contact + Vector2(-width * 0.34, -1)).round(), Vector2(roundf(width * 0.68), depth)), Color(0.035, 0.045, 0.045, 0.60))
	if is_instance_valid(portrait_layer):
		portrait_layer.position = rect.position
		portrait_layer.scale = rect.size / SOURCE_RECT.size
	else:
		draw_texture_rect_region(portrait, rect, SOURCE_RECT)
