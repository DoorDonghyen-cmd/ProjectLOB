extends Control
## Story scenes (2026-11-08): 출발 3장면, 공급 복구, 귀환. Same language as the approved
## event and depot scenes: the residential art fills the screen, the existing supply
## diagram (story_scene.gd) sits over it, and a story panel on the right holds the beat,
## the prose and one action. Text is unchanged from story_ui.gd before the rework.
## Node names (menu, story_skip, story_next, story_restore, story_results, SupplyScene)
## are kept for the existing flow and tests.
const Art = preload("res://redesign/world_art.gd")
const Diagram = preload("res://redesign/story_scene.gd")
const Readable = preload("res://redesign/ui_readability.gd")
const BACKGROUND = preload("res://assets/art/tower_sample_20261003/residential_tower.png")
## 귀환의 불 켜짐 (2026-11-24, Steam quality P1): unlit art while the supply is cut, the lights
## glowing over the scene's shade once it runs, and at the homecoming the lights coming on one by
## one from the left (tools/build_homecoming_lights.py makes the art and the order).
const Lights = preload("res://redesign/story/homecoming_lights.gd")
const LIGHT_DELAY := 0.5
const LIGHT_SPAN := 2.2
const LIGHT_FADE := 0.3
const LIGHT_GLOW := 0.6
## Source pixels of art copied around a light: the blurred warm wash reaches about this far.
const LIGHT_MARGIN := 42.0
const GOLD := Color("e9c27f")
const IVORY := Color("ebe2d1")
const MUTED := Color("a59c8b")
const COLD := Color("9fb3bd")
const ALERT := Color("f2a38d")

var host
var place := ""
var step_text := ""
var title := ""
var prose := ""
var supplied := false
var released := false
var actions: Array = []
var diagram: Control
var panel: PanelContainer
var status_row: HBoxContainer
var primary: Button
var background: Texture2D = BACKGROUND
var background_path := "res://assets/art/tower_sample_20261003/residential_tower.png"
var light_data: Dictionary = {}
var dark_art: Texture2D
var lights_art: Texture2D
var light_started := -1
var light_done := true

## actions: [[node name, label, callable, primary?], ...]
func configure(screen, place_name: String, step: String, beat_title: String, beat_text: String, is_supplied: bool, is_released: bool, buttons: Array) -> void:
	host = screen
	if host.campaign!=null and int(host.campaign.s.get("map_version",1))>=6:
		background_path="res://assets/art/six_regions_20261119/slum_lower.png"
		background=load(background_path)
	place = place_name
	step_text = step
	title = beat_title
	prose = beat_text
	supplied = is_supplied
	released = is_released
	actions = buttons
	light_data = Lights.ARTS.get(background_path, {})
	if not light_data.is_empty():
		dark_art = load(str(light_data.dark))
		lights_art = load(str(light_data.lights))

func _ready() -> void:
	theme = preload("res://redesign/workbench/theme.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	build()
	resized.connect(layout)
	layout.call_deferred()
	if primary != null: host._focus_control.call_deferred(primary)
	# The homecoming (supply running, control released) lights the neighbourhood up.
	var instant: bool = host != null and host.get("preferences") != null and str(host.preferences.data.get("motion", "normal")) == "instant"
	if supplied and released and not light_data.is_empty() and not instant:
		light_started = Time.get_ticks_msec()
		light_done = false
	set_process(not light_done)

func _process(_delta: float) -> void:
	queue_redraw()
	if light_elapsed() > LIGHT_DELAY + LIGHT_SPAN + LIGHT_FADE + LIGHT_GLOW:
		light_done = true
		set_process(false)
		if host != null and host.get("feedback") != null: host.feedback.play("reward")

func light_elapsed() -> float:
	return INF if light_done else (Time.get_ticks_msec() - light_started) / 1000.0

## 0..1 for the light at this place in the order (1 when not animating).
func light_level(index: int, count: int) -> float:
	if light_done: return 1.0
	var at := LIGHT_DELAY + LIGHT_SPAN * float(index) / maxf(1.0, float(count - 1))
	return clampf((light_elapsed() - at) / LIGHT_FADE, 0.0, 1.0)

## Draws a region of art at its place under the cover fit (Art.cover), moved by shift source pixels.
func _draw_source(art: Texture2D, source: Rect2, tint: Color = Color.WHITE, shift: Vector2 = Vector2.ZERO) -> void:
	var extent := background.get_size()
	var factor := maxf(size.x / extent.x, size.y / extent.y)
	var origin := (extent - size / factor) * 0.5
	var clipped := source.intersection(Rect2(Vector2.ZERO, extent))
	if not clipped.has_area(): return
	draw_texture_rect_region(art, Rect2((clipped.position + shift - origin) * factor, clipped.size * factor), clipped, tint)

func _draw_lit_scene() -> void:
	var rects: Array = light_data.rects
	var full := Rect2(Vector2.ZERO, size)
	if light_done: Art.cover(self, background, full)
	else:
		Art.cover(self, dark_art, full)
		for i in range(rects.size()):
			var level := light_level(i, rects.size())
			if level > 0.0: _draw_source(background, (rects[i] as Rect2).grow(LIGHT_MARGIN), Color(1, 1, 1, level))
	draw_rect(full, Color(0.03, 0.025, 0.02, 0.42))
	# The lights themselves over the shade, and a short warm bloom as each comes on.
	for i in range(rects.size()):
		var level := light_level(i, rects.size())
		if level <= 0.0: continue
		var rect: Rect2 = rects[i]
		_draw_source(lights_art, rect, Color(1, 1, 1, level))
		if light_done: continue
		var at := LIGHT_DELAY + LIGHT_SPAN * float(i) / maxf(1.0, float(rects.size() - 1))
		var age := (light_elapsed() - at) / LIGHT_GLOW
		if age > 0.0 and age < 1.0:
			# Bloom: the light's own pixels, faint and moved out in four directions.
			for ring in range(1, 4):
				var tint := Color(1.0, 0.82, 0.5, 0.22 * (1.0 - age) / ring)
				for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
					_draw_source(lights_art, rect, tint, direction * 2.0 * ring)

func _draw() -> void:
	if light_data.is_empty():
		Art.cover(self, background, Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.025, 0.02, 0.42))
	elif not supplied:
		# Supply cut: the neighbourhood is dark.
		Art.cover(self, dark_art, Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.025, 0.02, 0.42))
	else: _draw_lit_scene()

