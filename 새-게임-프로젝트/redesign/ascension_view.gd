extends RefCounted
## 승천 window content (2026-11-16, docs/direction/ascension-endgame.md). Shown like Slay the Spire 1:
## a level is "승천 N", each level is one plain effect sentence, rules accumulate.
## Left: the open levels of one gun. Right: the selected level's own rule and every rule in force.
## Used from the equipment page (choose a level) and the map/combat menu (read only).
const Ascension = preload("res://redesign/ascension.gd")
const Content = preload("res://redesign/content.gd")
const Readable = preload("res://redesign/ui_readability.gd")
const SEAL := Color("d8644a")
const SEAL_DARK := Color("3a1a14")
const GOLD := Color("e3c27a")
const INK := Color("e1dccc")
const MUTED := Color("a5a294")
const DIM := Color("6f6c62")

## Fill `column`. `on_pick` (Callable(level)) is empty for the read-only view.
static func build(column: VBoxContainer, host: Control, profile: Dictionary, gun: String, selected: int, on_pick: Callable = Callable()) -> void:
	var open := Ascension.open_level(profile, gun)
	var cleared := Ascension.clear_level(profile, gun)
	var gun_name := str(Content.GUNS[gun].name)
	var head := "%s · 해금 %s · 최고 클리어 %s" % [gun_name, Ascension.label(open), "없음" if cleared < 0 else Ascension.label(cleared)]
	var summary: Label = host._label(column, head, 16, MUTED)
	summary.name = "AscensionSummary"
	var body: HBoxContainer = host._row(column)
	body.name = "AscensionBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Level list: every open level and the next locked one. Only numbers, like the reference.
	var scroll := ScrollContainer.new()
	scroll.name = "AscensionList"
	scroll.custom_minimum_size = Vector2(host._scaled(176), host._scaled(200))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	var last := mini(open + 1, Ascension.LIMIT)
	for level in range(0, last + 1):
		var locked := level > open
		var text := Ascension.label(level)
		if locked: text += "  잠김"
		elif level <= cleared: text += "  ✓"
		var row := Button.new()
		row.name = "ascension_level_%d" % level
		row.text = text
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.toggle_mode = true
		row.disabled = locked
		row.custom_minimum_size.y = host._scaled(40)
		row.add_theme_font_size_override("font_size", host._font_scaled(16))
		row.set_pressed_no_signal(level == selected)
		if level == selected:
			for state in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color"]: row.add_theme_color_override(state, SEAL)
		if on_pick.is_valid() and not locked:
			row.pressed.connect(func(): on_pick.call(level))
		elif not locked:
			row.pressed.connect(func():
				# Read-only view: re-open on the pressed level.
				var parent := column
				for child in parent.get_children(): child.queue_free()
				build.call_deferred(parent, host, profile, gun, level, Callable()))
		list.add_child(row)
	# Detail of the selected level: its own rule first, then all rules in force.
	var detail := VBoxContainer.new()
	detail.name = "AscensionDetail"
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 6)
	body.add_child(detail)
	var heading: Label = host._label(detail, Ascension.label(selected), 32, SEAL)
	heading.name = "AscensionTitle"
	var newest: Label = host._label(detail, Readable.keep_words(Ascension.newest(selected)), 16, INK)
	newest.name = "AscensionNewest"
	var rules := Ascension.active(selected)
	if not rules.is_empty():
		host._label(detail, "적용 중인 규칙", 16, GOLD)
	for entry in rules:
		var line: Label = host._label(detail, Readable.keep_words("%d · %s" % [int(entry.level), str(entry.text)]), 16, INK if int(entry.level) == selected else MUTED)
		line.name = "AscensionRule%d" % int(entry.level)
	var best: Array = profile.get("ascension_best", {}).get("%s:%d" % [gun, selected], [])
	var record := "최고 기록 · 없음"
	if best.size() == 2: record = "최고 기록 · 클리어" if int(best[0]) >= 5 else "최고 기록 · %d구역 %d층" % [int(best[0]) + 1, int(best[1])]
	host._label(detail, record, 16, MUTED)

## Two-line caption of the equipment selector key (the sentences are in the window).
static func key_text(level: int) -> String:
	var count := Ascension.active(level).size()
	return Ascension.label(level) + "\n" + ("규칙 %d개 · 보기" % count if count > 0 else "추가 규칙 없음")
