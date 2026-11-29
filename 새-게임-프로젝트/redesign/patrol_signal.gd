extends Node2D
## Small source-registered machinery. Uses existing art; no simulated projectiles.
var family:=""
var body:=Rect2()
var pixel:=1.0
var armed_signal:=false
var armor_closed:=false
var stage:=""
var progress:=0.0

func clear() -> void:
	stage="";armed_signal=false;visible=false

func configure(kind: String, bounds: Rect2, source_pixel: float, armed: bool, closed: bool, action: String, value: float) -> void:
	family=kind;body=bounds;pixel=source_pixel;armed_signal=armed;armor_closed=closed;stage=action;progress=clampf(value,0.0,1.0)
	visible=family=="artillery" or armed_signal or not stage.is_empty()
	if visible:queue_redraw()

func point(uv: Vector2) -> Vector2:
	return ((body.position+body.size*uv)/pixel).round()*pixel

func _draw() -> void:
	if family=="artillery":
		var amount:=1.0 if armor_closed else 0.0
		if stage=="deploy":
			var eased:=progress*progress*(3.0-2.0*progress)
			amount=eased if armor_closed else 1.0-eased
		var width:=roundf(4.0*amount)
		if width>0:
			var p:=point(Vector2(0.329,0.574))-Vector2(2,2)*pixel
			draw_rect(Rect2(p,Vector2(width,4)*pixel),Color("354952"))
			draw_rect(Rect2(p,Vector2(width,1)*pixel),Color("687c82"))
		return
	if family=="watcher":
		var glow:=1.0 if armed_signal else 0.0
		if stage=="support":glow=sin(progress*PI)
		var p:=point(Vector2(0.23,0.53))
		draw_rect(Rect2(p-Vector2(1,1)*pixel,Vector2(2,2)*pixel),Color(0.91,0.78,0.48,glow))
		return
	if family!="gate":return
	var core:=point(Vector2(0.416,0.371))
	if armor_closed:
		for uv in [Vector2(0.20,0.40),Vector2(0.27,0.40)]:
			draw_rect(Rect2(point(uv),Vector2(1,2)*pixel),Color("d2b176",0.65 if armed_signal else sin(progress*PI)))
	elif armed_signal or stage=="door":
		draw_rect(Rect2(core-Vector2(1,1)*pixel,Vector2(2,2)*pixel),Color("e1c083",0.8 if armed_signal else sin(progress*PI)))
	if stage=="shot":
		var muzzle:=point(Vector2(0.03,0.50))
		var fade:=1.0-progress
		draw_rect(Rect2(muzzle-Vector2(2+4*progress,1)*pixel,Vector2(4,2)*pixel),Color("e7d4a3",fade))
		for side in [-1,1]:
			draw_rect(Rect2(muzzle+Vector2(-2,side*(1+2*progress))*pixel,Vector2(2,1)*pixel),Color("b57c4e",fade))
