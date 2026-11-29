extends Control
## 첫 전투 안내 (2026-11-24, Steam quality): in the first fight of a player's first run, five short
## steps point at the real HUD — the magazine, choosing rounds, firing, heat, cooling and the swap —
## with the rest of the screen dimmed. The player can act at any time (nothing here takes input but
## the two buttons); the firing step moves on when a shot is fired. 다음 / 안내 끄기, and it never
## shows again (preferences first_steps_done). Off with 상황 도움말 off, on later fights and on the
## ascension ladder.
const GOLD := Color("e9c27f")
const IVORY := Color("ebe2d1")
const MUTED := Color("a59c8b")
const Trial = preload("res://redesign/fire_heat_trial.gd")

var hud
var steps: Array = []
var step := 0
var turns_at := 0
var panel: PanelContainer
var heading: Label
var body: Label
var counter: Label
var next_button: Button

## Scripted test runs press the HUD's real buttons; the guide panel would cover them. Its own check
## turns it on.
static var in_tests := false

static func wanted(owner) -> bool:
	if not in_tests and (Engine.get_main_loop() as Object).get_script() != null: return false
	var prefs: Dictionary = owner.host.preferences.data
	if not bool(prefs.get("hints", true)) or bool(prefs.get("first_steps_done", false)): return false
	var campaign = owner.host.campaign
	return campaign != null and int(campaign.s.clears) == 0 and int(campaign.profile.get("ascension", 0)) == 0 and campaign.magazine_enabled()

func _init(owner) -> void:
	hud = owner
	name = "FirstSteps"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	var keys := not DisplayServer.is_touchscreen_available()
	# 특수탄 손패 장전 (2026-11-27): the player has just placed the specials; basic rounds filled the rest.
	var hand_loading: bool = preload("res://redesign/special_hand.gd").enabled(hud.model.s)
	steps = [
		{"target": "MagazineHousing", "title": "탄창", "text": ("놓은 특수탄 외의 칸은 일반탄이 채웁니다. 왼쪽부터 발사합니다." if hand_loading else "보유 탄을 섞어 장전합니다. 왼쪽부터 발사합니다.") + "\n큰 숫자: 피해 · 아래 숫자: 발열."},
	]
	if Trial.range_enabled(hud.model.s):
		steps.append({"target": "MagazineHousing", "title": "발수 고르기", "text": "첫 탄을 오른쪽으로 드래그해 발수를 고릅니다." + ("\n게임패드는 LB/RB." if pad_connected() else "\n키보드는 1~9, Q/E." if keys else "")})
	steps.append({"target": "Fire", "title": "사격", "text": "선택한 발수만큼 발사. 사격 1회당 적 1행동.\n사격 버튼을 누르세요." + ("  (X)" if pad_connected() else "  (Space)" if keys else ""), "advance": "fire"})
	steps.append({"target": "HeatGroup", "title": "열", "text": "발사 시 열 상승. 한계 도달 시 과열.\n옆 숫자: 과열까지 남은 열."})
	steps.append({"target": "SupportActions", "title": "냉각 · 탄창 교체", "text": "냉각: 적 1행동 · 열 0 · 남은 탄 유지.\n탄창 교체: 새 탄창 장전 · 적 %d행동 · 열 유지." % hud.model.reload_cost() + ("\n새 탄창마다 특수탄을 다시 고릅니다." if hand_loading else "")})
	build_panel()
	show_step(0)

func build_panel() -> void:
	panel = PanelContainer.new()
	panel.name = "FirstStepsPanel"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.052, 0.043, 0.96)
	style.border_color = GOLD
	style.set_border_width_all(2)
	style.set_content_margin_all(14)
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size.x = 400
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	heading = Label.new()
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	counter = Label.new()
	counter.add_theme_color_override("font_color", MUTED)
	top.add_child(counter)
	body = Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", IVORY)
	body.custom_minimum_size.x = 372
	column.add_child(body)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	var skip := Button.new()
	skip.name = "FirstStepsSkip"
	skip.text = "안내 끄기"
	skip.custom_minimum_size = Vector2(0, 40)
	skip.pressed.connect(finish)
	actions.add_child(skip)
	next_button = Button.new()
	next_button.name = "FirstStepsNext"
	next_button.custom_minimum_size = Vector2(96, 40)
	next_button.pressed.connect(next)
	actions.add_child(next_button)

func show_step(index: int) -> void:
	step = index
	var entry: Dictionary = steps[step]
	heading.text = str(entry.title)
	body.text = preload("res://redesign/ui_readability.gd").keep_words(str(entry.text))
	counter.text = "%d / %d" % [step + 1, steps.size()]
	next_button.text = ("시작" if step == steps.size() - 1 else "다음") + (" (A)" if pad_connected() and not entry.has("advance") else "")
	turns_at = int(hud.model.s.turns)
	queue_redraw()

static func pad_connected() -> bool:
	return not Input.get_connected_joypads().is_empty()

## 게임패드 (2026-11-25): the guide's 다음 sits in its own layer, out of the HUD's focus path, so A
## moves it on while a reading step is shown. The firing step leaves A to the HUD (and X fires).
func _input(event: InputEvent) -> void:
	if steps.is_empty() or steps[step].has("advance"): return
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A and event.is_pressed():
		get_viewport().set_input_as_handled()
		next()

func next() -> void:
	if step + 1 >= steps.size(): finish()
	else: show_step(step + 1)

func finish() -> void:
	hud.host.preferences.set_value("first_steps_done", true)
	# The layer it sits in goes with it.
	if get_parent() is CanvasLayer: get_parent().queue_free()
	else: queue_free()

## The part's rectangle on screen, in this layer's coordinates (both share the viewport).
func target_rect() -> Rect2:
	var target := hud.node(str(steps[step].target)) as Control
	if target == null or not target.is_visible_in_tree(): return Rect2()
	var on_screen := target.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, target.size)
	var mine := get_global_transform_with_canvas().affine_inverse()
	return mine * on_screen

func _process(_delta: float) -> void:
	if steps.is_empty(): return
	if str(steps[step].get("advance", "")) == "fire" and int(hud.model.s.turns) > turns_at and not hud.busy:
		next()
		return
	place_panel()
	queue_redraw()

## Beside the highlighted part: above it when there is room, else below; inside the screen.
func place_panel() -> void:
	var r := target_rect()
	var extent := panel.get_combined_minimum_size()
	panel.size = extent
	var at := Vector2(r.position.x, r.position.y - extent.y - 14)
	if at.y < 8: at.y = r.end.y + 14
	at.x = clampf(at.x, 8, maxf(8, size.x - extent.x - 8))
	at.y = clampf(at.y, 8, maxf(8, size.y - extent.y - 8))
	panel.position = at.round()

func _draw() -> void:
	var r := target_rect()
	if not r.has_area(): return
	var shade := Color(0, 0, 0, 0.45)
	var hole := r.grow(6)
	draw_rect(Rect2(0, 0, size.x, hole.position.y), shade)
	draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), shade)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), shade)
	draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), shade)
	var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 260.0)
	draw_rect(hole, Color(GOLD, pulse), false, 3.0)
