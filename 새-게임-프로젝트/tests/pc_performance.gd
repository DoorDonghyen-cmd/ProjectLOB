extends "res://tests/launch_tour.gd"
## PC performance (2026-11-25, Steam first). Real window, vsync and frame cap off, so the numbers
## are what the game can do on this machine, not what the display allows:
##   - each main screen for a few seconds at 1920×1080, 2560×1440 and 3840×2160 (the window may be
##     clamped by the desktop; the size actually used is recorded): mean FPS, 99th percentile and
##     worst frame time, draw calls, video memory;
##   - combat while volleys fire (Space, as a player would), the heaviest moment on screen;
##   - a soak of 30 map → combat → map cycles: node count, orphan nodes and static memory growth.
## Writes performance.json and prints PERF lines. Checks: 1080p p99 under 16.7 ms on every
## screen, and no growth of nodes or orphans over the soak.
const SAMPLE_SECONDS := 3.0
var perf_checks := 0
var perf_fails: Array = []
var rows: Array = []

func ok(value: bool, label: String) -> void:
	perf_checks += 1
	if not value:
		perf_fails.append(label)
		print("FAIL: " + label)

func sample(label: String, extent: Vector2i, during: Callable = Callable()) -> Dictionary:
	# Settle first so loading and the screen's entrance motion are not counted.
	for _i in 20: await process_frame
	var frames: Array = []
	var draws := 0
	var started := Time.get_ticks_usec()
	var last := started
	var next_action := 0.0
	while float(Time.get_ticks_usec() - started) / 1000000.0 < SAMPLE_SECONDS:
		if during.is_valid() and float(Time.get_ticks_usec() - started) / 1000000.0 >= next_action:
			during.call()
			next_action += 0.25
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append(float(now - last) / 1000.0)
		last = now
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	frames.sort()
	var total := 0.0
	for f in frames: total += f
	var row := {
		"screen": label,
		"requested": "%dx%d" % [extent.x, extent.y],
		"window": "%dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"frames": frames.size(),
		"fps": snappedf(1000.0 * frames.size() / total, 0.1),
		"p99_ms": snappedf(float(frames[int(frames.size() * 0.99) - 1]), 0.01),
		"worst_ms": snappedf(float(frames.back()), 0.01),
		"draw_calls": draws,
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	}
	rows.append(row)
	print("PERF ", JSON.stringify(row))
	return row

func fight_campaign():
	var c = Campaign.new()
	c.start("burst", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	return c

func enter_fight(c) -> void:
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	c.enter(int(first[0].id)); c.sync_combat()
	# Long enough to keep firing for the whole sample: tough and far away.
	for e in c.model.s.enemies:
		e.hp = 9999; e.max_hp = 9999; e.distance = float(e.distance) + 40.0

func space() -> void:
	var hud = host.campaign_hud
	if hud == null or hud.busy: return
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE; key.physical_keycode = KEY_SPACE; key.pressed = pressed
		Input.parse_input_event(key)

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_position(Vector2i(0, 0))
	for extent in [Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]:
		root.size = extent
		DisplayServer.window_set_size(extent)
		if is_instance_valid(host): host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		host.preferences.data.guide_seen = true
		await sample("title", extent)
		var c = fight_campaign()
		await remount(c)
		await sample("map", extent)
		await tap("city_deck")
		await sample("build_workshop", extent)
		await remount(c)
		enter_fight(c)
		await remount(c)
		await sample("combat_idle", extent)
		await sample("combat_firing", extent, space)
		ok(host.campaign_hud != null and int(c.model.s.shots) > 0, "volleys fired during the combat sample %dx%d (%d shots)" % [extent.x, extent.y, int(c.model.s.shots)])
	for row in rows:
		if str(row.requested) == "1920x1080":
			ok(float(row.p99_ms) < 16.7, "1080p %s keeps 99%% of frames under 16.7 ms (%.2f)" % [row.screen, float(row.p99_ms)])
	# Soak: 30 map → combat → map cycles in one window.
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_size(root.size)
	var soak: Array = []
	for cycle in range(31):
		var fresh = fight_campaign()
		await remount(fresh)
		enter_fight(fresh)
		await remount(fresh)
		for _i in 6: await process_frame
		space()
		for _i in 30: await process_frame
		fresh.s.phase = "map"
		await remount(fresh)
		for _i in 10: await process_frame
		soak.append({"cycle": cycle, "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)})
	# Cycle 0 warms caches; compare cycle 5 with the last.
	var early: Dictionary = soak[5]
	var late: Dictionary = soak.back()
	print("SOAK early=", JSON.stringify(early), " late=", JSON.stringify(late))
	ok(int(late.nodes) <= int(early.nodes) * 1.05 + 20, "nodes do not grow over 25 cycles (%d → %d)" % [int(early.nodes), int(late.nodes)])
	ok(int(late.orphans) <= int(early.orphans) + 10, "orphan nodes do not pile up (%d → %d)" % [int(early.orphans), int(late.orphans)])
	ok(float(late.static_mb) <= float(early.static_mb) * 1.10 + 8.0, "static memory stays flat (%.1f → %.1f MB)" % [float(early.static_mb), float(late.static_mb)])
	var file := FileAccess.open(output.path_join("performance.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"screens": rows, "soak": soak, "renderer": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_video_adapter_api_version()}, "\t"))
	file.close()
	print("PC PERFORMANCE checks=%d failures=%d" % [perf_checks, perf_fails.size()])
	quit(0 if perf_fails.is_empty() else 1)
