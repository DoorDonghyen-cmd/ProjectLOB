extends Node2D
## Short furnace exhaust at the registered body vent, never a HUD ring or timer.
var vent:=Vector2.ZERO
var progress:=0.0
var active:=false

func configure(point: Vector2, phase: float, enabled: bool) -> void:
	vent=point.round();progress=phase;active=enabled
	visible=active
	if active:queue_redraw()

func _draw() -> void:
	if not active:return
	var fade:=1.0-progress
	for i in range(5):
		var age:=clampf(progress*1.25-float(i)*0.1,0.0,1.0)
		var p: Vector2=(vent+Vector2(i*3-6,-4-age*18)).round()
		draw_rect(Rect2(p,Vector2(4+i%2*2,3)),Color(0.66,0.63,0.53,fade*0.6))
	if progress<0.35:draw_rect(Rect2(vent-Vector2(3,1),Vector2(6,2)),Color("d19a5c"))
