extends "res://tests/supply_live_ui.gd"
## 지도 공간 (2026-11-26): on PC-size windows the place-kind legend moves from the row above the map
## into the side column under the state key, so the route board gets that height back; every legend
## entry stays visible and clear of the state key and the selection sheet. Phone sizes keep the top
## row. Captures map_space_<w>x<h>.png.
const Map = preload("res://redesign/campaign_content.gd")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	var c = load("res://redesign/live_campaign.gd").new()
	c.start("single", 17, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(false)
	check(c.s.phase == "map", "new run on the map")
	var cases := [[Vector2i(1920, 1080), true], [Vector2i(2560, 1440), true], [Vector2i(1280, 800), true], [Vector2i(1920, 1009), true], [Vector2i(844, 390), false], [Vector2i(1170, 540), null]]
	for entry in cases:
		var extent: Vector2i = entry[0]
		root.size = extent
		await mount(c)
		for i in range(6): await process_frame
		await settle()
		var screen: Node = host.find_child("PipeMapScreen", true, false)
		if screen == null: screen = host.find_children("*", "VBoxContainer", true, false).filter(func(n): return n.has_method("legend_in_side")).front()
		var tag := "%dx%d" % [extent.x, extent.y]
		if not check(screen != null, "map shown at " + tag): continue
		var side: bool = screen.legend_in_side()
		print("MAP SPACE %s legend=%s scroll=%s" % [tag, "side" if side else "top", str(screen.node("MapScroll").size)])
		if entry[1] != null: check(side == bool(entry[1]), "legend %s at %s" % ["in the side column" if entry[1] else "on top", tag])
		var legend: Control = screen.node("MapLegend")
		var view := Rect2(Vector2.ZERO, Vector2(root.size))
		var items: Array = legend.get_children()
		check(items.size() == 8 and items.all(func(item): return item.is_visible_in_tree() and view.encloses(item.get_global_rect())), "all 8 legend entries on screen at " + tag)
		if side:
			var spacer: Control = screen.node("Spacer")
			var key: Control = screen.node("StateKey")
			var sheet: Control = screen.node("MapRouteSheet")
			check(key.is_visible_in_tree(), "state key still shown at " + tag)
			check(items.all(func(item): return spacer.get_global_rect().grow(1).encloses(item.get_global_rect())), "legend entries inside the side column at " + tag)
			check(items.all(func(item): return not item.get_global_rect().intersects(key.get_global_rect()) and not item.get_global_rect().intersects(sheet.get_global_rect())), "legend clear of the state key and selection sheet at " + tag)
			check(items.all(func(item): return (item.get_node("Text") as Label).get_line_count() == 1), "legend names on one line at " + tag)
			check(items.all(func(item):
				var text: Label = item.get_node("Text")
				return text.get_theme_font_size("font_size") >= 16 and text.get_theme_font("font").get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text.get_theme_font_size("font_size")).x <= text.size.x + 0.5), "legend names readable and uncut at " + tag)
			# The board starts right under the header now.
			check(screen.node("MapWorkspace").get_global_rect().position.y < screen.node("Header").get_global_rect().end.y + 40, "route board starts under the header at " + tag)
		root.get_texture().get_image().save_png(output.path_join("map_space_%s.png" % tag))
	print("MAP SPACE UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
