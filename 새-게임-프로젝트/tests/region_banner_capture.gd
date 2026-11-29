extends "res://tests/launch_tour.gd"
## 구역 전환 배너 (2026-11-25): the first look at region 2's map shows the banner once; it fades by
## itself, a second draw of the same region does not show it, and any press clears it at once (so
## the 빌드 작업실 opened right away is never under it). Also the PC hover text of map places.
## Capture region_banner.png. QA_OUTPUT_DIR.
const Graph = preload("res://redesign/pipe_map/graph.gd")
var banner_checks := 0
var banner_fails: Array = []

func ok(value: bool, label: String) -> void:
	banner_checks += 1
	if not value:
		banner_fails.append(label)
		print("FAIL: " + label)

func banner() -> Node:
	var found: Node = host.find_child("RegionBanner", true, false)
	return null if found == null or found.is_queued_for_deletion() else found

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	var c = Campaign.new()
	c.start("single", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	c.s.region = 1; c.s.floor = 0; c.s.node = 0; c.s.phase = "map"
	await remount(c)
	var started := Time.get_ticks_msec()
	# Seen at any frame in the first 600 ms: under a loaded machine (parallel suites) long frames can
	# carry the 2.3 s fade past a fixed check time.
	var seen_banner := banner() != null
	var captured := false
	while Time.get_ticks_msec() - started < 600:
		await process_frame
		if banner() != null:
			seen_banner = true
			if not captured and Time.get_ticks_msec() - started >= 300:
				root.get_texture().get_image().save_png(output.path_join("region_banner.png")); captured = true
	ok(seen_banner, "first look at a new region shows the banner")
	# Let the first banner finish (about 2.3 s) before looking again.
	while Time.get_ticks_msec() - started < 3200: await process_frame
	ok(banner() == null, "the banner goes away by itself")
	host.redraw()
	await settle()
	ok(banner() == null, "a second draw of the same region shows no banner")
	# A press clears it at once.
	host.remove_meta("region_banner")
	host.redraw()
	await settle()
	ok(banner() != null, "banner shown again for the press check")
	for pressed in [true, false]:
		var press := InputEventKey.new()
		press.keycode = KEY_SHIFT
		press.pressed = pressed
		Input.parse_input_event(press)
		await process_frame
	await process_frame
	ok(banner() == null, "a press clears the banner")
	# PC hover text: kind · name on every place, plus what makes it different.
	var places: Array = host.find_children("map_node_*", "Button", true, false).filter(func(b): return b.get_script() != null and str(b.get_script().resource_path).ends_with("place.gd"))
	ok(not places.is_empty(), "map places found")
	ok(places.all(func(b): return str(b.tooltip_text).contains(" · ")), "every place names its kind and name on hover")
	var elite: Array = c.current_nodes().filter(func(n): return bool(n.get("elite", false)))
	if not elite.is_empty(): ok(Graph.place_tooltip(elite[0]).contains("파츠 보상"), "an elite place says it gives a part")
	print("REGION BANNER UI checks=%d failures=%d" % [banner_checks, banner_fails.size()])
	quit(0 if banner_fails.is_empty() else 1)
