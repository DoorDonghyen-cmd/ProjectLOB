extends Control
## 보스 등장 (2026-11-25, Steam quality B): at the start of a gate fight a band across the stage
## names the boss and says in one line what it does, for about two seconds. Nothing waits on it:
## input goes through and any press clears it. Once per run and gate (a resumed fight does not
## show it again); skipped under 즉시 and on a fight already under way.
## 정예 (2026-11-26): an elite fight gets a shorter, smaller band with its own line and what a win
## gives (a part). Each has its own cue (gate / elite, tools/build_feedback_audio.py).
const GOLD := Color("e9c27f")
const IVORY := Color("ebe2d1")
const MUTED := Color("a59c8b")

## One line per boss, from its rules (content.gd enemy_rule): what it does and where the opening is.
## Numbers that ascension or tuning can change stay out; the detail window has them.
const LINES := {
	"철판 대장": "준비를 마치면 돌진합니다 · 돌진 뒤 회복하는 동안이 기회",
	"주조 감독": "축압 뒤 크게 전진합니다 · 돌진 직후 장갑이 열립니다",
	"수로의 어미": "도약해 단숨에 다가옵니다 · 착지 직후 피해가 더 들어갑니다",
	"백동 후작": "차폐가 직접 피해를 막습니다 · 깨면 잠시 드러납니다",
	"탑의 지배자": "진군과 재집결을 번갈아 명령합니다 · 차단하면 진군이 멎습니다",
	"폐쇄 당직": "문판을 열고 발사체를 두 발 쏩니다 · 처치하면 남은 발사를 막습니다",
}
const ELITE_LINES := {
	"약탈단 두목": "지휘를 마치면 다른 적을 앞당깁니다",
	"금형 파수꾼": "축압 뒤 전진합니다 · 돌진 직후 장갑이 열립니다",
	"긴발 숨접이": "도약해 단숨에 다가옵니다 · 착지 직후 피해가 더 들어갑니다",
	"수석 시종": "관통만 차폐를 깎습니다 · 기다리면 본체가 열립니다",
	"친위대장": "전진과 재집결을 번갈아 지시합니다 · 차단하면 지휘가 늦어집니다",
	"전개 포대": "태세에 따라 장갑을 열고 닫습니다",
	"공명 처마등": "충전을 마치면 다른 적을 앞당깁니다",
}
const COPPER := Color("d49a6a")

var hud
## 조명 (2026-11-26): while the band shows, the stage dims except around the leader, with corner
## brackets on it. Drawn on this layer only — the stage itself is not rescaled (integer pixel art).
var spot_band: Control
var spot_index := -1
var spot_color := GOLD
const SPOT_DIM := 0.45

static func boss_of(state: Dictionary) -> Dictionary:
	for enemy in state.get("enemies", []):
		if str(enemy.get("rank", "")) == "boss" and int(enemy.get("hp", 0)) > 0: return enemy
	return {}

static func elite_of(state: Dictionary) -> Dictionary:
	for enemy in state.get("enemies", []):
		if str(enemy.get("rank", "")) == "elite" and int(enemy.get("hp", 0)) > 0: return enemy
	return {}

## The gate boss, else the elite leading this fight.
static func leader_of(state: Dictionary) -> Dictionary:
	var boss := boss_of(state)
	return boss if not boss.is_empty() else elite_of(state)

static func line_for(leader: Dictionary) -> String:
	var name := str(leader.get("name", ""))
	if str(leader.get("rank", "")) == "elite": return str(ELITE_LINES.get(name, "호위를 이끄는 강한 적입니다"))
	return str(LINES.get(name, "구역의 관문을 지키는 적입니다"))

## Shown on a fresh gate or elite fight only, once per run and place.
static func wanted(owner) -> bool:
	var campaign = owner.host.campaign
	if campaign == null: return false
	var place: Dictionary = campaign.node()
	var gate := str(place.get("kind", "")) == "boss"
	if not gate and not bool(place.get("elite", false)): return false
	if int(owner.model.s.get("turns", 0)) != 0: return false
	if (boss_of(owner.model.s) if gate else elite_of(owner.model.s)).is_empty(): return false
	var key := key_of(campaign)
	if str(owner.host.get_meta("boss_intro", "")) == key: return false
	owner.host.set_meta("boss_intro", key)
	return str(owner.host.preferences.data.get("motion", "normal")) != "instant"

static func key_of(campaign) -> String:
	return "%d:%d:%d:%d" % [int(campaign.s.seed), int(campaign.s.difficulty), int(campaign.s.region), int(campaign.s.node)]