func compact() -> bool:
	return size.y < 560

func build() -> void:
	diagram = Diagram.new()
	diagram.name = "SupplyScene"
	diagram.backdrop = false
	diagram.supplied = supplied
	diagram.released = released
	add_child(diagram)

	status_row = HBoxContainer.new()
	status_row.name = "SupplyStatus"
	add_child(status_row)
	status(status_row, "정상 · 중앙 제어", MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	status(status_row, "현장 제어 가능" if released else "수동 밸브", GOLD if released else MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	status(status_row, "우리 동네 · 공급 중" if supplied else "우리 동네 · 공급 중단", GOLD if supplied else ALERT, HORIZONTAL_ALIGNMENT_RIGHT)

	var menu := Button.new()
	menu.name = "menu"
	menu.text = "메뉴"
	menu.custom_minimum_size = Vector2(88, 44)
	menu.position = Vector2(16, 14)
	menu.pressed.connect(press.bind(Callable(host, "_to_menu")))
	add_child(menu)

	panel = PanelContainer.new()
	panel.name = "StoryPanel"
	panel.theme_type_variation = &"Inspector"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.052, 0.043, 0.94)
	style.border_width_top = 2
	style.border_color = Color(0.36, 0.31, 0.23, 1)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var kicker := label(column, "StoryPlace", place + ("" if step_text.is_empty() else "  ·  " + step_text), GOLD)
	kicker.theme_type_variation = &"Caption"
	kicker.add_theme_color_override("font_color", GOLD)
	var heading := label(column, "StoryTitle", Readable.keep_words(title), IVORY)
	heading.theme_type_variation = &"SectionTitle"
	label(column, "StoryText", Readable.keep_words(prose), IVORY)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	for entry in actions:
		var button := Button.new()
		button.name = str(entry[0])
		button.text = str(entry[1])
		button.custom_minimum_size = Vector2(0, 52 if bool(entry[3]) else 44)
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
		if button.name == &"story_results": button.custom_minimum_size = Vector2(176, 44)
		if bool(entry[3]):
			preload("res://redesign/ui/button_roles.gd").flow(button)
			primary = button
		button.pressed.connect(press.bind(entry[2]))
		column.add_child(button)

func press(callback: Callable) -> void:
	host.feedback.play("click")
	callback.call()

func status(parent: HBoxContainer, value: String, color: Color, align: HorizontalAlignment) -> void:
	var item := Label.new()
	item.text = value
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.horizontal_alignment = align
	item.add_theme_color_override("font_color", color)
	item.add_theme_color_override("font_outline_color", Color(0.02, 0.016, 0.012, 1))
	item.add_theme_constant_override("outline_size", 4)
	parent.add_child(item)

func label(parent: Control, id: String, value: String, color: Color) -> Label:
	var item := Label.new()
	item.name = id
	item.text = value
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_color_override("font_color", color)
	parent.add_child(item)
	return item

## Panel on the right (a third of the width, 340..480), the diagram fills the rest.
func layout() -> void:
	var margin := 12.0 if compact() else 20.0
	var panel_width := clampf(size.x * 0.36, 340.0, 480.0)
	panel.position = Vector2(size.x - panel_width - margin, margin)
	panel.size = Vector2(panel_width, size.y - margin * 2)
	var left := margin
	var right := panel.position.x - margin
	var top := 66.0 if compact() else 84.0
	var status_height := 28.0
	diagram.position = Vector2(left, top)
	diagram.size = Vector2(maxf(1.0, right - left), maxf(1.0, size.y - top - margin - status_height - 8.0))
	status_row.position = Vector2(left + 8.0, diagram.position.y + diagram.size.y + 4.0)
	status_row.size = Vector2(maxf(1.0, right - left - 16.0), status_height)
	queue_redraw()
