extends RefCounted
## Local presentation curves. Distance, turn clocks and damage remain model-owned.
static func chief_vertex(point: Vector2, height: float, stage: String, progress: float) -> Vector2:
	var upper:=clampf(-point.y/maxf(height,1.0),0.0,1.0)
	var offset:=Vector2.ZERO
	match stage:
		"brace":offset=Vector2(4,3)*progress
		"travel":offset=Vector2(-8,2)*sin(progress*PI)
		"settle":offset=Vector2(-2,5)*(1.0-progress)
		"rest":offset=Vector2(0,3)
	return point+(offset*upper).round()

static func body_rect(base: Rect2, family: String, stage: String, progress: float) -> Rect2:
	var result:=base
	var sink:=0.0
	var lift:=0.0
	if family=="garden":
		match stage:
			"brace":sink=3.0*progress
			"travel":lift=22.0*sin(progress*PI)
			"settle":sink=5.0*sin(progress*PI)
	else:
		match stage:
			"brace":sink=4.0*progress
			"travel":sink=3.0*sin(progress*PI)
			"settle":sink=4.0*(1.0-progress)
	result.position.y+=roundf(sink-lift)
	result.size.y-=roundf(sink)
	return result
