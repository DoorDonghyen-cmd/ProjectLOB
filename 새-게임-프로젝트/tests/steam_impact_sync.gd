extends "res://tests/campaign_magazine_ui.gd"
## Controlled art fixtures. Use the public Fire input and compare the complete real resolver.
const SurfaceCases = preload("res://tests/surface_fx_cases.gd")
const Live = preload("res://redesign/live_campaign.gd")
var observing := false
var case_id := ""
var trace: Array = []
var pictures: Dictionary = {}
var runs: Array = []
var contact_frames := 0
var held_time := -1.0
var new_clock := false

func observe() -> void:
	if not observing or not is_instance_valid(host.campaign_hud): return
	var b = host.campaign_hud.board
	if b.launch_ready and not b.bullet.is_empty() and not pictures.has("flight"):
		pictures.flight = root.get_texture().get_image()
	if b.damage_popups.is_empty(): return
	contact_frames += 1
	var age: float = b.contact_time - b.contact_started if new_clock else b.amplify_elapsed()
	var row := {"frame": contact_frames, "age": age, "scene_age": b.impact_time - b.impact_started,
		"hold": b.hit_stop_active, "flash": b.hit_flashing(0), "shake": str(b.shake_offset()), "number_age": b.amplify_elapsed(),
		"amplifying": b.amplifying(b.damage_popups[0]), "pulse": b.pulse,
		"tier": b.firing_profile.get("tier", 0), "number": b.damage_popups[0].number,
		"body_offset": str(b._actor_offset(0)), "finish": b.finish_active}
	trace.append(row)
	if new_clock and not b.reduced_feedback and not b.fast_forward:
		if b.hit_stop_active:
			if held_time < 0.0: held_time = age
			check(is_equal_approx(age, held_time), "contact beat holds with the local hit stop " + case_id)
		check(is_equal_approx(Engine.time_scale, 1.0), "presentation leaves engine time alone " + case_id)
	var key := ""
	if not pictures.has("contact"): key = "contact"
	elif b.hit_stop_active and not pictures.has("hold"): key = "hold"
	elif age >= 0.06 and age < 0.15 and not pictures.has("release"): key = "release"
	elif age >= 0.18 and not pictures.has("settle"): key = "settle"
	if not key.is_empty(): pictures[key] = root.get_texture().get_image()

func exercise(kind: String, reduced: bool = false, speed: float = 1.0, skip: bool = false) -> void:
	var c
	if kind == "live":
		c = Live.new()
		c.draw_seed_for_replay = func(): return "731043"
		c.start("single", 731042, 0, "balanced", c.Content.RouteMap.VERSION, "work", true)
		while c.departure_pending(): c.advance_departure(false)
		var first: Array = c.choices().filter(func(node): return str(node.kind) == "combat")
		if not check(not first.is_empty() and c.enter(int(first[0].id)), "current production entry reaches its first combat"): return
		c.sync_combat()
	else:
		c = SurfaceCases.make("multiply" if kind == "finish" else kind)
	if kind == "finish":
		c.model.s.enemies.resize(1)
		c.model.s.enemies[0].hp = 1
		c.model.s.encounter_total = 1
		c.model.s.deployed = 1
	if kind != "live":
		for i in range(c.model.s.enemies.size()): c.model.s.enemies[i].distance = 23 + i * 8
	await mount(c)
	host.save_enabled = false
	var b = host.campaign_hud.board
	b.speed_scale = speed
	b.reduced_feedback = reduced
	b.fast_forward = skip
	new_clock = b.get("contact_time") != null
	host.campaign_hud.select_budget(1)
	case_id = kind + ("_reduced" if reduced else "_skip" if skip else "_fast" if speed < 0.9 else "")
	trace.clear(); pictures.clear(); contact_frames = 0; held_time = -1.0
	var oracle = Model.new()
	oracle.s = c.model.s.duplicate(true)
	check(oracle.fire(), "resolver accepts the same public shot " + case_id)
	pictures.ready = root.get_texture().get_image()
	observing = true
	await tap("Fire")
	observing = false
	check(canonical(c.model.s) == canonical(oracle.s), "full model, history and RNG stay exact " + case_id)
	check(not is_instance_valid(b) or (b.damage_popups.is_empty() and not b.hit_stop_active), "readouts and hold clear or the completed combat view is removed " + case_id)
	check(not trace.is_empty(), "real native impact rendered " + case_id)
	if reduced or skip:
		check(trace.all(func(row): return not row.flash and row.shake == str(Vector2.ZERO) and not row.hold), "reduced or skipped feedback suppresses transient motion " + case_id)
	if new_clock and is_instance_valid(b): check(b.shake_strength == 0.0, "sync clears residual camera impulse " + case_id)
	for key in pictures: pictures[key].save_png(output.path_join(case_id + "_" + key + ".png"))
	runs.append({"case": case_id, "size": str(root.size), "frames": trace.duplicate(true)})

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/steam_impact_sync_20261124/"): quit(2); return
	var size_text := OS.get_environment("QA_IMPACT_SIZE")
	if size_text.is_empty(): size_text = "1920x1080"
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	root.content_scale_size = Vector2i.ZERO
	root.content_scale_factor = 1
	Input.emulate_mouse_from_touch = true
	RenderingServer.frame_post_draw.connect(observe)
	if OS.get_environment("QA_IMPACT_LIVE") == "1":
		await exercise("live")
	else:
		for kind in ["plain", "multiply", "finish", "power_shield", "arc"]: await exercise(kind)
		await exercise("multiply", false, 0.55)
		await exercise("multiply", true)
		await exercise("multiply", false, 1.0, true)
	RenderingServer.frame_post_draw.disconnect(observe)
	if is_instance_valid(host): host.free()
	FileAccess.open(output.path_join("results.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures, "new_clock": new_clock, "runs": runs}, "  "))
	print("STEAM IMPACT SYNC COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
