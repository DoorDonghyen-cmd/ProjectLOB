@tool
extends RefCounted
## Approved printed gray / blue / amber. Slices keep edge pixels stable on wide/short cards.
const ROOT := "res://assets/ui/part_cards_20261121/"
const COLORS := [Color("a3aea8"),Color("62b9ef"),Color("d5af68")]
static var boxes: Dictionary={}

static func box(grade: int, kind: String, dim: bool) -> StyleBoxTexture:
	var key := "%d_%s_%s" % [clampi(grade,0,2),kind,dim]
	if not boxes.has(key):
		var style := StyleBoxTexture.new()
		style.texture=load(ROOT+str(clampi(grade,0,2))+"_"+kind+".png") as Texture2D
		style.set_texture_margin(SIDE_LEFT,4)
		style.set_texture_margin(SIDE_RIGHT,4)
		style.set_texture_margin(SIDE_TOP,0 if kind=="footer" else 8)
		style.set_texture_margin(SIDE_BOTTOM,8)
		style.axis_stretch_horizontal=StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		style.axis_stretch_vertical=StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: style.set_content_margin(side,0)
		if dim: style.modulate_color=Color(0.65,0.65,0.65,1)
		boxes[key]=style
	return boxes[key] as StyleBoxTexture

static func draw(canvas: CanvasItem, rect: Rect2, grade: int, selected: bool, dim: bool, split_y: float=-1.0) -> void:
	var r := Rect2(rect.position.floor(),rect.size.floor())
	if r.size.x<32 or r.size.y<32:
		canvas.draw_rect(r,COLORS[clampi(grade,0,2)].darkened(0.65))
		return
	# Render logical texture pixels at2x; tile the body instead of stretching the frame.
	canvas.draw_set_transform(r.position,0,Vector2(2,2))
	canvas.draw_style_box(box(grade,"panel",dim),Rect2(Vector2.ZERO,r.size/2.0))
	if split_y>=0 and r.size.y>=96:
		var split := floorf(clampf(split_y-r.position.y,24,r.size.y-24)/2.0)
		canvas.draw_style_box(box(grade,"footer",dim),Rect2(Vector2(0,split),Vector2(r.size.x/2.0,r.size.y/2.0-split)))
		canvas.draw_rect(Rect2(4,split,r.size.x/2.0-8,1),Color(COLORS[clampi(grade,0,2)],0.65 if not dim else 0.35))
	canvas.draw_set_transform(Vector2.ZERO)
	if selected and not dim:
		# Same four pale corners on every grade; a selected common never becomes amber.
		for x in [r.position.x,r.end.x-10]:
			for y in [r.position.y,r.end.y-10]:
				canvas.draw_rect(Rect2(x,y if y==r.position.y else y+8,10,2),Color("f3dfb4"))
				canvas.draw_rect(Rect2(x if x==r.position.x else x+8,y,2,10),Color("f3dfb4"))
