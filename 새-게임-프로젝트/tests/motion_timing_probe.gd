extends "res://tests/supply_live_ui.gd"
## Probe (2026-11-27): wall time from pressing an action to the next input being possible, per
## motion setting (보통/빠르게/즉시), in a new live run's first fight at 1920×1080. Same seed and
## inputs for each setting: fire (2 rounds), fire again, cool, swap.
const Map = preload("res://redesign/campaign_content.gd")

func fresh():
	var c = load("res://redesign/live_campaign.gd").new()
	c.start("single", 17, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(false)
	c.enter(int(c.choices().filter(func(n): return n.kind == "combat")[0].id))
	return c

func timed(label: String, button: String) -> float:
	var hud = host.campaign_hud
	if hud == null or not is_instance_valid(hud) or host.campaign.s.phase != "combat": return -1.0
	var b: Button = hud.node(button)
	if b == null or b.disabled or not b.is_visible_in_tree(): return -1.0
	var started := Time.get_ticks_usec()
	b.pressed.emit()
	await process_frame
	var waited := Time.get_ticks_msec()
	while is_instance_valid(hud) and (host.busy or hud.busy) and Time.get_ticks_msec() - waited < 20000: await process_frame
	return (Time.get_ticks_usec() - started) / 1000000.0

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	for motion in ["normal", "fast", "instant"]:
		var c = fresh()
		if is_instance_valid(host): host.free()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host)
		host.preferences.set_value("motion", motion)
		host.presentation_speed = host.preferences.motion_scale()
		host.campaign = c; host.model = c.model; host.page = "run"; host.redraw()
		await settle()
		print("SPEED %s board=%.2f" % [motion, float(host.campaign_hud.board.speed_scale)])
		for i in range(30): await process_frame
		var row: PackedStringArray = []
		for step in [["사격1", "Fire"], ["사격2", "Fire"], ["사격3", "Fire"], ["교체", "Reload"], ["냉각", "Cool"]]:
			var seconds: float = await timed(step[0], step[1])
			row.append("%s %.2fs" % [step[0], seconds])
			for i in range(10): await process_frame
		print("TIMING %s | %s" % [motion, " | ".join(row)])
	quit(0)
