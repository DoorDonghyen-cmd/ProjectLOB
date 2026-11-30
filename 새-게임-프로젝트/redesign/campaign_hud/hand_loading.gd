extends Control
## 특수탄 손패 장전 (docs/direction/special-hand-loading.md · hand-build-v2.md). On a fresh magazine of
## a hand-loading run the loading happens in the console itself.
## 2026-11-27 (사용자: "드래그 앤 드랍도 지원이 되어야" → "UI / UX 적인 부분과 디자인 그리고 연출적인
## 부분이 많이 다듬어져야"): the cards are objects that stay alive and move —
##  - the console's magazine row becomes chambers: waiting chambers show the basic round that will
##    fill them (a ghost), neighbour-changed rounds turn over to their new face (teal), the slot a
##    position part pays carries its mark (×2 · ×3 · 끝);
##  - the hand rises from the console on a rack and is dealt card by card; each card shows its
##    neighbour effect as arrows and the round it makes (or +2);
##  - drag a card onto a chamber (the chamber previews the result before you let go), drag a placed
##    card to another chamber or back to the rack; click a card then a chamber; click a card twice or
##    keys 1~9 for the first chamber it fits; click or right-click a placed card to take it back;
##  - the console's action keys become 자동 배치 [Y] · 모두 빼기 [Bksp] · 장전 완료 [Space / Enter / X].
##    장전 완료 never fires (2026-11-28, 사용자: "특수탄 장착 후 자동 발사를 하면 안될 것 같아 이러면 몇
##    발 쏠건지 제어가 안되어서 장전 후 발사 하는 스텝으로"): the HUD's own fire step follows, with its
##    volley choice.
## Motion follows 설정 → 연출 속도 (instant: no motion). The fight waits while it is open (overlay_open).
## Node names (Hand_i, Slot_i, HandTray, HandAuto, HandClear, HandDone) are what the checks press.
const SpecialHand = preload("res://redesign/special_hand.gd")
const Content = preload("res://redesign/content.gd")
const Art = preload("res://redesign/ammo_art.gd")
const Printed = preload("res://redesign/ui/part_card_skin.gd")
const SpecialFace = preload("res://redesign/special_round_face.gd")
const HudSkin = preload("res://redesign/combat_material/skin.gd")
const FrameScript = preload("res://redesign/combat_material/frame.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
const LARGE = preload("res://assets/fonts/NeoDunggeunmoPro-Regular.ttf")
const GOLD := Color("f3cf73")
const INK := Color("e1dccc")
const MUTED := Color("a5a294")
const DIM := Color("6f7466")
const SELECT := Color("5cdddc")
const DANGER := Color("ff6f61")
const FIRE_INK := Color("2a1810")
const SHADOW := Color(0.0, 0.0, 0.0, 0.45)
const PAD := 8.0
const HEADER := 26.0
const BAND := 24.0
const LIFT := 8.0
## The console's own action keys hide under the loading's keys (their cost lines reach below), and
## its magazine line (count, combo note) waits until the magazine is loaded; the heat gauge stays.
const COVERED := ["Cool", "Reload", "Fire", "CountGroup", "ComboLine"]

signal finished(fired: bool)

var hud
var selected := -1
var note := ""
var info := ""
var info_anchor := 0.0
var dragging: Dictionary = {}
var hover_slot := -1
var hover_preview: Array = []
var slot_rects: Array = []
var face_size := Vector2(76, 96)
var tray: Control
var info_plate: Control
var hand_buttons: Array = []
var slot_buttons: Array = []
var chips: Array = []
var covered: Dictionary = {}
var last_preview: Array = []
var closing := false
var tweens: Array = []
var by_channel: Dictionary = {}

func _init(owner) -> void:
	hud = owner
	name = "HandLoading"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var type := Theme.new()
	type.default_font = FONT
	type.default_font_size = 16
	theme = type

func s() -> Dictionary:
	return hud.model.s

func _ready() -> void:
	SpecialHand.deal(s(), int(hud.model.capacity()))
	get_viewport().size_changed.connect(_on_resized)
	for id in COVERED:
		var node: CanvasItem = (hud.node(id) as CanvasItem) if hud.has_method("node") else null
		if node != null:
			covered[id] = node.modulate
			node.modulate = Color(1, 1, 1, 0)
	layout()
	last_preview = SpecialHand.preview(s())
	sync(true)
	_rise()
	_play("reload")

func _exit_tree() -> void:
	for id in covered:
		var node := hud.node(id) as CanvasItem
		if node != null: node.modulate = covered[id]

func _on_resized() -> void:
	if is_inside_tree(): _relayout.call_deferred()

func _relayout() -> void:
	if closing or not is_inside_tree(): return
	_stop_all()
	for chip in chips: (chip as Control).modulate.a = 1.0; (chip as Control).scale = Vector2.ONE
	layout()
	sync(false, Vector2.INF, true)

## The console settles its layout after the loading opens (fit_console): follow its magazine row.
func _process(_delta: float) -> void:
	if closing or slot_rects.is_empty() or not dragging.is_empty(): return
	var now := _hud_rect("Round0")
	if now.size.x >= 4 and not now.is_equal_approx(slot_rects[0]): _relayout()

# --- motion -------------------------------------------------------------------------------------

func instant() -> bool:
	return str(hud.host.preferences.data.get("motion", "normal")) == "instant"

## A duration at 연출 속도 기본; faster settings shorten it.
func seconds(value: float) -> float:
	return value * maxf(0.3, float(hud.host.preferences.motion_scale())) / 0.8

## Whether a loading motion is still running (the checks wait for it).
func animating() -> bool:
	tweens = tweens.filter(func(t): return t != null and t.is_valid() and t.is_running())
	return not tweens.is_empty()

## One motion per node and channel: a new move replaces the one still running (relayout, quick
## changes), so a card never keeps sliding toward an old place.
func _tween(node: Node, channel: String = "move") -> Tween:
	var key := "%d:%s" % [node.get_instance_id(), channel]
	var old: Tween = by_channel.get(key, null)
	if old != null and old.is_valid(): old.kill()
	var tween := node.create_tween().set_parallel(true)
	tweens.append(tween)
	by_channel[key] = tween
	return tween

func _stop_all() -> void:
	for tween in tweens:
		if tween != null and tween.is_valid(): tween.kill()
	tweens.clear()
	by_channel.clear()

func _play(cue: String, pitch: float = 1.0) -> void:
	if hud.host != null and hud.host.get("feedback") != null: hud.host.feedback.play(cue, false, pitch)

## The rack rises out of the console when the loading opens.
func _rise() -> void:
	if instant() or tray == null: return
	var rest := tray.position
	tray.position = rest + Vector2(0, 24)
	tray.modulate.a = 0.0
	var t := _tween(tray)
	t.tween_property(tray, "position", rest, seconds(0.18)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(tray, "modulate:a", 1.0, seconds(0.12))
	if keys_plate != null:
		var keys_rest := keys_plate.position
		keys_plate.position = keys_rest + Vector2(0, 24)
		keys_plate.modulate.a = 0.0
		var k := _tween(keys_plate)
		k.tween_property(keys_plate, "position", keys_rest, seconds(0.18)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		k.tween_property(keys_plate, "modulate:a", 1.0, seconds(0.12))

# --- layout -------------------------------------------------------------------------------------

func _hud_rect(id: String) -> Rect2:
	var node: Control = (hud.node(id) as Control) if hud != null and hud.has_method("node") else null
	if node == null or not node.visible or node.size.x < 4: return Rect2()
	var rect := node.get_global_rect()
	rect.position -= get_global_rect().position
	return rect

## The chambers over the console's own round cards.
func _slot_rects(count: int) -> Array:
	var rects: Array = []
	var step := 82.0
	for i in range(count):
		var r := _hud_rect("Round%d" % i)
		if r.size.x < 4:
			if i > 0: r = Rect2(Rect2(rects[i - 1]).position + Vector2(step, 0), Rect2(rects[i - 1]).size)
			else: r = Rect2(Vector2(16, size.y - 120), Vector2(76, 104))
		elif i == 1: step = r.position.x - Rect2(rects[0]).position.x
		rects.append(r)
	return rects

func _action_rect(id: String, index: int) -> Rect2:
	var r := _hud_rect(id)
	if r.size.x >= 4: return r
	var w := 220.0
	return Rect2(Vector2(size.x - w - 12, size.y - 3 * 56.0 - 12 + index * 56.0), Vector2(w, 48))

## The face of a chamber (cards rest 8px below the row's top, as in the console).
func face_rect(slot: int) -> Rect2:
	var r: Rect2 = slot_rects[slot]
	return Rect2(r.position + Vector2(0, 8), r.size - Vector2(0, 8))

func slot_gap() -> float:
	if slot_rects.size() < 2: return 6.0
	return clampf(Rect2(slot_rects[1]).position.x - Rect2(slot_rects[0]).position.x - face_size.x, 2.0, 12.0)

## A card's parts by slot offset (확장 = 성장, special_hand.gd): its own slot(s) and, for a grown
## special, the slots its extension takes. {own, ext, span}.
func unit_layout(id: String) -> Dictionary:
	var at := 10
	var ext: Array = SpecialHand.extension_slots(s(), id, at)
	var own: Array = []
	for k in range(Content.slot_cost(id)): own.append(at + k)
	var all: Array = ext + own
	all.sort()
	var first: int = all[0]
	return {"own": own.map(func(i): return i - first), "ext": ext.map(func(i): return i - first), "span": all.size()}

func unit_width(id: String) -> float:
	var span: int = unit_layout(id).span
	return face_size.x * span + slot_gap() * (span - 1)

## The rack's places for the hand, left to right: a grown card is as wide as the slots it takes.
## Squeezed when a large hand would not fit.
func hand_rects() -> Array:
	var hand: Array = s().get("special_hand", [])
	var widths: Array = hand.map(func(id): return unit_width(str(id)))
	var total := 0.0
	for w in widths: total += float(w) + 8.0
	# Overlap only as much as needed for the last card to end inside the rack.
	var room := tray.size.x - PAD * 2
	var squeeze := 1.0
	if total - 8.0 > room and widths.size() > 1:
		var last := float(widths.back())
		squeeze = clampf((room - last) / maxf(1.0, total - last - 8.0), 0.0, 1.0)
	var x := tray.position.x + PAD
	var rects: Array = []
	for w in widths:
		rects.append(Rect2(Vector2(x, tray.position.y + PAD + HEADER + LIFT), Vector2(float(w), face_size.y + BAND)))
		x += (float(w) + 8.0) * squeeze
	return rects

## Header width the rack needs before the hint chips: title and shells.
func _header_width() -> float:
	return FONT.get_string_size("특수탄 장전", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 16 + SpecialHand.inserts(s()) * 12 + 12

func _legend() -> Array:
	var count: int = mini(9, maxi(1, s().get("special_hand", []).size() + SpecialHand.placed_count(s())))
	return [["끌기", "칸에 놓기"], ["1~%d" % count, "빠른 장전"], ["우클릭", "회수"]]

func _legend_width() -> float:
	var w := 0.0
	for item in _legend(): w += keycap_width(str(item[0])) + 4 + FONT.get_string_size(str(item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 12
	return w

func layout() -> void:
	for node in [tray, info_plate, keys_plate] + slot_buttons:
		if node != null and is_instance_valid(node):
			remove_child(node); node.queue_free()
	for id in ["HandAuto", "HandClear", "HandDone"]:
		if has_node(id):
			var old := get_node(id)
			remove_child(old); old.queue_free()
	slot_buttons.clear()
	var plan := SpecialHand.slots(s())
	slot_rects = _slot_rects(plan.size())
	var first: Rect2 = slot_rects[0] if not slot_rects.is_empty() else Rect2(Vector2(16, size.y - 120), Vector2(76, 104))
	face_size = Vector2(first.size.x, first.size.y - 8)
	var right_edge := _action_rect("Cool", 0).position.x - 10.0
	var cards_width := PAD * 2 - 8.0
	for id in s().get("special_hand", []) + SpecialHand.slots(s()).filter(func(c): return not str(c).is_empty() and str(c) != SpecialHand.SPAN):
		cards_width += unit_width(str(id)) + 8.0
	var wanted := maxf(cards_width, _header_width() + _legend_width() + PAD * 2)
	var height := PAD + HEADER + LIFT + face_size.y + BAND + PAD
	tray = Rack.new(self)
	tray.name = "HandTray"
	tray.size = Vector2(minf(wanted, maxf(240.0, right_edge - first.position.x + 6.0)), height).round()
	tray.position = Vector2(first.position.x - 6.0, maxf(4.0, first.position.y - 4.0 - height)).round()
	_place_tray(cards_width, right_edge)
	add_child(tray)
	move_child(tray, 0)
	keys_plate = null
	if keys_aside:
		keys_plate = KeyPlate.new(self)
		keys_plate.name = "HandKeys"
		keys_plate.position = keys_box.position
		keys_plate.size = keys_box.size
		add_child(keys_plate)
		move_child(keys_plate, 1)
	for i in range(plan.size()):
		var slot := Chamber.new(self, i)
		slot.name = "Slot_%d" % i
		var r: Rect2 = slot_rects[i]
		slot.position = r.position
		slot.size = r.size
		slot.pivot_offset = r.size * 0.5
		add_child(slot)
		move_child(slot, 1 + i)
		slot_buttons.append(slot)
	info_plate = InfoPlate.new(self)
	info_plate.name = "HandInfo"
	add_child(info_plate)
	_action_button("HandAuto", "자동 배치", "Y", "cool", _action_rect("Cool", 0), auto_place)
	_action_button("HandClear", "모두 빼기", "Bksp", "reload", _action_rect("Reload", 1), clear_all)
	# 장전 완료 takes the fire key's place; the fire step (volley choice) comes after it.
	_action_button("HandDone", "장전 완료", "Space", "fire", _action_rect("Fire", 2), done.bind(false))
	_refresh_tooltips()
	_shade_part_strip()

## The equipped-part row under the stage shares the key plate's corner: it fades while the plate is
## over it (as the rack covered it before 11-30) and returns with the console's lines on close. The
## parts a chamber pays still show as chamber tags.
func _shade_part_strip() -> void:
	var strip: Control = (hud.node("PartStrip") as Control) if hud.has_method("node") else null
	if strip == null: return
	var hit := keys_plate != null and strip.is_visible_in_tree() and strip.get_global_rect().intersects(keys_plate.get_global_rect())
	if hit and not covered.has("PartStrip"):
		covered["PartStrip"] = strip.modulate
		strip.modulate = Color(1, 1, 1, 0)
	elif not hit and covered.has("PartStrip"):
		strip.modulate = covered["PartStrip"]
		covered.erase("PartStrip")

## 장전 판 자리 (2026-11-30, 아트 마감 1번 '장전 판이 주인공을 가린다'): the rack opens just past
## the hero, only as wide as its cards and title, and its key legend moves to a small plate under the
## hero's feet, so the hero stays in the picture through every loading. Without a known hero, when
## the plate would not fit below the feet, or when the cards would not fit between the hero and the
## console keys (a v2 hand with a grown card at 1920), the rack keeps the magazine's left end with the
## legend in its header — cards never overlap, a grown card's width is its rule.
## `placement` draws the compared places for tests/hand_rack_placement_review.gd only: "left" (before
## 11-30), "right" (docked against the console keys), "beside" (past the hero, legend in the header).
static var placement := ""
var keys_aside := false

func _place_tray(cards_width: float, right_edge: float) -> void:
	keys_aside = false
	keys_box = Rect2()
	var left := tray.position.x
	var right := right_edge + 6.0
	var hero := hero_rect()
	match placement:
		"left": pass
		"right": tray.position.x = maxf(left, right - tray.size.x)
		"beside":
			if hero.size.x >= 4: tray.position.x = clampf(hero.end.x + 8.0, left, maxf(left, right - tray.size.x))
		_:
			var keys := Rect2(Vector2(left, tray.position.y + tray.size.y - _keys_size().y), _keys_size())
			var width := minf(tray.size.x, maxf(cards_width, _header_width() + PAD * 2))
			var from := maxf(hero.end.x + 8.0, keys.end.x + 6.0)
			if hero.size.x >= 4 and keys.position.y >= hero.end.y + 2.0 and from + width <= right:
				keys_aside = true
				keys_box = keys
				tray.size.x = width
				tray.position.x = from
	tray.position = tray.position.round()
	tray.size = tray.size.round()

## The hero's drawn box on the battle board down to the feet, in this panel's space (empty when the
## board has no hero).
func hero_rect() -> Rect2:
	var board: Control = hud.get("board") as Control
	if board == null or not is_instance_valid(board) or not board.has_method("player_feet"): return Rect2()
	var foot: Vector2 = board.player_feet()
	var local := Rect2(foot - Vector2(40, 140), Vector2(180, 140))
	var viewport: SubViewport = board.get("weapon_viewport") as SubViewport
	if viewport != null and is_instance_valid(viewport) and board.has_method("character_scale"):
		var actor := preload("res://redesign/weapon_actor.gd")
		var factor: float = float(board.character_scale()) * actor.BODY_SCALE
		local = Rect2(foot - actor.FOOT * factor, Vector2(float(viewport.size.x), actor.FOOT.y) * factor)
	# The actor's canvas leaves room for the muzzle flash: the hero ends a little past the muzzle.
	if board.has_method("player_muzzle"):
		var muzzle: Vector2 = board.player_muzzle()
		local.size.x = clampf(muzzle.x + 12.0 - local.position.x, 24.0, local.size.x)
	local.position += board.get_global_rect().position - get_global_rect().position
	return local

## The key legend's own plate (keys_aside): one row per key.
const KEY_ROW := 24.0
var keys_box := Rect2()
var keys_plate: Control

func _keys_size() -> Vector2:
	var w := 0.0
	for item in _legend(): w = maxf(w, keycap_width(str(item[0])) + 6 + FONT.get_string_size(str(item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	return Vector2(w + PAD * 2 + 4, KEY_ROW * _legend().size() + PAD * 2 - 4).round()

func draw_keys(c: Control) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), SHADOW)
	c.draw_style_box(HudSkin.box("panel"), r)
	c.draw_rect(Rect2(6, 2, r.size.x - 12, 2), Color("6b7160", 0.8))
	var y := PAD - 2
	for item in _legend():
		var x := PAD + 2 + keycap(c, Vector2(PAD + 2, y), str(item[0]), MUTED) + 6
		text_in(c, str(item[1]), Rect2(x, y - 1, r.size.x - x - PAD, 20), 16, DIM)
		y += KEY_ROW

func _action_button(id: String, text: String, key: String, kind: String, rect: Rect2, callback: Callable) -> Button:
	var b := ActionKey.new(self, key, kind)
	b.name = id
	b.text = text
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_ALL
	# 사격 keeps its keycap at the right; the narrow keys carry it under the label.
	var room := StyleBoxEmpty.new()
	room.content_margin_left = 8
	if kind == "fire": room.content_margin_right = keycap_width(key) + 14
	else:
		room.content_margin_right = 8
		room.content_margin_bottom = 20
	for state in ["normal", "hover", "pressed", "disabled", "focus"]: b.add_theme_stylebox_override(state, room)
	var ink := FIRE_INK if kind == "fire" else INK
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(color, ink)
	if kind == "fire":
		b.add_theme_font_override("font", LARGE)
		b.add_theme_font_size_override("font_size", 32)
	else:
		b.add_theme_font_size_override("font_size", 16)
	var frame := NinePatchRect.new()
	frame.set_script(FrameScript)
	frame.set("kind", kind)
	frame.name = id + "Frame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.show_behind_parent = true
	b.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.pressed.connect(callback)
	add_child(b)
	return b

func _refresh_tooltips() -> void:
	var tags := part_tags(slot_buttons.size())
	for i in range(slot_buttons.size()):
		var tip := "%d번째로 발사" % (i + 1)
		if tags.has(i): tip += " · " + str(tags[i][1])
		(slot_buttons[i] as Control).tooltip_text = tip

# --- the cards ----------------------------------------------------------------------------------

## Match the card objects to the state and move each to its place. `dealt`: the opening deal.
## `from`: where a dropped card comes from (the pointer). `still`: place without motion.
func sync(dealt: bool = false, from: Vector2 = Vector2.INF, still: bool = false) -> void:
	var desired: Array = []
	var hand: Array = s().get("special_hand", [])
	for i in range(hand.size()): desired.append({"id": str(hand[i]), "where": "hand", "index": i})
	var plan := SpecialHand.slots(s())
	for j in range(plan.size()):
		var c := str(plan[j])
		if c.is_empty() or c == SpecialHand.SPAN: continue
		desired.append({"id": c, "where": "slot", "index": j})
	var free: Array = chips.duplicate()
	var pairs: Array = []
	pairs.resize(desired.size())
	for rule in range(3):
		for k in range(desired.size()):
			if pairs[k] != null: continue
			var d: Dictionary = desired[k]
			for chip in free:
				var same: bool = chip.id == d.id
				if rule == 0: same = same and chip.where == d.where and chip.index == d.index
				elif rule == 1: same = same and chip.where == d.where
				if same:
					pairs[k] = chip
					free.erase(chip)
					break
	for chip in free:
		chips.erase(chip)
		remove_child(chip); chip.queue_free()
	# Names: out of the way first, so the new names never collide.
	for chip in chips: chip.name = "Card_%d" % chip.get_instance_id()
	var placed_rows: Array = []
	for k in range(desired.size()):
		var d: Dictionary = desired[k]
		var chip: CardChip = pairs[k]
		var fresh := chip == null
		if fresh:
			chip = CardChip.new(self, str(d.id))
			add_child(chip)
			chips.append(chip)
		var was: String = chip.where
		chip.where = str(d.where)
		chip.index = int(d.index)
		chip.name = ("Hand_%d" if chip.where == "hand" else "Placed_%d") % chip.index
		chip.mouse_filter = Control.MOUSE_FILTER_STOP if chip.where == "hand" else Control.MOUSE_FILTER_IGNORE
		chip.focus_mode = Control.FOCUS_ALL if chip.where == "hand" else Control.FOCUS_NONE
		var target := _chip_rect(chip, hand.size())
		if chip.where == "slot": placed_rows.append(chip)
		if still or instant():
			chip.position = target.position; chip.size = target.size
		elif fresh:
			chip.size = target.size
			chip.position = target.position + Vector2(0, 46)
			chip.modulate.a = 0.0
			var t := _tween(chip)
			var delay := seconds(0.05) * (k if dealt else 0)
			t.tween_property(chip, "position", target.position, seconds(0.22)).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.tween_property(chip, "modulate:a", 1.0, seconds(0.12)).set_delay(delay)
		else:
			var dropped := chip.where == "slot" and was != "slot" and from != Vector2.INF
			if dropped:
				chip.size = target.size
				chip.position = from - target.size * 0.5
			var t := _tween(chip)
			t.tween_property(chip, "position", target.position, seconds(0.10 if dropped else 0.16)).set_trans(Tween.TRANS_BACK if dropped else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			t.tween_property(chip, "size", target.size, seconds(0.12))
			if chip.where == "slot" and was != "slot": chip.pop()
		chip.queue_redraw()
	hand_buttons = chips.filter(func(c): return c.where == "hand")
	hand_buttons.sort_custom(func(a, b): return a.index < b.index)
	# Placed cards over the chambers, the rack's cards over the rack, the note over everything.
	for chip in placed_rows: move_child(chip, get_child_count() - 1)
	for chip in hand_buttons: move_child(chip, get_child_count() - 1)
	if info_plate != null: move_child(info_plate, get_child_count() - 1)
	redraw()
	_focus.call_deferred()

func _chip_rect(chip: CardChip, hand_count: int) -> Rect2:
	if chip.where == "hand":
		var lift := LIFT if chip.index == selected else 0.0
		var rects := hand_rects()
		var r: Rect2 = rects[chip.index] if chip.index < rects.size() else Rect2(tray.position, Vector2(face_size.x, face_size.y + BAND))
		return Rect2(r.position - Vector2(0, lift), r.size)
	var face := face_rect(chip.index)
	if Content.slot_cost(chip.id) == 2 and chip.index + 1 < slot_rects.size(): face = face.merge(face_rect(chip.index + 1))
	# A grown special covers its extension slots too: one card, two slots.
	for j in SpecialHand.extension_slots(s(), chip.id, chip.index):
		if int(j) >= 0 and int(j) < slot_rects.size(): face = face.merge(face_rect(int(j)))
	return face

func _focus() -> void:
	if not is_inside_tree() or closing: return
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and is_ancestor_of(owner): return
	if not hand_buttons.is_empty(): (hand_buttons[clampi(selected, 0, hand_buttons.size() - 1)] as Control).grab_focus()
	elif has_node("HandDone"): (get_node("HandDone") as Control).grab_focus()

## After the plan changed: move the cards, then turn over the chambers whose round changed, nearest
## to `origin` first.
func changed(origin: int = -1, from: Vector2 = Vector2.INF) -> void:
	var now: Array = SpecialHand.preview(s())
	var turned: Array = []
	for i in range(mini(now.size(), slot_buttons.size())):
		var before: String = str(last_preview[i].get("round", "")) if i < last_preview.size() else ""
		if not str(now[i].changed).is_empty() and str(now[i].round) != before and SpecialHand.extension_owner(s(), i) < 0: turned.append(i)
	last_preview = now
	sync(false, from)
	if turned.is_empty(): return
	turned.sort_custom(func(a, b): return absi(a - origin) < absi(b - origin) if origin >= 0 else a < b)
	for k in range(turned.size()): (slot_buttons[turned[k]] as Chamber).turn(seconds(0.07) * k + seconds(0.06))
	_play("part")

func redraw() -> void:
	if tray != null: tray.queue_redraw()
	if info_plate != null: info_plate.queue_redraw()
	for b in chips + slot_buttons: (b as CanvasItem).queue_redraw()

# --- what the player reads ----------------------------------------------------------------------

## Slot index → [short tag, long note] for the slots a position part pays.
func part_tags(count: int) -> Dictionary:
	var parts := Content.equipped_parts(s())
	var tags := {}
	if count <= 0: return tags
	if parts.has("opening"): tags[0] = ["×2", "선두 격발기: 처음 쏜 탄 ×2"]
	if parts.has("third_striker") and count > 2: tags[2] = ["×3", "제3 격발기: 3번째 탄 ×3"]
	if parts.has("afterburner"): tags[count - 1] = ["끝×3", "후미 점화기: 강화받은 마지막 단타 ×3"]
	elif parts.has("magazine_tail"): tags[count - 1] = ["끝+", "후미 지지대: 마지막 공격탄 +3(일반탄 +1)"]
	return tags

func rule_line(id: String) -> String:
	# 탄환 v3 장약: what it puts on the next attack round.
	var effect := str(Content.AMMO[id].get("effect", ""))
	if SpecialHand.v3(s()) and effect in SpecialHand.CARRIED:
		var what: String = {"boost": "피해 +%d" % Content.effect_value(id, s()), "twin": "한 번 더 맞힘", "aim": "두 번째 적을 노림", "brake": "맞은 적 %d행동 감속" % Content.AmmoV3.carry_actions(id, Content.AMMO), "jam": "맞은 적 특수 행동 %d행동 차단" % Content.AmmoV3.carry_actions(id, Content.AMMO)}[effect]
		return "%s · 장약 · 다음 공격탄%s %s · 연달아 놓으면 함께 실림" % [Content.AMMO[id].name, " 2발" if Content.Growth.level(id, Content.AMMO) > 0 else "", what]
	var line := SpecialHand.neighbor_line(id, s())
	if SpecialHand.v2(s()):
		var grow := SpecialHand.growth_line(id, s())
		if not line.is_empty(): line = "%d칸 · %s" % [SpecialHand.footprint(s(), id), line]
		elif not grow.is_empty(): line = "1칸 · " + grow
	var place := ""
	match Content.anchor(id):
		"first": place = " · 첫 칸 전용"
		"last": place = " · 마지막 칸 전용"
	if Content.slot_cost(id) == 2: place += " · 2칸"
	return "%s · %s%s" % [Content.AMMO[id].name, line if not line.is_empty() else "이웃 효과 없음", place]

func explain(text: String, anchor_x: float = -1.0, warning: bool = false) -> void:
	info = text
	note = text if warning else ""
	if anchor_x >= 0: info_anchor = anchor_x
	if info_plate != null: info_plate.queue_redraw()

func preview_entries() -> Array:
	return hover_preview if hover_slot >= 0 and not hover_preview.is_empty() else last_preview

## The card being moved (drag) or picked (click), or "".
func moving_id() -> String:
	if not dragging.is_empty(): return str(dragging.id)
	var hand: Array = s().get("special_hand", [])
	return str(hand[selected]) if selected >= 0 and selected < hand.size() else ""

# --- drag and drop ------------------------------------------------------------------------------

func begin_drag(data: Dictionary, source: Control) -> Variant:
	if closing or not SpecialHand.pending(s()): return null
	var preview := Lifted.new(self, str(data.id))
	preview.size = Vector2(unit_width(str(data.id)), face_size.y)
	var holder := Control.new()
	holder.add_child(preview)
	preview.position = -preview.size * 0.5
	source.set_drag_preview(holder)
	dragging = data
	selected = -1
	explain(rule_line(str(data.id)), source.position.x - tray.position.x)
	_play("click", 1.1)
	redraw()
	return data

func _plan_copy() -> Dictionary:
	var copy: Dictionary = s().duplicate(false)
	copy.load_slots = SpecialHand.slots(s()).duplicate()
	copy.special_hand = s().get("special_hand", []).duplicate()
	return copy

## Why the moving card cannot go into `slot`, or "" when it can (a placed card moving frees its own
## slot first).
func block(slot: int, data: Dictionary) -> String:
	if closing or data.is_empty() or not SpecialHand.pending(s()): return "-"
	var copy := _plan_copy()
	if str(data.get("kind", "")) == "slot":
		if int(data.slot) == slot: return "-"
		SpecialHand.unplace(copy, int(data.slot))
	return SpecialHand.block_reason(copy, str(data.id), slot)

func legal(slot: int, data: Dictionary) -> bool:
	return block(slot, data).is_empty()

func preview_with(slot: int, data: Dictionary) -> Array:
	var copy := _plan_copy()
	if str(data.get("kind", "")) == "slot": SpecialHand.unplace(copy, int(data.slot))
	var at: int = (copy.special_hand as Array).find(str(data.id))
	if at >= 0: SpecialHand.place(copy, at, slot)
	return SpecialHand.preview(copy)

func can_drop(slot: int, data: Variant) -> bool:
	if not data is Dictionary: return false
	var why := block(slot, data)
	var ok := why.is_empty()
	var want := slot if ok else -1
	if want != hover_slot or (not ok and note != why and why != "-"):
		hover_slot = want
		hover_preview = preview_with(slot, data) if ok else []
		# Over a chamber it cannot take, the note says why (in red) before the player lets go.
		if not ok and why != "-": explain(why, -1.0, true)
		else: explain(rule_line(str(data.id)))
		redraw()
	return ok

func drop(slot: int, data: Variant) -> void:
	if not data is Dictionary or not legal(slot, data): return
	if str(data.kind) == "slot": SpecialHand.unplace(s(), int(data.slot))
	var at: int = s().get("special_hand", []).find(str(data.id))
	var placed := at >= 0 and SpecialHand.place(s(), at, slot)
	_end_drag()
	if placed: _play("load")
	changed(slot, get_local_mouse_position())

func return_card(slot: int) -> void:
	var back := SpecialHand.unplace(s(), slot)
	_end_drag()
	if back: _play("click", 0.9)
	changed(slot)

func _end_drag() -> void:
	dragging = {}
	hover_slot = -1
	hover_preview = []
	explain("")

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and not dragging.is_empty():
		_end_drag()
		redraw()

# --- click, keys, pad ---------------------------------------------------------------------------

func pick(index: int) -> void:
	if closing: return
	# A second click on the picked card puts it in the first slot it fits.
	if selected == index:
		quick_place(index)
		return
	selected = index
	var hand: Array = s().get("special_hand", [])
	if index < hand.size():
		explain(rule_line(str(hand[index])))
		_play("click", 1.05)
	sync()

func quick_place(index: int) -> void:
	if closing: return
	var hand: Array = s().get("special_hand", [])
	if index < 0 or index >= hand.size(): return
	var slot := SpecialHand.first_slot_for(s(), str(hand[index]))
	selected = -1
	if slot >= 0 and SpecialHand.place(s(), index, slot):
		_play("load")
		explain("")
		changed(slot)
	else:
		explain(SpecialHand.block_reason(s(), str(hand[index]), 0), -1.0, true)
		sync()

func press_slot(slot: int) -> void:
	if closing: return
	var plan := SpecialHand.slots(s())
	if slot < plan.size() and (not str(plan[slot]).is_empty() or SpecialHand.extension_owner(s(), slot) >= 0):
		return_card(slot)
		return
	if selected < 0: return
	var card := str(s().special_hand[selected])
	var why := SpecialHand.block_reason(s(), card, slot)
	if why.is_empty() and SpecialHand.place(s(), selected, slot):
		selected = -1
		_play("load")
		explain("")
		changed(slot)
	else:
		explain(why, -1.0, true)
		redraw()

## Every placed card back to the rack.
func clear_all() -> void:
	if closing: return
	var plan := SpecialHand.slots(s())
	var any := false
	for i in range(plan.size()):
		if not str(SpecialHand.slots(s())[i]).is_empty() and str(SpecialHand.slots(s())[i]) != SpecialHand.SPAN:
			any = SpecialHand.unplace(s(), i) or any
	selected = -1
	explain("")
	if any: _play("click", 0.9)
	changed()

func auto_place() -> void:
	if closing: return
	SpecialHand.auto_place(s())
	selected = -1
	explain("")
	_play("load")
	changed()

func done(and_fire: bool) -> void:
	if closing or not SpecialHand.pending(s()): return
	SpecialHand.complete(s())
	closing = true
	dragging = {}
	_play("confirm")
	# The rack sinks into the console; the HUD then fills the magazine.
	if instant():
		finished.emit(and_fire)
		return
	var t := _tween(self)
	for node in [tray, keys_plate] + hand_buttons:
		if node == null: continue
		t.tween_property(node, "position:y", (node as Control).position.y + 30.0, seconds(0.14)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_property(node, "modulate:a", 0.0, seconds(0.14))
	t.finished.connect(func(): finished.emit(and_fire))

func _input(event: InputEvent) -> void:
	if closing: return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key >= KEY_1 and key <= KEY_9:
			quick_place(key - KEY_1); get_viewport().set_input_as_handled(); return
		if key in [KEY_SPACE, KEY_F, KEY_ENTER, KEY_KP_ENTER]:
			done(false); get_viewport().set_input_as_handled(); return
		if key == KEY_BACKSPACE:
			clear_all(); get_viewport().set_input_as_handled(); return
		if key == KEY_ESCAPE:
			if selected >= 0: selected = -1; explain(""); sync()
			get_viewport().set_input_as_handled(); return
	elif event is InputEventJoypadButton and event.pressed:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_X: done(false); get_viewport().set_input_as_handled()
			JOY_BUTTON_Y: auto_place(); get_viewport().set_input_as_handled()
			JOY_BUTTON_B, JOY_BUTTON_START:
				if selected >= 0: selected = -1; explain(""); sync()
				get_viewport().set_input_as_handled()

# --- drawing ------------------------------------------------------------------------------------

static func text_in(c: CanvasItem, value: String, box: Rect2, font_size: int, color: Color, font: Font = FONT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var shown := value
	if font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > box.size.x:
		while shown.length() > 1 and font.get_string_size(shown + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > box.size.x:
			shown = shown.left(-1)
		shown += "…"
	var y := box.position.y + (box.size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	c.draw_string(font, Vector2(box.position.x, y).round(), shown, align, maxf(1.0, box.size.x), font_size, color)

static func keycap_width(key: String) -> float:
	return FONT.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 10

## A small keycap: a dark key with a lighter top lip and a shadow below.
static func keycap(c: CanvasItem, at: Vector2, key: String, ink: Color = INK) -> float:
	var w := keycap_width(key)
	var r := Rect2(at.round(), Vector2(w, 18))
	c.draw_rect(Rect2(r.position + Vector2(0, 2), r.size), Color(0, 0, 0, 0.5))
	c.draw_rect(r, Color("1d2723"))
	c.draw_rect(Rect2(r.position, Vector2(w, 1)), Color("68756a"))
	c.draw_rect(r, Color("4d5a50"), false, 1)
	text_in(c, key, Rect2(r.position + Vector2(5, 1), Vector2(w - 8, 16)), 16, ink)
	return w

static func outline(c: CanvasItem, r: Rect2, color: Color, width: float) -> void:
	c.draw_rect(Rect2(r.position + Vector2(1, 1), r.size - Vector2(2, 2)), color, false, width)

static func corners(c: CanvasItem, r: Rect2, color: Color, arm: float = 12.0) -> void:
	for x in [r.position.x, r.end.x - arm]:
		for y in [r.position.y, r.end.y - 2]: c.draw_rect(Rect2(x, y, arm, 2), color)
	for x in [r.position.x, r.end.x - 2]:
		for y in [r.position.y, r.end.y - arm]: c.draw_rect(Rect2(x, y, 2, arm), color)

## A pixel arrow head pointing left (-1) or right (1) at `tip`.
static func arrow(c: CanvasItem, tip: Vector2, side: int, color: Color) -> void:
	for i in range(4):
		c.draw_rect(Rect2(tip.x - side * i * 2 - (1 if side > 0 else 0), tip.y - i - 1, 2, i * 2 + 2), color)

## The console's round card: name, art, the big number, heat — the same reading as the magazine row.
func draw_card(c: CanvasItem, r: Rect2, id: String, lit: bool, dim: bool) -> void:
	if not Content.AMMO.has(id): return
	Printed.draw(c, r, 0, lit, dim)
	var x := r.position.x
	var y := r.position.y
	# Specials wear their family colour (special_round_face.gd); basic rounds stay plain.
	SpecialFace.accent(c, r, id, Rect2(x + 8, y + 14, r.size.x - 12, 18), Rect2(x + 9, y + 35, 18, 30), dim)
	text_in(c, str(Content.AMMO[id].name), Rect2(x + 14 if SpecialFace.special(id) else x + 8, y + 14, r.size.x - 18, 18), 16, SpecialFace.name_ink(id, INK) if not dim else MUTED)
	Art.draw(c, id, Rect2(x + 9, y + 35, 18, 30), 1.0 if not dim else 0.7)
	var stat: Dictionary = Content.primary_stat(id, s())
	text_in(c, str(stat.value).replace("−", "-"), Rect2(x + 30, y + 35, r.size.x - 32, 30), 32, GOLD if not dim else MUTED, LARGE)
	text_in(c, "열 " + Content.heat_label(id, s()).replace("−", "-"), Rect2(x + 8, y + r.size.y - 24, r.size.x - 12, 18), 16, MUTED)

## One card as the slots it takes: a grown special shows its extension beside it — the round each
## extension slot becomes (or a basic round with its +N) — joined to the card by bridges in its
## family colour, so it reads as one card on two slots. `at_slot`: where it is placed (the real
## rounds from the plan), -1 in the hand.
func draw_unit(c: CanvasItem, r: Rect2, id: String, lit: bool, at_slot: int = -1) -> void:
	var lay := unit_layout(id)
	var step := face_size.x + slot_gap()
	var face_h := minf(face_size.y, r.size.y)
	var effects := SpecialHand.neighbor_effects(id, s())
	var e: Dictionary = effects[0] if not effects.is_empty() else {}
	var placed_ext: Array = SpecialHand.extension_slots(s(), id, at_slot) if at_slot >= 0 else []
	var ext: Array = lay.ext
	for n in range(ext.size()):
		var part := Rect2(r.position + Vector2(int(ext[n]) * step, 0), Vector2(face_size.x, face_h))
		var shown := SpecialHand.changed_id("basic_p2", e) if e.has("source") else "basic_p2"
		if n < placed_ext.size() and int(placed_ext[n]) >= 0 and int(placed_ext[n]) < last_preview.size():
			shown = str(last_preview[int(placed_ext[n])].get("round", shown))
		if not Content.AMMO.has(shown): shown = "basic_p2"
		draw_card(c, part, shown, lit, false)
		if e.has("power"): _plus(c, part, int(e.power) + SpecialHand.power_bonus(s()))
		# The extension, not the card: the same teal dashed edge as in the console.
		SpecialFace.changed_edge(c, part)
	var own: Array = lay.own
	var card := Rect2(r.position + Vector2(int(own[0]) * step, 0), Vector2(face_size.x, face_h))
	card = card.merge(Rect2(r.position + Vector2(int(own[own.size() - 1]) * step, 0), Vector2(face_size.x, face_h)))
	draw_card(c, card, id, lit, false)
	if int(lay.span) > 1:
		var tone := SpecialFace.color(id).darkened(0.4)
		for k in range(int(lay.span) - 1):
			var gap_x := r.position.x + (k + 1) * step - slot_gap()
			c.draw_rect(Rect2(gap_x - 2, r.position.y + 13, slot_gap() + 4, 20), tone)
			c.draw_rect(Rect2(gap_x - 2, r.position.y + face_h - 16, slot_gap() + 4, 6), tone)

## A gold "+N" plate in a card's top-right corner (an extension that raises a basic round).
func _plus(c: CanvasItem, part: Rect2, amount: int) -> void:
	var label := "+%d" % amount
	var w := FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 8
	var plate := Rect2(part.end.x - w - 3, part.position.y + 36, w, 18)
	c.draw_rect(plate, Color("2a2414"))
	c.draw_rect(plate, GOLD, false, 1)
	text_in(c, label, plate.grow_individual(-4, 0, -2, 0), 16, GOLD)

## Under a hand card: ← and/or → (doubled for 확산 장전기) around the round it makes, or +2.
func draw_neighbor(c: CanvasItem, band: Rect2, id: String) -> void:
	c.draw_rect(band, Color("0f1610"))
	c.draw_rect(Rect2(band.position, Vector2(band.size.x, 1)), Color("3c4636"))
	var effects := SpecialHand.neighbor_effects(id, s())
	# 탄환 v3 장약: they do not fire — they ride on the next attack round.
	if SpecialHand.v3(s()) and effects.is_empty() and str(Content.AMMO[id].get("effect", "")) in SpecialHand.CARRIED:
		var lasts := Content.Growth.level(id, Content.AMMO) > 0
		text_in(c, "→다음 2발" if lasts else "→다음 탄", band, 16, GOLD, FONT, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if effects.is_empty():
		# A base special: what growth would give it.
		var hint := "성장 시 2칸" if not SpecialHand.growth_effects(id, s()).is_empty() and band.size.x >= 90 else ("성장 2칸" if not SpecialHand.growth_effects(id, s()).is_empty() else "1칸")
		text_in(c, hint, band, 16, DIM, FONT, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var sides: Array = effects.map(func(e): return int(e.side))
	var reach := SpecialHand.reach(s())
	var e: Dictionary = effects[0]
	var power := not e.has("source")
	var label := "+%d" % (int(e.power) + SpecialHand.power_bonus(s())) if power else ""
	var target_id := "" if power else SpecialHand.changed_id("basic_p2", e)
	var middle := FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x if power else 12.0
	var arrows := 8.0 * reach
	var total := middle + (arrows + 3.0 if sides.has(-1) else 0.0) + (arrows + 3.0 if sides.has(1) else 0.0)
	var x := band.position.x + (band.size.x - total) * 0.5
	var mid_y := band.position.y + band.size.y * 0.5
	var ink := GOLD if power else SELECT
	if sides.has(-1):
		for k in range(reach): arrow(c, Vector2(x + k * 8, mid_y), -1, ink)
		x += arrows + 3.0
	if power: text_in(c, label, Rect2(x, band.position.y + 2, middle + 2, band.size.y - 3), 16, ink)
	elif Content.AMMO.has(target_id): Art.draw(c, target_id, Rect2(x, band.position.y + 3, 12, band.size.y - 5))
	x += middle + 3.0
	if sides.has(1):
		for k in range(reach): arrow(c, Vector2(x + 7 + k * 8, mid_y), 1, ink)

func draw_rack(c: Control) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	# A rack over the console: its panel steel with a darker well where the cards stand.
	c.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), SHADOW)
	c.draw_style_box(HudSkin.box("panel"), r)
	c.draw_rect(Rect2(6, 2, r.size.x - 12, 2), Color("6b7160", 0.8))
	c.draw_rect(Rect2(PAD - 2, PAD + HEADER - 2, r.size.x - PAD * 2 + 4, r.size.y - PAD - HEADER - 2), Color("0c120b"))
	var title := "특수탄 장전"
	var title_w := FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	text_in(c, title, Rect2(PAD + 2, PAD - 3, title_w + 4, HEADER - 4), 16, GOLD)
	# One shell per special this magazine takes, filled as they are placed.
	var placed := SpecialHand.placed_count(s())
	var x := PAD + title_w + 14
	for i in range(SpecialHand.inserts(s())):
		var body := Rect2(x + i * 12, PAD + 5, 7, 10)
		var fill := GOLD if i < placed else Color("2b3227")
		c.draw_rect(Rect2(body.position + Vector2(1, -3), Vector2(5, 3)), fill)
		c.draw_rect(body, fill)
		c.draw_rect(Rect2(body.position + Vector2(0, 8), Vector2(7, 2)), Color("8a7a4c") if i < placed else Color("434c3e"))
	# Hint chips on the right: what the hands do here.
	var legend_x := r.size.x - PAD - _legend_width() + 12
	if not keys_aside and legend_x > x + SpecialHand.inserts(s()) * 12 + 8:
		for item in _legend():
			legend_x += keycap(c, Vector2(legend_x, PAD - 2), str(item[0]), MUTED) + 4
			var words := str(item[1])
			var w := FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			text_in(c, words, Rect2(legend_x, PAD - 3, w + 2, HEADER - 4), 16, DIM)
			legend_x += w + 12
	if s().get("special_hand", []).is_empty():
		text_in(c, "손패를 모두 놓았습니다", Rect2(PAD, PAD + HEADER, r.size.x - PAD * 2, face_size.y), 16, DIM, FONT, HORIZONTAL_ALIGNMENT_CENTER)
	# While a placed card is dragged the rack takes it back.
	if not dragging.is_empty() and str(dragging.get("kind", "")) == "slot": corners(c, r.grow(-1), SELECT, 16)

func draw_info(c: Control) -> void:
	if closing: return
	# Chamber marks over everything: the part that pays a chamber, or a round the neighbours changed.
	var tags := part_tags(slot_buttons.size())
	var entries := preview_entries()
	var plan := SpecialHand.slots(s())
	for i in range(slot_buttons.size()):
		var at: Vector2 = (slot_buttons[i] as Control).position
		var changed_now := i < entries.size() and not str(entries[i].get("changed", "")).is_empty()
		var occupied := i < plan.size() and (not str(plan[i]).is_empty() or SpecialHand.extension_owner(s(), i) >= 0)
		if tags.has(i): _tag(c, str(tags[i][0]), GOLD, Color("2a2414"), at)
		elif changed_now and not occupied: _tag(c, "바뀜", SELECT, Color("10262a"), at)
	if info.is_empty() or tray == null: return
	var warning := not note.is_empty()
	var w := FONT.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 20
	var x := clampf(tray.position.x + info_anchor, tray.position.x, maxf(tray.position.x, size.x - w - 8))
	var r := Rect2(Vector2(x, tray.position.y - 26).round(), Vector2(w, 22).round())
	c.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), SHADOW)
	c.draw_rect(r, Color("161d14"))
	c.draw_rect(r, DANGER if warning else Color("5a6250"), false, 1)
	text_in(c, info, r.grow_individual(-10, 0, -8, 0), 16, DANGER if warning else INK)

func draw_chip(c: CardChip) -> void:
	var face := Rect2(Vector2.ZERO, Vector2(c.size.x, minf(face_size.y, c.size.y)))
	if c.where == "slot":
		draw_unit(c, face, c.id, true, c.index)
		outline(c, face, GOLD, 2)
		return
	var picked := c.index == selected
	var moving := not dragging.is_empty() and str(dragging.get("kind", "")) == "hand" and int(dragging.get("index", -1)) == c.index
	if moving:
		# The card is in the player's hand: its place on the rack waits as an outline.
		corners(c, face, DIM)
		draw_neighbor(c, Rect2(0, face.size.y + 2, c.size.x, BAND - 4), c.id)
		return
	var hot := picked or c.has_focus() or c.is_hovered()
	if hot: c.draw_rect(Rect2(face.position + Vector2(3, 5), face.size), SHADOW)
	draw_unit(c, face, c.id, hot)
	if picked: outline(c, face, SELECT, 2)
	if c.index < 9: keycap(c, Vector2(face.size.x - keycap_width(str(c.index + 1)) - 2, -10), str(c.index + 1), GOLD if picked else MUTED)
	draw_neighbor(c, Rect2(0, face.size.y + 2, c.size.x, BAND - 4), c.id)

func draw_chamber(c: Chamber, index: int) -> void:
	var entries := preview_entries()
	var entry: Dictionary = entries[index] if index < entries.size() else {"round": "", "card": "", "changed": ""}
	var face := Rect2(Vector2(0, 8), c.size - Vector2(0, 8))
	var card := str(entry.get("card", ""))
	var round := str(entry.get("round", ""))
	var changed_now := not str(entry.get("changed", "")).is_empty()
	var plan := SpecialHand.slots(s())
	var occupied := index < plan.size() and (not str(plan[index]).is_empty() or SpecialHand.extension_owner(s(), index) >= 0)
	# The empty chamber: a recessed well.
	c.draw_style_box(HudSkin.box("card", "empty"), face)
	c.draw_rect(Rect2(face.position + Vector2(4, 4), Vector2(face.size.x - 8, 2)), Color("070b07"))
	if occupied:
		pass
	elif card == SpecialHand.SPAN or not card.is_empty():
		# The chamber under the pointer shows the card that would go in.
		if card != SpecialHand.SPAN: draw_card(c, face, card, true, false)
		c.draw_rect(face, Color(0.05, 0.06, 0.03, 0.35))
		outline(c, face, GOLD, 2)
	elif changed_now:
		# A changed round turns over (Chamber.turn) from the basic round to its new face.
		var turning := c.turning > 0.0
		var squeeze := absf(cos(c.turning * PI)) if turning else 1.0
		var shown := str(entry.get("original", round)) if turning and c.turning < 0.5 else round
		var w := face.size.x * squeeze
		var flip := Rect2(face.position + Vector2((face.size.x - w) * 0.5, 0), Vector2(w, face.size.y))
		if w > 8: draw_card(c, flip, shown, true, false)
		if not turning or c.turning >= 0.5: outline(c, flip, SELECT, 2)
		if c.flash > 0.0: c.draw_rect(flip, Color(SELECT, 0.35 * c.flash))
	elif not round.is_empty():
		# A basic round the magazine fills by itself: its real card (name, damage, heat) under a shade
		# (2026-11-28, 사용자: "기존의 일반탄의 모습이 보여야 할 것 같고, 지금처럼 음영이 있는 형태면").
		draw_card(c, face, round, false, false)
		c.draw_rect(face, Color(0.02, 0.035, 0.03, 0.42))
	else:
		text_in(c, "빈 칸", face, 16, DIM, FONT, HORIZONTAL_ALIGNMENT_CENTER)
	# The firing order number (the marks on the top edge are drawn over the cards: draw_info).
	text_in(c, str(index + 1), Rect2(face.size.x - 15, face.position.y + 2, 12, 14), 16, DIM)
	# Where the moving card may go: open chambers lit, the one under the pointer framed in gold.
	var moving := moving_id()
	if not moving.is_empty():
		var data: Dictionary = dragging if not dragging.is_empty() else {"kind": "hand", "id": moving, "index": selected}
		if index == hover_slot: outline(c, face.grow(2), GOLD, 3)
		elif legal(index, data): corners(c, face, SELECT)
		elif not occupied: c.draw_rect(face, Color(0.02, 0.03, 0.03, 0.55))

## A small plate on the chamber's top edge: the part that pays this slot, or a changed round.
func _tag(c: CanvasItem, tag: String, ink: Color, fill: Color, at: Vector2 = Vector2.ZERO) -> void:
	var w := FONT.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 10
	var r := Rect2(at + Vector2(2, -2), Vector2(w, 18))
	c.draw_rect(Rect2(r.position + Vector2(1, 2), r.size), Color(0, 0, 0, 0.5))
	c.draw_rect(r, fill)
	c.draw_rect(r, ink, false, 1)
	text_in(c, tag, Rect2(r.position + Vector2(5, 1), Vector2(w - 8, 16)), 16, ink)

# --- controls -----------------------------------------------------------------------------------

## The rack behind the hand: also where a placed card is dragged back.
class Rack extends Control:
	var panel
	func _init(owner) -> void:
		panel = owner
		mouse_filter = Control.MOUSE_FILTER_PASS
	func _draw() -> void: panel.draw_rack(self)
	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if panel.hover_slot != -1:
			panel.hover_slot = -1
			panel.hover_preview = []
			panel.redraw()
		return data is Dictionary and str(data.get("kind", "")) == "slot"
	func _drop_data(_at: Vector2, data: Variant) -> void: panel.return_card(int(data.slot))

class KeyPlate extends Control:
	var panel
	func _init(owner) -> void:
		panel = owner
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void: panel.draw_keys(self)

class InfoPlate extends Control:
	var panel
	func _init(owner) -> void:
		panel = owner
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void: panel.draw_info(self)

## A special round as an object: on the rack (interactive) or in a chamber (drawn over it).
class CardChip extends Button:
	var panel
	var id := ""
	var where := ""
	var index := -1
	func _init(owner, card: String) -> void:
		panel = owner; id = card
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_DRAG
		for state in ["normal", "hover", "pressed", "disabled", "focus"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
		tooltip_text = panel.rule_line(card) + "\n" + str(Content.AMMO[card].get("text", ""))
		var trade := Content.AmmoV3.trade_line(card, Content.AMMO) if Content.AmmoV3.traded(panel.s()) else ""
		if not trade.is_empty(): tooltip_text += "\n" + trade
		pressed.connect(_pressed)
		mouse_entered.connect(_hover.bind(true))
		mouse_exited.connect(_hover.bind(false))
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
	func _pressed() -> void:
		if where == "hand": panel.pick(index)
	func _hover(on: bool) -> void:
		queue_redraw()
		if where != "hand" or not panel.dragging.is_empty() or panel.selected >= 0: return
		panel.explain(panel.rule_line(id) if on else "", position.x - panel.tray.position.x)
	## Landing in a chamber: a short squash and settle.
	func pop() -> void:
		pivot_offset = size * 0.5
		scale = Vector2(1.14, 0.88)
		var t: Tween = panel._tween(self, "pop")
		t.tween_property(self, "scale", Vector2.ONE, panel.seconds(0.16)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	func _draw() -> void: panel.draw_chip(self)
	func _get_drag_data(_at: Vector2) -> Variant:
		if where != "hand": return null
		return panel.begin_drag({"kind": "hand", "index": index, "id": id}, self)
	func _can_drop_data(at: Vector2, data: Variant) -> bool: return panel.tray._can_drop_data(at + position - panel.tray.position, data)
	func _drop_data(at: Vector2, data: Variant) -> void: panel.tray._drop_data(at + position - panel.tray.position, data)

class Chamber extends Button:
	var panel
	var index := 0
	var turning := 0.0:
		set(value):
			turning = value
			queue_redraw()
	var flash := 0.0:
		set(value):
			flash = value
			queue_redraw()
	func _init(owner, at: int) -> void:
		panel = owner; index = at
		focus_mode = Control.FOCUS_ALL
		for state in ["normal", "hover", "pressed", "disabled", "focus"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
		pressed.connect(_pressed)
		gui_input.connect(_right_click)
	func _pressed() -> void: panel.press_slot(index)
	func _right_click(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
			var plan: Array = SpecialHand.slots(panel.s())
			if index < plan.size() and not str(plan[index]).is_empty(): panel.return_card(index)
	## The neighbour effect reaching this chamber: the round turns over to its new face, with a flash.
	func turn(delay: float) -> void:
		if panel.instant(): return
		turning = 0.001
		var t: Tween = panel._tween(self, "turn")
		t.tween_property(self, "turning", 1.0, panel.seconds(0.22)).set_delay(delay)
		t.tween_property(self, "flash", 1.0, panel.seconds(0.05)).set_delay(delay + panel.seconds(0.11))
		t.chain().tween_property(self, "flash", 0.0, panel.seconds(0.25))
		t.finished.connect(_turned)
	func _turned() -> void: turning = 0.0
	func _draw() -> void: panel.draw_chamber(self, index)
	func _get_drag_data(_at: Vector2) -> Variant:
		var plan: Array = SpecialHand.slots(panel.s())
		if index >= plan.size(): return null
		var at := index - 1 if str(plan[index]) == SpecialHand.SPAN else index
		# An extension slot carries the card it belongs to.
		if str(plan[index]).is_empty() and SpecialHand.extension_owner(panel.s(), index) >= 0: at = SpecialHand.extension_owner(panel.s(), index)
		if at < 0 or str(plan[at]).is_empty(): return null
		return panel.begin_drag({"kind": "slot", "slot": at, "id": str(plan[at])}, self)
	func _can_drop_data(_at: Vector2, data: Variant) -> bool: return panel.can_drop(index, data)
	func _drop_data(_at: Vector2, data: Variant) -> void: panel.drop(index, data)

## The card under the pointer while dragged: lifted, with its shadow.
class Lifted extends Control:
	var panel
	var id := ""
	func _init(owner, card: String) -> void:
		panel = owner; id = card
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		rotation = -0.04
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(Rect2(r.position + Vector2(5, 7), r.size), panel.SHADOW)
		panel.draw_unit(self, r, id, true)
		panel.outline(self, r, panel.SELECT, 2)

## A console key with its keycap at the right edge.
class ActionKey extends Button:
	var panel
	var key := ""
	var kind := ""
	func _init(owner, cap: String, style: String) -> void:
		panel = owner; key = cap; kind = style
	func _draw() -> void:
		var w: float = panel.keycap_width(key)
		var at := Vector2(size.x - w - 10, (size.y - 18) * 0.5) if kind == "fire" else Vector2((size.x - w) * 0.5, size.y - 24)
		panel.keycap(self, at, key, panel.MUTED)
