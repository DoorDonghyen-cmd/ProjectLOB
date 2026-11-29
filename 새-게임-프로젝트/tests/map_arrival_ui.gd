extends "res://tests/launch_tour.gd"
## 지나온 길 (2026-11-26): a new live run wins its first fight and settles; the map's first look lights
## the edge just travelled (entry → the cleared place), the light finishes by itself, the next place
## can be picked while it runs, a second look and 즉시 show none. Captures map_arrival_*.png.
const Map = preload("res://redesign/campaign_content.gd")

func graph() -> Control:
	return host.find_child("CityMap", true, false) as Control

func wait_ms(ms: int) -> void:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < ms: await process_frame

func cleared_run(seed_value: int):
	var c = load("res://redesign/live_campaign.gd").new()
	c.start("single", seed_value, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(false)
	var first: Dictionary = c.choices().filter(func(n): return n.kind == "combat")[0]
	check(c.enter(int(first.id)), "first fight entered")
	check(solve_and_win(c) and c.s.phase == "reward", "first fight won")
	for i in range(4):
		if c.s.phase == "map": break
		var options: Array = c.reward_options()
		c.reward("skip" if options.is_empty() or c.combat_credit_receipt().size() > 0 else str(options[0]))
	check(c.s.phase == "map", "settled back to the map")
	return c

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	var c = cleared_run(17)
	# Presence checks in slow time: on a loaded machine long frames could finish the 0.56 s light
	# (보통 0.8 since 2026-11-27) before the check. The "finishes by itself" check runs at normal speed.
	Engine.time_scale = 0.25
	await mount(c)
	await process_frame
	var map: Control = graph()
	check(map != null, "map shown")
	if map == null: quit(1); return
	check(map.arrival_edge() == 0 and map.current == int(c.s.node), "the edge into the cleared place is the region entry")
	check(map.arrival_running(), "the first look lights the edge just travelled")
	await wait_ms(250)
	root.get_texture().get_image().save_png(output.path_join("map_arrival_mid.png"))
	check(map.arrival_running() and map.arrival > 0.0, "the light is part way along")
	# Picking the next place while it runs.
	var next_id: int = int(c.choices()[0].id)
	var place: Button = map.get_node("map_node_%d" % next_id)
	place.pressed.emit()
	await process_frame
	check(map.selection == next_id, "a place can be picked while the light runs")
	Engine.time_scale = 1.0
	await wait_ms(1200)
	check(not map.arrival_running(), "the light finishes by itself")
	root.get_texture().get_image().save_png(output.path_join("map_arrival_done.png"))
	host.redraw(); await settle()
	check(not graph().arrival_running(), "a second look at the same map shows no light")
	# 즉시: nothing.
	var quick = cleared_run(23)
	await mount(quick)
	host.remove_meta("map_arrival")
	host.preferences.data.motion = "instant"
	host.redraw(); await settle()
	check(not graph().arrival_running() and graph().feedback_scale == 0.0, "즉시 shows no light")
	host.preferences.data.motion = "normal"
	# A deeper place: the edge comes from the place visited before.
	var deep = cleared_run(31)
	var step: Dictionary = deep.choices().filter(func(n): return n.kind == "combat")[0] if deep.choices().any(func(n): return n.kind == "combat") else {}
	if not step.is_empty():
		var before := int(deep.s.node)
		check(deep.enter(int(step.id)) and solve_and_win(deep), "second fight won")
		for i in range(4):
			if deep.s.phase == "map": break
			var options: Array = deep.reward_options()
			deep.reward("skip" if options.is_empty() or deep.combat_credit_receipt().size() > 0 else str(options[0]))
		if deep.s.phase == "map":
			Engine.time_scale = 0.25
			await mount(deep); await process_frame
			check(graph().arrival_edge() == before and graph().arrival_running(), "the second place lights the edge from the first")
			await wait_ms(180)
			root.get_texture().get_image().save_png(output.path_join("map_arrival_deep.png"))
	Engine.time_scale = 1.0
	print("MAP ARRIVAL UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
