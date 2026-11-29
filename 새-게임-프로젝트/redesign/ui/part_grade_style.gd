extends RefCounted
## Approved printed cards: gray/common, blue/rare, amber/epic (2026-11-21).
## Material plates and blue/violet rails below are historical comparison paths.
## 파츠 등급 카드 표현 (2026-11-19, docs/history/design/growth-grades-v3-process-2026-11-19.md §10; user: "등급에 따라 파츠의
## 카드 디자인이나 컬러"). One look for every part card under 파츠 등급 v3:
##  일반 — steel, the card stays plain (one short bar);
##  희귀 — blue, a top rail and two corner brackets (two bars);
##  에픽 — violet, a top rail, four brackets, a thin inner border and a rivet mark (three bars).
## Hard 2px pixel edges, no glow, so it reads at 844×390 and keeps the card's own selection look.
## Runs before v3 keep the earlier quiet bar colors (Content.part_grade_color).
const COLORS := [Color("a3aea8"), Color("62b9ef"), Color("d5af68")]
const LEGACY_COLORS := [Color("a3aea8"),Color("62b9ef"),Color("bf93f4")]
const PrintSkin = preload("res://redesign/ui/part_card_skin.gd")
## Kept switchable for same-model before/after QA, not a player setting.
static var printed := true
## Darker rail shade under the bright line, and a faint fill for the 에픽 card.
const SHADES := [Color("56625d"), Color("235f84"), Color("5d3d8f")]
const EPIC_TINT := Color(0.75, 0.58, 0.96, 0.11)
const BARS := [1, 2, 3]
const EquipmentArt = preload("res://redesign/part_equipment_art.gd")
const MATERIAL_COLORS := [Color("a3a596"), Color("c59b65"), Color("e6d6ad")]
const MATERIAL_SHADES := [Color("51564b"), Color("705539"), Color("81704d")]

static func color(grade: int) -> Color:
	if printed: return COLORS[clampi(grade,0,2)]
	if EquipmentArt.enabled: return MATERIAL_COLORS[clampi(grade, 0, 2)]
	return LEGACY_COLORS[clampi(grade, 0, 2)]

static func printed_active() -> bool:
	return printed and EquipmentArt.enabled

static func shade(grade: int) -> Color:
	if printed_active(): return COLORS[clampi(grade,0,2)].darkened(0.45)
	if EquipmentArt.enabled: return MATERIAL_SHADES[clampi(grade, 0, 2)]
	return SHADES[clampi(grade, 0, 2)]

static func draw_surface(canvas: CanvasItem, rect: Rect2, grade: int, selected: bool = false, dim: bool = false, split_y: float=-1.0) -> void:
	if printed_active():
		PrintSkin.draw(canvas,rect,grade,selected,dim,split_y)
		return
	var r := rect
	var base := Color("252722") if grade <= 0 else Color("2e2920") if grade == 1 else Color("302c23")
	if selected: base = base.lightened(0.065)
	if dim: base = base.darkened(0.2)
	canvas.draw_rect(r, Color("121410"))
	canvas.draw_rect(r.grow(-2), base)
	canvas.draw_rect(Rect2(r.position+Vector2(2,2),Vector2(r.size.x-4,2)), shade(grade))
	canvas.draw_rect(Rect2(r.position+Vector2(2,r.size.y-4),Vector2(r.size.x-4,2)), Color("171915"))
	if selected:
		canvas.draw_rect(r.grow(-1),Color("d2ad6b"),false,2)
		canvas.draw_rect(Rect2(r.position+Vector2(4,r.size.y-5),Vector2(r.size.x-8,2)),Color("d2ad6b"))

