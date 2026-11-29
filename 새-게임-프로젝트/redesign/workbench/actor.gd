@tool
extends "res://redesign/service_actor_layer.gd"

func _ready() -> void:
	super._ready()
	# Match the work lamp and soften the old pose's dark contour. Spatial/tone
	# quantization was rejected in native captures; keep its clean source pixels.
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://redesign/indoor_actor_finish.gdshader")
	finish.set_shader_parameter("shadow_lift", 0.85)
	finish.set_shader_parameter("lamp_strength", 0.08)
	finish.set_shader_parameter("alpha_cutout", true)
	material = finish

func _draw() -> void:
	if profile != null and material != null:
		material.set_shader_parameter("source_origin", profile.source_rect.position)
		material.set_shader_parameter("source_extent", profile.source_rect.size)
	super._draw()

func image_rect() -> Rect2:
	var room := get_parent() as TextureRect
	if room == null or room.texture == null:return Rect2()
	var canvas := room.texture.get_size()
	var factor: float = maxf(size.x/canvas.x,size.y/canvas.y)
	return Rect2((size-canvas*factor)*0.5,canvas*factor)