func _init(owner) -> void:
	hud = owner
	name = "BossIntro"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	var campaign = hud.host.campaign
	var boss := leader_of(hud.model.s)
	var elite := str(boss.get("rank", "")) == "elite"
	var accent := COPPER if elite else GOLD
	spot_color = accent
	var enemies: Array = hud.model.s.get("enemies", [])
	spot_index = enemies.find(boss)
	# Its own layer does not inherit the HUD's theme: use the fight's pixel type.
	var type := Theme.new()
	type.default_font = preload("res://redesign/combat_pixel_font.tres")
	theme = type
	var band := PanelContainer.new()
	band.name = "BossIntroBand"
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.032, 0.9)
	style.border_color = accent
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.set_content_margin_all(12)
	style.anti_aliasing = false
	band.add_theme_stylebox_override("panel", style)
	add_child(band)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	band.add_child(column)
	var region_name := str(campaign.region_info().get("name", ""))
	var rows := [
		["BossIntroPlace", "정예 · 승리하면 파츠 선택" if elite else "%d구역 관문%s" % [campaign.region_number(), " · " + region_name if not region_name.is_empty() else ""], 16, accent],
		["BossIntroName", str(boss.get("name", "")), 32 if elite else 40, IVORY],
		["BossIntroLine", line_for(boss), 16, MUTED],
	]
	for row in rows:
		var label := Label.new()
		label.name = str(row[0])
		label.text = str(row[1])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", int(row[2]))
		label.add_theme_color_override("font_color", row[3])
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(label)
	# Across the stage, above the console: the fight's top third.
	band.anchor_left = 0.0; band.anchor_right = 1.0
	band.anchor_top = 0.3; band.anchor_bottom = 0.3
	band.offset_left = 0.0; band.offset_right = 0.0
	band.offset_top = -48.0; band.offset_bottom = 48.0
	band.grow_vertical = Control.GROW_DIRECTION_BOTH
	band.modulate.a = 0.0
	spot_band = band
	var speed: float = maxf(0.3, float(hud.host.preferences.motion_scale()))
	var tween := band.create_tween()
	tween.tween_property(band, "modulate:a", 1.0, 0.2 * speed)
	tween.tween_interval((1.2 if elite else 1.7) * speed)
	tween.tween_property(band, "modulate:a", 0.0, 0.4 * speed)
	tween.tween_callback(finish)
	hud.host.feedback.play("elite" if elite else "gate", true)

## The leader's body on screen, in this layer's coordinates (the same body the HP badges use).
func spot_rect() -> Rect2:
	var board: Control = hud.board if "board" in hud else null
	if board == null or not is_instance_valid(board) or spot_index < 0 or spot_index >= board.get("enemies").size(): return Rect2()
	var body: Rect2 = board.concept_rect(spot_index) if board.has_method("concept_rect") else board.enemy_body_rect(spot_index)
	if not body.has_area(): return Rect2()
	var on_screen := board.get_global_transform_with_canvas() * body
	return (get_global_transform_with_canvas().affine_inverse() * on_screen).grow(10.0)

var band_placed := false

func _process(_delta: float) -> void:
	if spot_band == null or not is_instance_valid(spot_band): return
	if not band_placed: _keep_band_off_leader()
	queue_redraw()

## The band never covers the leader it names: when they meet, it moves up to sit above the body.
func _keep_band_off_leader() -> void:
	var hole := spot_rect()
	if not hole.has_area() or spot_band.size.y <= 0.0: return
	band_placed = true
	var top := spot_band.position.y
	if Rect2(Vector2(0, top), Vector2(size.x, spot_band.size.y)).intersects(hole):
		var height := spot_band.size.y
		var y := maxf(8.0, hole.position.y - height - 6.0)
		spot_band.set_anchors_preset(Control.PRESET_TOP_WIDE)
		spot_band.offset_top = y; spot_band.offset_bottom = y + height

func _draw() -> void:
	if spot_band == null or not is_instance_valid(spot_band): return
	var hole := spot_rect()
	var strength := clampf(spot_band.modulate.a, 0.0, 1.0)
	if not hole.has_area() or strength <= 0.0: return
	var shade := Color(0, 0, 0, SPOT_DIM * strength)
	draw_rect(Rect2(0, 0, size.x, hole.position.y), shade)
	draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), shade)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), shade)
	draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), shade)
	var arm := minf(18.0, hole.size.x * 0.3)
	var line := Color(spot_color, strength)
	# Four corner brackets, 3 px thick, each arm pointing into the hole.
	var box := Rect2(hole.position.round(), hole.size.round())
	for x_side in [0, 1]:
		for y_side in [0, 1]:
			var x := box.position.x if x_side == 0 else box.end.x - arm
			var y := box.position.y if y_side == 0 else box.end.y - 3.0
			draw_rect(Rect2(x, y, arm, 3), line)
			var vx := box.position.x if x_side == 0 else box.end.x - 3.0
			var vy := box.position.y if y_side == 0 else box.end.y - arm
			draw_rect(Rect2(vx, vy, 3, arm), line)

func finish() -> void:
	if get_parent() is CanvasLayer: get_parent().queue_free()
	else: queue_free()

## It never covers what the player does next: any press clears it; the press still goes through.
func _input(event: InputEvent) -> void:
	var pressed := (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch or event is InputEventJoypadButton) and event.is_pressed()
	if pressed and not is_queued_for_deletion(): finish()
