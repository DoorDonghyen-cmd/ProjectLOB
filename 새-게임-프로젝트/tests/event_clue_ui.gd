extends "res://tests/supply_live_ui.gd"
## 조우 단서 (2026-11-26, art finish review §3): every encounter's choice clue is read whole — it
## wraps at spaces to at most two lines inside its button, nothing ends in "…", and the choices stay
## inside the screen — at 1920×1080 and 1280×800. Short phone screens keep hiding the clue (tooltip).
## A new live run's map is used; the event place is entered directly. Captures event_<kind>_<w>.png.
const Map = preload("res://redesign/campaign_content.gd")
const Encounters = preload("res://redesign/encounter_scenes.gd")

func event_run(kind: String):
	for seed_value in range(1, 80):
		var c = load("res://redesign/live_campaign.gd").new()
		c.start("single", seed_value, 0, "balanced", Map.RouteMap.VERSION, "work", true)
		# 조우 7종 (2026-11-28): a new run as the title starts it (hand loading, 탄환 v3) deals all seven.
		c.begin_ascension(); c.enable_special_hand()
		while c.departure_pending(): c.advance_departure(false)
		var nodes: Array = c.current_nodes()
		var found: Array = nodes.filter(func(n): return n.kind == "event" and str(n.get("event", "siphon")) == kind)
		if found.is_empty(): continue
		var target: Dictionary = found[0]
		var before: Array = nodes.filter(func(n): return n.next.has(target.id))
		if before.is_empty(): continue
		c.s.floor = int(before[0].floor); c.s.node = int(before[0].id); c.s.phase = "map"
		if c.enter(int(target.id)) and c.s.phase == "event": return c
	return null

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	for kind in Encounters.SCENES:
		var c = event_run(str(kind))
		if not check(c != null, "a live run reaches the %s encounter" % kind): continue
		for extent in [Vector2i(1920, 1080), Vector2i(1280, 800)]:
			root.size = extent
			await mount(c)
			var screen: Node = host.find_child("EventScreen", true, false)
			if not check(screen != null, "%s encounter shown at %dx%d" % [kind, extent.x, extent.y]): continue
			for option in Encounters.scene(str(kind)).choices:
				var button: Button = screen.find_child("Choice_" + str(option.id), true, false)
				if not check(button != null, "%s choice %s shown" % [kind, option.id]): continue
				var hint: Label = null
				for label in button.find_children("*", "Label", true, false):
					if label.text.replace(char(0x2060), "").contains(str(option.hint).left(6)): hint = label
				if not check(hint != null and hint.is_visible_in_tree(), "%s %s clue visible at %dx%d" % [kind, option.id, extent.x, extent.y]): continue
				check(hint.get_line_count() <= 2 and hint.get_visible_line_count() >= hint.get_line_count(), "%s %s clue is read whole (%d lines) at %dx%d" % [kind, option.id, hint.get_line_count(), extent.x, extent.y])
				var inside := button.get_global_rect().grow(1.0)
				check(inside.encloses(hint.get_global_rect()), "%s %s clue stays inside its button at %dx%d" % [kind, option.id, extent.x, extent.y])
				check(button.get_global_rect().end.y <= root.size.y, "%s %s choice stays on screen at %dx%d" % [kind, option.id, extent.x, extent.y])
			root.get_texture().get_image().save_png(output.path_join("event_%s_%d.png" % [kind, extent.x]))
	print("EVENT CLUE UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
