extends "res://tests/launch_tour.gd"
## Probe (2026-11-25): static memory around the first volley of a normal first fight, and of the
## same fight with the performance sample's tough far enemies. QA_OUTPUT_DIR.

func mb() -> float:
	return snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)

func volley(tough: bool) -> void:
	var c = Campaign.new()
	c.start("burst", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	c.enter(int(first[0].id)); c.sync_combat()
	if tough:
		for e in c.model.s.enemies: e.hp = 9999; e.max_hp = 9999; e.distance = float(e.distance) + 40.0
	await remount(c)
	for _i in 30: await process_frame
	var before := mb()
	print("PROBE pre resources=", Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), " objects=", Performance.get_monitor(Performance.OBJECT_COUNT))
	var hud = host.campaign_hud
	var stamps: Array = []
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE; key.physical_keycode = KEY_SPACE; key.pressed = pressed
		Input.parse_input_event(key)
	var started := Time.get_ticks_msec()
	var peak := before
	while Time.get_ticks_msec() - started < 4000:
		await process_frame
		peak = maxf(peak, mb())
		if Time.get_ticks_msec() - started > 300 and hud != null and is_instance_valid(hud) and not hud.busy: break
	for _i in 60: await process_frame
	print("PROBE tough=", tough, " before=", before, " peak=", peak, " after=", mb(), " shots=", int(c.model.s.shots), " ms=", Time.get_ticks_msec() - started, " resources=", Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), " objects=", Performance.get_monitor(Performance.OBJECT_COUNT), " history_bytes=", var_to_bytes(c.model.s.history).size(), " state_bytes=", var_to_bytes(c.model.s).size())

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	print("PROBE start=", mb())
	# The fire forecast on its own, held like a cache would hold it.
	var probe_run = Campaign.new()
	probe_run.start("burst", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while probe_run.departure_pending(): probe_run.advance_departure(false)
	var fights: Array = probe_run.choices().filter(func(n): return str(n.kind) == "combat")
	probe_run.enter(int(fights[0].id)); probe_run.sync_combat()
	var held: Array = []
	var m0 := mb()
	var t0 := Time.get_ticks_msec()
	held.append(preload("res://redesign/forecast.gd").analyze(probe_run.model.s, false, true))
	print("PROBE forecast analyze: +", snappedf(mb() - m0, 0.1), " MB held, ", Time.get_ticks_msec() - t0, " ms, branches=", held[0].get("branches", -1))
	held.clear()
	print("PROBE after release=", mb())
	await volley(false)
	await volley(false)
	await volley(true)
	# Bisect: no sound, then no motion. A fresh main scene each time so caches start empty.
	for setting in [["effects_volume", 0.0], ["motion", "instant"]]:
		host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		host.preferences.data[setting[0]] = setting[1]
		host.feedback.configure(host.preferences.data) if "feedback" in host else null
		print("PROBE setting ", setting)
		await volley(false)
	print("FIRE MEMORY PROBE done")
	quit(0)
