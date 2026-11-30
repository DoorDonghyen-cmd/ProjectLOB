extends RefCounted
## 특수탄의 카드 얼굴 (2026-11-27, 사용자: "특수탄이 뭔가 특수탄 같이 안 느껴져 카드 형태가 일반탄이랑
## 같아서"). Basic rounds keep the plain printed card; every special round adds, on the same card:
##  - a name band in its family colour (철갑 steel blue, 연타 amber, 소이 orange, 전격 cyan, 증폭 violet …),
##  - a colour stripe down the left edge and a lit well behind its art,
##  - a small gem in the top-left corner (the mark of a special round).
## The same face in the loading screen (hand_loading.gd draw_card) and in the console's magazine row
## (sync_mark on each Face%d), so a special reads as special wherever it sits. Rules are not touched.
const Content = preload("res://redesign/content.gd")
const Visual = preload("res://redesign/ammo_visual.gd")

## 탄환 v3 8계열 (2026-11-30 아트 마감 점검, docs/qa/reports/art_finish_v3_2026-11-30): 관통/감속 (sky blue)
## and 증폭/차단 (violet) shared a hue, and 관통 · 차단 merged for deutan viewers (ΔE 1.1). Re-spread with
## ui-craft R-5 / C-1: 관통 steel grey, 전격 cyan, 소이 orange, 충격 green, 증폭 violet, 연타 gold, 감속
## cold blue, 차단 red — smallest pair ΔE 30 normal, 9.9 protan, 12.9 deutan, 15.8 tritan. The gem's
## shape tells the kind too (탄두 ◆ · 장약 ● · 희귀 brass square), so colour is never the only cue.
const FAMILY := {
	"pierce": Color("b8c4c8"), "precise": Color("e3b25c"), "bore": Color("ef8f55"), "detonate": Color("e8794e"),
	"spread": Color("f0a46c"), "arc": Color("4fd0e8"), "disrupt": Color("7ab8de"), "charge": Color("c07ee0"),
	"charge_heat": Color("d68a7a"), "charge_hot": Color("e57d64"), "sequence": Color("d9c27a"), "push": Color("93cf78"),
	"chase": Color("b6d36a"), "bypass": Color("7fcfae"), "shatter": Color("b8c4c8"), "cool": Color("8fc4e8"),
	"vent": Color("9bbfd2"), "prepare": Color("b9cca5"), "twin": Color("f0c050"), "aim": Color("8fd0b0"),
	"brake": Color("7aa8ff"), "jam": Color("d65f5f"),
}
## 희귀 카드 (ammo_v3 RARE): brass, the colour 에픽 parts already wear.
const RARE := Color("d9b45a")

static func rare(id: String) -> bool:
	return bool(Content.AMMO.get(id, {}).get("rare", false))

static func special(id: String) -> bool:
	return Content.AMMO.has(id) and Content.source_id(id) != "basic"

static func color(id: String) -> Color:
	if rare(id): return RARE
	var source := Content.source_id(id)
	if FAMILY.has(source): return FAMILY[source]
	return Visual.COLORS.get(id, Color("cbd3d2"))