## Frame drawn over a card's rect (inset so the card's own border and selection stay visible).
static func draw_frame(canvas: CanvasItem, rect: Rect2, grade: int, dim: bool = false) -> void:
	if printed_active(): return # The printed surface already owns its thin perimeter.
	if EquipmentArt.enabled:
		_draw_material_frame(canvas, rect, grade, dim)
		return
	if grade <= 0 or rect.size.x < 24.0 or rect.size.y < 24.0: return
	var c := color(grade)
	var d := shade(grade)
	if dim:
		c = c.darkened(0.35); d = d.darkened(0.35)
	var r := rect.grow(-3.0)
	if grade >= 2:
		canvas.draw_rect(r, EPIC_TINT)
		canvas.draw_rect(r.grow(-1.0), Color(c, 0.55), false, 1.0)
	# Top rail: bright 2px line on a 1px shade.
	var rail_w := r.size.x - 16.0
	var rail_h := 2.0 if grade == 1 else 3.0
	canvas.draw_rect(Rect2(r.position + Vector2(8, 0), Vector2(rail_w, rail_h)), c)
	canvas.draw_rect(Rect2(r.position + Vector2(8, rail_h), Vector2(rail_w, 1)), d)
	var arm := 7.0 if grade == 1 else 10.0
	var corners: Array = [[r.position, Vector2(1, 1)], [r.end, Vector2(-1, -1)]]
	if grade >= 2: corners += [[Vector2(r.end.x, r.position.y), Vector2(-1, 1)], [Vector2(r.position.x, r.end.y), Vector2(1, -1)]]
	for corner in corners:
		_bracket(canvas, corner[0], corner[1], arm, c)
	if grade >= 2:
		# Rivet: a small diamond in the top rail's middle.
		var m := Vector2(r.position.x + r.size.x * 0.5, r.position.y + 1)
		canvas.draw_rect(Rect2(m + Vector2(-2, -1), Vector2(4, 6)), c)
		canvas.draw_rect(Rect2(m + Vector2(-4, 1), Vector2(8, 2)), c)
		canvas.draw_rect(Rect2(m + Vector2(-1, 1), Vector2(2, 2)), d)

static func _draw_material_frame(canvas: CanvasItem, rect: Rect2, grade: int, dim: bool) -> void:
	if rect.size.x < 24 or rect.size.y < 24: return
	var metal := color(grade).darkened(0.3 if dim else 0.0)
	var r := rect.grow(-3)
	# Recessed steel edge; stronger fittings stay local to the expensive parts.
	canvas.draw_rect(r,shade(grade),false,1)
	var length := 8.0 if grade == 0 else 13.0
	canvas.draw_rect(Rect2(r.position+Vector2(2,0),Vector2(length,2)),metal)
	canvas.draw_rect(Rect2(Vector2(r.end.x-length-2,r.end.y-2),Vector2(length,2)),metal)
	if grade >= 1:
		canvas.draw_rect(Rect2(r.position+Vector2(0,4),Vector2(3,minf(18,r.size.y-10))),metal)
		for i in range(2): canvas.draw_rect(Rect2(r.position+Vector2(7+i*5,4),Vector2(2,3)),shade(grade))
	if grade >= 2:
		# Ivory ceramic end-caps and a small red mechanical seal, no colored aura.
		for x in [r.position.x+3,r.end.x-12]:
			canvas.draw_rect(Rect2(Vector2(x,r.position.y+1),Vector2(9,4)),metal)
		canvas.draw_rect(Rect2(Vector2(r.end.x-7,r.position.y+7),Vector2(3,7)),Color("985744"))

static func _bracket(canvas: CanvasItem, at: Vector2, dir: Vector2, arm: float, c: Color) -> void:
	var x0 := at.x if dir.x > 0 else at.x - arm
	var y0 := at.y if dir.y > 0 else at.y - 2.0
	canvas.draw_rect(Rect2(Vector2(x0, y0), Vector2(arm, 2)), c)
	var x1 := at.x if dir.x > 0 else at.x - 2.0
	var y1 := at.y if dir.y > 0 else at.y - arm
	canvas.draw_rect(Rect2(Vector2(x1, y1), Vector2(2, arm)), c)

## Grade bars (1·2·3 short blocks), shared with the card rail.
static func draw_bars(canvas: CanvasItem, at: Vector2, grade: int) -> void:
	if printed_active(): return # Rarity is the card, not an ordinal badge.
	for i in range(BARS[clampi(grade, 0, 2)]):
		canvas.draw_rect(Rect2(at + Vector2(i * 8, 0), Vector2(5, 6)), color(grade))

## Adds (or updates) the frame overlay on a card control. grade < 0 removes it.
static func attach(card: Control, grade: int, dim: bool = false) -> void:
	var frame: Control = card.get_node_or_null("GradeFrame")
	if grade < (0 if EquipmentArt.enabled else 1):
		if frame != null: frame.hide(); frame.queue_free()
		return
	if frame == null:
		frame = preload("res://redesign/ui/part_grade_frame.gd").new()
		frame.name = "GradeFrame"
		card.add_child(frame)
		card.move_child(frame, 0)
	frame.grade = grade
	frame.dim = dim
	frame.sync_native_caption()
	frame.show()
	frame.queue_redraw()
