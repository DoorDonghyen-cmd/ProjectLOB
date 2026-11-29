extends "res://tests/launch_tour.gd"
## Steam quality review (2026-11-24): one real volley in the first combat captured every few frames,
## so the feel of firing (muzzle, travel, hit, damage numbers, enemy reaction) can be judged from
## stills at a PC size. QA_TOUR_SIZE (default 1920x1080), QA_FEEL_STEP frames between captures.

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	var size_text := OS.get_environment("QA_TOUR_SIZE")
	if size_text.is_empty(): size_text = "1920x1080"
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	var step := maxi(1, int(OS.get_environment("QA_FEEL_STEP")) if not OS.get_environment("QA_FEEL_STEP").is_empty() else 4)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	var c = Campaign.new()
	c.start(gun, tour_seed, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	# QA_FEEL_SETUP=strong: a late-run style volley (compressed 철갑탄, 돌파 구동핵 and 선두 격발기), so
	# big hits, kills and the finish show; the default is the real first volley of a new run.
	if OS.get_environment("QA_FEEL_SETUP") == "strong":
		c.model.s.deck = ["pierce_c", "pierce_c", "pierce_c", "pierce_c", "pierce_c", "pierce_c", "pierce_c"]
		for part in ["siege_drive", "opening"]:
			if not c.s.parts.has(part): c.s.parts.append(part)
			c.equip(part)
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	if first.is_empty() or not c.enter(int(first[0].id)): note("no combat"); quit(1); return
	c.sync_combat()
	await remount(c)
	await capture("feel_000_ready")
	var fire: Button = host.campaign_hud.node("Fire")
	if fire == null or fire.disabled: note("fire unavailable"); quit(1); return
	fire.pressed.emit()
	var frames := int(OS.get_environment("QA_FEEL_FRAMES")) if not OS.get_environment("QA_FEEL_FRAMES").is_empty() else 120
	for i in range(1, frames + 1):
		await process_frame
		# Saved straight from the frame: capture() settles first and would skip the motion.
		if i % step == 0: root.get_texture().get_image().save_png(output.path_join("feel_%03d.png" % i))
	note("feel frames captured, step %d" % step)
	quit(0)