## The accent over a printed card face. `name_box`: where the name sits; `art`: where the round's art
## sits (both in the canvas's coordinates). Draw after the paper and before the text.
static func accent(c: CanvasItem, r: Rect2, id: String, name_box: Rect2, art: Rect2, dim: bool = false) -> void:
	if not special(id): return
	var tone := color(id)
	if dim: tone = tone.darkened(0.35)
	var band := Rect2(r.position.x + 4, name_box.position.y - 1, r.size.x - 8, name_box.size.y + 3).abs()
	c.draw_rect(band, tone.darkened(0.62))
	c.draw_rect(Rect2(band.position, Vector2(band.size.x, 1)), tone.darkened(0.15))
	c.draw_rect(Rect2(band.position + Vector2(0, band.size.y - 1), Vector2(band.size.x, 1)), tone.darkened(0.75))
	# The left stripe, from under the band to the foot of the card.
	var stripe_top := band.end.y + 2
	c.draw_rect(Rect2(r.position.x + 4, stripe_top, 3, maxf(0.0, r.end.y - 10 - stripe_top)), tone.darkened(0.25))
	# A lit well behind the art: a stepped pixel glow, not a gradient.
	var well := art.grow(3)
	c.draw_rect(well, Color(tone, 0.16))
	c.draw_rect(well.grow(-2), Color(tone, 0.14))
	c.draw_rect(Rect2(well.position + Vector2(2, well.size.y - 2), Vector2(well.size.x - 4, 2)), Color(tone, 0.35))
	# The gem tells the kind by shape: a diamond for a round that fires (탄두), a round dot for one that
	# rides on the next attack (장약), a framed brass square for a rare card, which also gets a brass rim.
	var g := r.position + Vector2(6, 4)
	if rare(id):
		c.draw_rect(Rect2(g + Vector2(-1, -1), Vector2(7, 7)), tone.darkened(0.55))
		c.draw_rect(Rect2(g + Vector2(-1, -1), Vector2(7, 7)), tone.lightened(0.25), false, 1)
		c.draw_rect(Rect2(g + Vector2(1, 1), Vector2(3, 3)), tone.lightened(0.1))
		c.draw_rect(r.grow(-2), tone.darkened(0.1) if not dim else tone.darkened(0.45), false, 1)
	elif not Content.is_attack(id):
		c.draw_rect(Rect2(g + Vector2(1, 0), Vector2(3, 5)), tone)
		c.draw_rect(Rect2(g + Vector2(0, 1), Vector2(5, 3)), tone)
		c.draw_rect(Rect2(g + Vector2(1, 1), Vector2(2, 2)), tone.lightened(0.3))
	else:
		c.draw_rect(Rect2(g + Vector2(2, 0), Vector2(1, 5)), tone.lightened(0.2))
		c.draw_rect(Rect2(g + Vector2(0, 2), Vector2(5, 1)), tone.lightened(0.2))
		c.draw_rect(Rect2(g + Vector2(1, 1), Vector2(3, 3)), tone)

## A basic round the neighbour effect changed: a teal dashed edge and a small "바뀜" mark in the
## corner where a placed card's gem sits — it is not one of the bag's special rounds.
static func changed_edge(c: CanvasItem, r: Rect2) -> void:
	var teal := Color("5cdddc")
	var inner := r.grow(-3)
	var x := inner.position.x
	while x < inner.end.x - 3:
		c.draw_rect(Rect2(x, inner.position.y, 4, 2), teal)
		c.draw_rect(Rect2(x, inner.end.y - 2, 4, 2), teal)
		x += 8
	var y := inner.position.y
	while y < inner.end.y - 3:
		c.draw_rect(Rect2(inner.position.x, y, 2, 4), teal)
		c.draw_rect(Rect2(inner.end.x - 2, y, 2, 4), teal)
		y += 8
	c.draw_rect(Rect2(r.position + Vector2(4, 2), Vector2(7, 7)), Color("10262a"))
	c.draw_rect(Rect2(r.position + Vector2(4, 2), Vector2(7, 7)), teal, false, 1)
	c.draw_rect(Rect2(r.position + Vector2(6, 4), Vector2(3, 3)), teal)

## The name's colour on a special card: light, tinted by the family.
static func name_ink(id: String, plain: Color) -> Color:
	return color(id).lightened(0.55) if special(id) else plain

## The console's magazine row: one accent layer per Face%d, between the card paper and its labels.
## `changed`: 1 = a basic round the neighbour effect changed (teal dashed edge), 0 = not, -1 = keep.
static func sync_mark(face: Control, id: String, changed: int = -1) -> void:
	if face == null: return
	var mark := face.get_node_or_null("SpecialMark") as Mark
	if mark == null:
		if not special(id): return
		mark = Mark.new()
		mark.name = "SpecialMark"
		face.add_child(mark)
		face.move_child(mark, mini(1, face.get_child_count() - 1))
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.ammo_id = id
	if changed >= 0: mark.changed = changed == 1
	mark.visible = special(id)
	mark.queue_redraw()
	var label := face.get_node_or_null("Name" + str(face.name).trim_prefix("Face")) as Label
	if label != null: label.add_theme_color_override("font_color", name_ink(id, Color("e1dccc")))

class Mark extends Control:
	var ammo_id := ""
	var changed := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		# The console card: name label at 22..40, art at (12, 43) 18×30 (combat_hud.tscn Face%d).
		load("res://redesign/special_round_face.gd").accent(self, Rect2(Vector2.ZERO, size), ammo_id, Rect2(0, 22, size.x, 18), Rect2(12, 43, 18, 30))
		if changed: load("res://redesign/special_round_face.gd").changed_edge(self, Rect2(Vector2.ZERO, size))
