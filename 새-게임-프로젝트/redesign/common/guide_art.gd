extends Control
## Small pictures for 조작 안내 and 게임 규칙 (2026-11-25, Steam quality: "그림 중심"). Each kind
## draws the HUD idea it explains with the game's own round art and heat cells, so the words point
## at something already on screen. Static (no animation), nearest filtering, integer sizes.
const AmmoArt = preload("res://redesign/ammo_art.gd")
const PartIcon = preload("res://redesign/part_icon_art.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
const GOLD := Color("e9c27f")
const IVORY := Color("ebe2d1")
const MUTED := Color("a59c8b")
const TEAL := Color("8fd6c4")
const RED := Color("ff5a4a")
const CARD := Color(0.1, 0.09, 0.075, 1)
const ROUNDS := ["basic_p2", "pierce", "precise", "basic_p2", "charge"]

@export var kind := "magazine":
	set(value):
		kind = value
		queue_redraw()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	match kind:
		"magazine": _magazine(0)
		"volley": _magazine(2)
		"heat": _heat()
		"cool": _cool()
		"eject": _eject()
		"mix": _mix()
		"ammo": _ammo()
		"growth": _growth()
		"save": _save()

## A row of round cards; `chosen` lead cards framed gold with a drag arrow (the volley).
func _magazine(chosen: int) -> void:
	# Cards sized for the 14×28 round art at ×2 (30×58 inside the frame).
	var w := 32.0
	var gap := 6.0
	var count := mini(ROUNDS.size(), floori((size.x - 8.0) / (w + gap)))
	var x0 := roundf((size.x - count * (w + gap) + gap) * 0.5)
	var y := 6.0
	var h := minf(size.y - 24.0, 80.0)
	for i in range(count):
		var r := Rect2(x0 + i * (w + gap), y, w, h)
		draw_rect(r, CARD)
		draw_rect(r, GOLD if i < chosen else Color(0.35, 0.31, 0.24), false, 2.0 if i < chosen else 1.0)
		AmmoArt.draw(self, ROUNDS[i], Rect2(r.position + Vector2(1, 2), Vector2(w - 2, h - 18)))
		draw_string(FONT, Vector2(r.position.x, r.end.y - 3), str([3, 2, 4, 3, 0][i]), HORIZONTAL_ALIGNMENT_CENTER, w, 16, IVORY)
	if chosen > 0:
		var from := Vector2(x0 + w * 0.5, y + h + 12)
		var to := Vector2(x0 + (chosen - 1) * (w + gap) + w * 0.5 + 10, y + h + 12)
		draw_line(from, to, GOLD, 2.0)
		draw_colored_polygon(PackedVector2Array([to + Vector2(6, 0), to + Vector2(-2, -5), to + Vector2(-2, 5)]), GOLD)
		draw_string(FONT, to + Vector2(12, 6), "%d발" % chosen, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
	else:
		var tip := Vector2(x0 - 4, y + h * 0.5)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(7, -6), tip + Vector2(7, 6)]), TEAL)

## Heat cells filling up, the last red: the overheat line.
func _heat(cool: bool = false) -> void:
	var cells := 12
	var filled := 0 if cool else 10
	var cw := floorf(minf(18.0, (size.x - 16.0) / cells - 3.0))
	var x0 := roundf((size.x - cells * (cw + 3.0)) * 0.5)
	var y := roundf(size.y * 0.5 - 8)
	for i in range(cells):
		var r := Rect2(x0 + i * (cw + 3.0), y, cw, 16)
		var color := Color(0.12, 0.35, 0.31) if i >= filled else (RED if i >= cells - 3 else Color("e0a24a") if i >= 6 else TEAL)
		draw_rect(r, color)
		if i == cells - 1 and not cool: draw_rect(r.grow(1), RED, false, 2.0)
	draw_string(FONT, Vector2(x0, y - 6), "열 0" if cool else "과열 직전", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEAL if cool else RED)

func _cool() -> void:
	_heat(true)

## One card lifted out of the row.
func _eject() -> void:
	var w := 30.0
	var x0 := roundf(size.x * 0.5 - 60)
	for i in range(3):
		var lifted := i == 1
		var r := Rect2(x0 + i * 40, 18.0 - (14.0 if lifted else 0.0), w, minf(size.y - 24.0, 52.0))
		draw_rect(r, CARD)
		draw_rect(r, GOLD if lifted else Color(0.35, 0.31, 0.24), false, 2.0 if lifted else 1.0)
		AmmoArt.draw(self, ROUNDS[i], Rect2(r.position + Vector2(1, 2), r.size - Vector2(2, 6)))
	draw_string(FONT, Vector2(x0 + 40, 14), "↑", HORIZONTAL_ALIGNMENT_CENTER, 30, 16, GOLD)

## Two different attack rounds in a row: +1 per hit.
func _mix() -> void:
	var x0 := roundf(size.x * 0.5 - 52)
	for i in range(2):
		var r := Rect2(x0 + i * 64, 6, 30, minf(size.y - 12.0, 56.0))
		draw_rect(r, CARD)
		draw_rect(r, Color(0.35, 0.31, 0.24), false, 1.0)
		AmmoArt.draw(self, ["pierce", "precise"][i], Rect2(r.position + Vector2(1, 2), r.size - Vector2(2, 4)))
	draw_string(FONT, Vector2(x0 + 30, size.y * 0.5 + 6), "→", HORIZONTAL_ALIGNMENT_CENTER, 34, 16, MUTED)
	draw_string(FONT, Vector2(x0 + 96, size.y * 0.5 + 6), "+1", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)

## Spent rounds come back: a small stack and a return arrow.
func _ammo() -> void:
	var x0 := roundf(size.x * 0.5 - 40)
	for i in range(3):
		AmmoArt.draw(self, "basic_p2", Rect2(x0 + i * 10, 8 + i * 2, 28, minf(size.y - 16.0, 56.0)))
	draw_arc(Vector2(x0 + 66, size.y * 0.5), 14, -PI * 0.8, PI * 0.8, 12, TEAL, 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(x0 + 58, size.y * 0.5 + 12), Vector2(x0 + 66, size.y * 0.5 + 6), Vector2(x0 + 66, size.y * 0.5 + 18)]), TEAL)

## A part and a round growing: the reward, the 공방 and the gate.
func _growth() -> void:
	PartIcon.draw(self, "third_striker", Vector2(size.x * 0.5 - 24, size.y * 0.5), GOLD, 2.0, false)
	draw_string(FONT, Vector2(size.x * 0.5 + 4, size.y * 0.5 + 6), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
	AmmoArt.draw(self, "pierce", Rect2(size.x * 0.5 + 24, 6, 28, minf(size.y - 12.0, 56.0)))

func _save() -> void:
	var r := Rect2(size.x * 0.5 - 14, size.y * 0.5 - 14, 28, 28)
	draw_rect(r, Color(0.35, 0.31, 0.24))
	draw_rect(Rect2(r.position + Vector2(6, 2), Vector2(16, 8)), CARD)
	draw_rect(Rect2(r.position + Vector2(5, 15), Vector2(18, 11)), IVORY)
