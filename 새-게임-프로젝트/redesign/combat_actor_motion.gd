extends RefCounted
## Pixel-aligned presentation curves. Physical feet, distance, simulation and RNG stay untouched.
const RECOIL := {"single":4.0,"burst":3.0,"scatter":5.0,"heavy":6.0,"amplifier":3.0,"rewinder":3.0,"deadbolt":6.0}

static func shot_recoil(flash: float, impact: float, landed: bool) -> float:
	if flash > 0.0:
		var t := 1.0 - clampf(flash,0.0,1.0)
		if t < 0.18: return lerpf(-1.0,-0.85,smoothstep(0.0,0.18,t))
		if t < 0.72: return lerpf(-0.85,0.18,smoothstep(0.18,0.72,t))
		return lerpf(0.18,0.12,smoothstep(0.72,1.0,t))
	return 0.12 * (1.0-smoothstep(0.0,0.35,impact)) if landed else 0.0

static func hero_offset(displacement: Vector2, height: float, scale_value: float) -> Vector2:
	# Boots and ankles stay planted; chest, hands and muzzle receive the same full impulse.
	var weight := smoothstep(14.0*scale_value,45.0*scale_value,height)
	return (displacement*weight).round()

static func draw_hero(canvas: CanvasItem, texture: Texture2D, rect: Rect2, foot: Vector2, displacement: Vector2, scale_value: float) -> void:
	if displacement.is_zero_approx():
		canvas.draw_texture_rect(texture,rect,false)
		return
	# Bands follow the approved two-pixel combat clusters, rather than rotating/upscaling the art.
	var band := maxf(1.0,roundf(2.0*scale_value))
	var extent := texture.get_size()
	var y := rect.position.y
	while y < rect.end.y:
		var height := minf(band,rect.end.y-y)
		var offset := hero_offset(displacement,foot.y-(y+height*0.5),scale_value)
		var source := Rect2(0,(y-rect.position.y)/rect.size.y*extent.y,extent.x,height/rect.size.y*extent.y)
		canvas.draw_texture_rect_region(texture,Rect2(rect.position.x+offset.x,y+offset.y,rect.size.x,height),source)
		y += height

static func impact_recovery(progress: float) -> float:
	if progress < 0.14: return lerpf(1.0,0.88,smoothstep(0.0,0.14,progress))
	if progress < 0.65: return lerpf(0.88,-0.10,smoothstep(0.14,0.65,progress))
	return lerpf(-0.10,0.0,smoothstep(0.65,1.0,progress))

static func human_vertex(point: Vector2, impulse: Vector2, death: float, stature: float) -> Vector2:
	var result := point
	var weight := smoothstep(stature*0.12,stature*0.62,maxf(0.0,-point.y))
	result += impulse*weight
	if death > 0.0:
		# Fold at the planted lower legs, then drop the shoulder into the existing death fade.
		var fall := smoothstep(0.08,0.88,death)
		result.x += stature*0.20*fall*weight
		result.y += stature*0.34*fall*weight
	return result.snapped(Vector2.ONE)
