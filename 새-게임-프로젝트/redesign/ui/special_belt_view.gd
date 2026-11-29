extends Control
## 탄띠 (2026-11-28, 사용자: "탄띠가 어디에 있다는거야? 내가 못 찾는건가" → "진행해주고"): the special pile's
## limit as an object — one loop per slot of the 탄띠 (special_hand.gd pile_capacity), each holding a
## special in its family colour (special_round_face.gd), empty loops dark. Shown in the map header and
## in the reward screen, where it also shows the round coming in and the one going out.
##  - `incoming`: the special the reward would add (a ghost in the next empty loop; on a full belt the
##    loop of `outgoing` shows it instead);
##  - `outgoing`: the special picked to make room (crossed out);
##  - `fresh`: loops that just opened (a new region) flash once.
const Content = preload("res://redesign/content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const SpecialFace = preload("res://redesign/special_round_face.gd")
const HudSkin = preload("res://redesign/combat_material/skin.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
const LOOP := Vector2(12, 22)
const GAP := 3.0
const GOLD := Color("f3cf73")
const INK := Color("e1dccc")
const MUTED := Color("a5a294")
const DANGER := Color("ff6f61")

## The capacity the map last showed (per session): a larger one opens new loops with a flash.
static var seen_capacity := -1

var rounds: Array = []
var capacity := 0
var incoming := ""
var outgoing := ""
var fresh := 0
var flash := 0.0:
	set(value):
		flash = value
		queue_redraw()

func _init() -> void:
	name = "SpecialBelt"
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func setup(deck: Array, cap: int, in_id: String = "", out_id: String = "") -> void:
	rounds = []
	for id in deck:
		if not SpecialHand.is_basic(str(id)) and Content.AMMO.has(str(id)): rounds.append(str(id))
	# Grouped by family, so a build reads at a glance.
	rounds.sort_custom(func(a, b): return Content.source_id(a) < Content.source_id(b) if Content.source_id(a) != Content.source_id(b) else a < b)
	capacity = cap
	incoming = in_id if Content.AMMO.has(in_id) and not SpecialHand.is_basic(in_id) else ""
	outgoing = out_id
	var counts := {}
	for id in rounds: counts[str(Content.AMMO[id].name)] = int(counts.get(str(Content.AMMO[id].name), 0)) + 1
	var parts: PackedStringArray = []
	for key in counts: parts.append("%s %d" % [key, counts[key]])
	# 2026-11-28 (사용자: "탄띠가 무슨 의미인지 잘 이해가 안가"): the label says what it counts.
	tooltip_text = "가진 특수탄 %d장 / 최대 %d장\n특수탄은 이 수까지만 가질 수 있습니다. 가득 차면 새 특수탄은 가진 특수탄 1장과 바꿔야 받습니다.\n구역을 지날 때마다 최대 수가 2장씩 늘어납니다(최대 %d장). 일반탄은 따로 셉니다.\n%s" % [rounds.size(), capacity, SpecialHand.PILE_MAX, " · ".join(parts)]
	custom_minimum_size = Vector2(_label_width() + 8 + _loops() * (LOOP.x + GAP) + 8, 30)
	queue_redraw()

## Called once the view is in the tree: loops opened since the last look flash.
func reveal_growth() -> void:
	if seen_capacity >= 0 and capacity > seen_capacity:
		fresh = capacity - seen_capacity
		flash = 1.0
		var t := create_tween()
		t.tween_property(self, "flash", 0.0, 1.2).set_delay(0.3)
		t.finished.connect(func(): fresh = 0)
	seen_capacity = capacity

func _loops() -> int:
	return maxi(capacity, rounds.size())

func _label() -> String:
	return "특수탄 %d/%d" % [rounds.size(), capacity]

func _label_width() -> float:
	return FONT.get_string_size(_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x

func _draw() -> void:
	var full := rounds.size() >= capacity
	var ink := DANGER if rounds.size() > capacity else (GOLD if full else INK)
	var y := (size.y - FONT.get_height(16)) * 0.5 + FONT.get_ascent(16)
	draw_string(FONT, Vector2(0, roundf(y)), _label(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
	# The strap: a dark band the loops sit on.
	var x0 := _label_width() + 8
	var strap := Rect2(x0 - 3, (size.y - LOOP.y) * 0.5 - 3, _loops() * (LOOP.x + GAP) + 3, LOOP.y + 6)
	draw_style_box(HudSkin.box("panel"), strap)
	var top := (size.y - LOOP.y) * 0.5
	var ghost_done := false
	for i in range(_loops()):
		var r := Rect2(x0 + i * (LOOP.x + GAP), top, LOOP.x, LOOP.y)
		if i < rounds.size():
			var id: String = rounds[i]
			var crossed: bool = not outgoing.is_empty() and id == outgoing and rounds.find(outgoing) == i
			_shell(r, incoming if crossed and not incoming.is_empty() else id, 1.0)
			if crossed:
				draw_rect(r.grow(1), DANGER, false, 1)
				if incoming.is_empty():
					draw_line(r.position, r.end, DANGER, 2)
			if i >= capacity: draw_rect(r.grow(1), DANGER, false, 1)
		else:
			draw_rect(r, Color("0b110a"))
			draw_rect(r, Color("434c3e"), false, 1)
			if not incoming.is_empty() and not ghost_done:
				_shell(r, incoming, 0.55)
				draw_rect(r.grow(1), GOLD, false, 1)
				ghost_done = true
			elif fresh > 0 and i >= capacity - fresh:
				draw_rect(r.grow(1), Color(GOLD, flash), false, 2)

## One shell in a loop: case and tip in the family colour, a growth mark for grown rounds.
func _shell(r: Rect2, id: String, alpha: float) -> void:
	var tone := SpecialFace.color(id)
	var body := Rect2(r.position + Vector2(2, 6), Vector2(r.size.x - 4, r.size.y - 7))
	draw_rect(Rect2(r.position + Vector2(3, 2), Vector2(r.size.x - 6, 4)), Color(tone.lightened(0.25), alpha))
	draw_rect(body, Color(tone, alpha))
	draw_rect(Rect2(body.position + Vector2(0, body.size.y - 3), Vector2(body.size.x, 3)), Color(tone.darkened(0.45), alpha))
	draw_rect(Rect2(body.position, Vector2(1, body.size.y)), Color(tone.lightened(0.35), alpha))
	if Content.Growth.level(id, Content.AMMO) > 0:
		draw_rect(Rect2(r.position + Vector2(r.size.x * 0.5 - 1, 8), Vector2(2, 2)), Color(1, 1, 1, alpha))
