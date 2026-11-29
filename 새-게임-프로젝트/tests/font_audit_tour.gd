extends "res://tests/launch_tour.gd"
## Font audit (2026-11-15, user: "폰트마다 다른 느낌이 나는데 실제로 그러한지"). The launch tour, and on
## every capture each visible text control's actual font and size. QA_OUTPUT_DIR/fonts.json:
## {screen: {font: {count, sizes (logical→on-screen px), samples}}}. Not a pass/fail check.
var fonts := {}

func capture(label: String) -> void:
	await super.capture(label)
	var screen := {}
	_walk(root, screen)
	fonts[label] = screen
	var file := FileAccess.open(output.path_join("fonts.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(fonts, "  "))

func _walk(node: Node, screen: Dictionary) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree(): return
	if node is Control:
		var control := node as Control
		var text := ""
		var font: Font = null
		var size := 0
		if control is Label:
			text = (control as Label).text; font = control.get_theme_font("font"); size = control.get_theme_font_size("font_size")
		elif control is Button:
			text = (control as Button).text; font = control.get_theme_font("font"); size = control.get_theme_font_size("font_size")
		elif control is RichTextLabel:
			text = (control as RichTextLabel).get_parsed_text(); font = control.get_theme_font("normal_font"); size = control.get_theme_font_size("normal_font_size")
		elif control is LineEdit:
			text = (control as LineEdit).text; font = control.get_theme_font("font"); size = control.get_theme_font_size("font_size")
		if not text.strip_edges().is_empty() and control.get_global_rect().intersects(Rect2(Vector2.ZERO, Vector2(root.size))):
			var key := font_key(font)
			# Size on the real screen: logical size × canvas transform × window stretch.
			var scale := (control.get_viewport().get_final_transform() * control.get_global_transform_with_canvas()).get_scale().y
			var shown := "%d→%.1fpx" % [size, size * scale]
			if not screen.has(key): screen[key] = {"count": 0, "sizes": [], "samples": []}
			screen[key].count += 1
			if not screen[key].sizes.has(shown): screen[key].sizes.append(shown)
			if screen[key].samples.size() < 6: screen[key].samples.append("%s: %s" % [control.name, text.replace("\n", " / ").left(40)])
	for child in node.get_children(): _walk(child, screen)

static func font_key(font: Font) -> String:
	if font == null: return "없음"
	if font == ThemeDB.fallback_font: return "Godot 기본 폰트(" + font.get_font_name() + ", 한글은 시스템 대체)"
	var source := font
	var extra := ""
	if font is FontVariation:
		var variation := font as FontVariation
		if variation.base_font != null: source = variation.base_font
		if not variation.variation_opentype.is_empty(): extra = " " + str(variation.variation_opentype)
		if variation.spacing_glyph != 0 or variation.variation_embolden != 0.0: extra += " 변형"
	var path := source.resource_path.get_file() if not source.resource_path.is_empty() else source.get_font_name()
	return path + extra
