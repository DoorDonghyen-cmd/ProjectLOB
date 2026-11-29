extends Control
## 에픽 발견 연출 (2026-11-21, history/design/growth-grades-v3-process-2026-11-19.md §16; user: "에픽이다 보니 뭔가 좀 희귀하게 등장하는
## 맛이 있을텐데 그게 안 느껴져"). Laid over an 에픽 reward card: a violet light rises through the card
## for the first second, then a slow breathing glow and a few twinkling pixels stay. Hard pixel blocks
## only (no blur). Ignores input. motion "instant" shows the settled glow without the rise.
const Style = preload("res://redesign/ui/part_grade_style.gd")
const RISE_SECONDS := 0.9
const TWINKLES := [Vector2(0.18, 0.30), Vector2(0.82, 0.22), Vector2(0.70, 0.62), Vector2(0.28, 0.72)]
var still := false
var age := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if still: age = RISE_SECONDS
	set_process(not still)

func _process(delta: float) -> void:
	age += delta
	queue_redraw()

func _draw() -> void:
	var c := Style.color(2)
	var r := Rect2(Vector2.ZERO, size).grow(-4.0)
	if r.size.x < 16.0 or r.size.y < 16.0: return
	var rise := clampf(age / RISE_SECONDS, 0.0, 1.0)
	if rise < 1.0:
		# Rising light: a band climbs from the bottom edge, brightest at its head.
		var head := r.end.y - r.size.y * rise
		for i in range(6):
			var y := head + i * 4.0
			if y > r.end.y: break
			draw_rect(Rect2(Vector2(r.position.x, y), Vector2(r.size.x, 4.0)), Color(c, 0.30 * (1.0 - i / 6.0) * (1.0 - rise * 0.5)))
	# Settled glow: a soft violet wash along the bottom third that breathes.
	var breath := 0.5 + 0.5 * sin(age * 2.4)
	var glow_h := r.size.y * 0.34
	for i in range(4):
		var band := Rect2(Vector2(r.position.x, r.end.y - glow_h * (i + 1) / 4.0), Vector2(r.size.x, glow_h / 4.0))
		draw_rect(band, Color(c, (0.05 + 0.04 * breath) * (4 - i) / 4.0 * rise))
	# Twinkles: 2px crosses that blink in turn.
	for i in range(TWINKLES.size()):
		var phase := fmod(age * 1.3 + i * 0.37, 1.0)
		if phase > 0.45: continue
		var p: Vector2 = r.position + r.size * TWINKLES[i]
		var a := (1.0 - phase / 0.45) * rise
		var spark := Color("fff0d6") if Style.printed_active() else Color("f1e4ff")
		draw_rect(Rect2(p + Vector2(-1, -3), Vector2(2, 6)), Color(spark, a))
		draw_rect(Rect2(p + Vector2(-3, -1), Vector2(6, 2)), Color(spark, a))
