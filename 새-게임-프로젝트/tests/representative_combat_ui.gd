extends "res://tests/campaign_magazine_ui.gd"
## Same live scene and resolver, controlled animation fixtures, isolated user storage.
const Live = preload("res://redesign/live_campaign.gd")
var observing := false
var tag := ""
var frames: Array[Image] = []
var packets: Array = []
var traces: Array = []
var previous_frame := -1

func make_current(gun: String, controlled: bool = true):
	var c = Live.new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, 731042, 0, "balanced", c.Content.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(false)
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	check(not first.is_empty() and c.enter(int(first[0].id)), "current first combat " + gun)
	if not controlled:
		c.sync_combat()
		return c
	c.model.s.deck.clear()
	for i in range(14): c.model.s.deck.append("basic")
	c.model.s.magazine = c.model.s.deck.slice(0, c.model.capacity())
	c.model.s.magazine_loaded = c.model.s.magazine.duplicate()
	c.model.s.hand = []; c.model.s.discard = []
	c.model.s.draw = c.model.s.deck.slice(c.model.capacity())
	c.model._record("load", {"load_order":c.model.s.magazine.duplicate(),"whole_magazine":true})
	for enemy in c.model.s.enemies:
		enemy.hp = 500; enemy.max_hp = 500; enemy.distance = 30; enemy.speed = 1
	c.sync_combat()
	return c

func observe() -> void:
	if not observing or not is_instance_valid(host.campaign_hud): return
	var b = host.campaign_hud.board
	var frame := int(Time.get_ticks_msec() / 50)
	if frame == previous_frame: return
	previous_frame = frame
	frames.append(root.get_texture().get_image())
	traces.append({"tag":tag,"action":b.hero_action,"flash":b.flash,"pulse":b.pulse,"recoil":str(b._recoil()),"hitstop":b.hit_stop_active,"engine_time":Engine.time_scale,"death":b.damage_popups.any(func(e):return bool(e.kill))})
	check(is_equal_approx(Engine.time_scale,1.0), "local motion leaves engine clock alone " + tag)
	if b.launch_ready and not b.bullet.is_empty():
		if not packets.is_empty(): check(b.projectile_origin().is_equal_approx(packets[0]), "launched bullet does not follow recovering gun " + tag)
		else: packets.append(b.projectile_origin())

func static_frames(gun: String, suffix: String) -> void:
	var c = make_current(gun)
	await mount(c); host.save_enabled = false
	var b = host.campaign_hud.board
	b.set_process(false); b.reduced_feedback = false; b.fast_forward = false
	var original: String = c.model.serialized_state()
	for sample in [["ready",0.0],["kick",1.0],["recover",0.6],["return",0.12]]:
		b.hero_action = "aim" if sample[0] == "ready" else "fire"
		b.flash = sample[1]; b.shot_power = 0.0
		b._update_weapon_actor(); b.queue_redraw(); await settle()
		await capture(gun + "_" + suffix + "_" + sample[0])
	b.flash = 0.0; b.hero_action = "aim"
	var result := {"id":"basic","target":0,"damage":3,"hp":497,"math":{},"secondary":[]}
	b._set_damage_popups(result); b.contact_started = b.contact_time - 1.0
	b.float_target = 0; b.actor_hit_strength = 0.5; b.impact_power = 0.0
	for progress in [0.05,0.3,0.65,0.95]:
		b.pulse = progress; b.queue_redraw(); await settle()
		await capture(gun + "_" + suffix + "_hit_" + str(int(progress*100)))
	b.enemies[0].hp = 0; result.hp = 0
	b._set_damage_popups(result); b.contact_started = b.contact_time - 1.0
	for progress in [0.15,0.5,0.8]:
		b.pulse = progress; b.queue_redraw(); await settle()
		await capture(gun + "_" + suffix + "_death_" + str(int(progress*100)))
	check(original == c.model.serialized_state(), "pose and impact probes never edit simulation " + gun + suffix)
	b.sync(c.model.s)
	b.set_process(true)

func public_actions(gun: String, suffix: String, mode: String, natural: bool = false) -> void:
	var c = make_current(gun,not natural)
	await mount(c); host.save_enabled = false
	var feedback = host.campaign_hud.hud.feedback
	feedback.preferences.data.motion = mode
	feedback.preferences.data.effects_volume = 0.0; feedback.configure()
	host.campaign_hud.select_budget(1)
	var b = host.campaign_hud.board
	b.speed_scale = 0.55 if mode == "fast" else 1.0
	tag = gun + "_" + suffix + "_" + mode
	frames.clear(); packets.clear(); previous_frame = -1
	var oracle = Model.new(); oracle.s = c.model.s.duplicate(true)
	check(oracle.fire(), "legal public fire " + tag)
	observing = true; await tap("Fire"); observing = false
	check(canonical(c.model.s) == canonical(oracle.s), "full resolver/history/RNG unchanged " + tag)
	check(is_instance_valid(b) and b._recoil().is_zero_approx() and b.damage_popups.is_empty(), "shot settles and clears feedback " + tag)
	if mode == "normal":
		var frame_dir := output.path_join(tag)
		DirAccess.make_dir_recursive_absolute(frame_dir)
		for i in range(frames.size()): frames[i].save_png(frame_dir.path_join("%03d.png" % i))
	if mode == "instant": check(traces.filter(func(row): return row.tag == tag).all(func(row): return row.recoil == str(Vector2.ZERO) and not row.hitstop), "instant mode is stationary " + tag)
	# Reload the real Deadbolt only after its sealed round has fired.
	if gun == "single":
		for command in ["Cool","Reload"]:
			oracle.s = c.model.s.duplicate(true)
			var legal: bool = oracle.cool_magazine() if command == "Cool" else oracle.reload_magazine()
			check(legal, "legal service command " + tag + command)
			if legal:
				await tap(command)
				check(canonical(c.model.s) == canonical(oracle.s), "service resolver/history/RNG unchanged " + tag + command)
	var saved = Live.new()
	var save_path := output.path_join(tag + "_saved.json")
	check(c.save(save_path) == OK and saved.restore(save_path) and canonical(saved.model.s) == canonical(c.model.s), "campaign resumes with exact final combat " + tag)
	if natural:
		# Continue the same real opening after its legal cool/reload, rather than spawning a corpse.
		tag += "_followup"
		frames.clear(); packets.clear(); previous_frame = -1
		oracle.s = c.model.s.duplicate(true)
		check(oracle.fire(), "legal natural follow-up " + tag)
		observing = true; await tap("Fire"); observing = false
		check(canonical(c.model.s) == canonical(oracle.s), "natural follow-up preserves exact resolver " + tag)
		check(traces.any(func(row):return row.tag == tag and row.death), "actual natural follow-up presents a death " + tag)
		var frame_dir := output.path_join(tag)
		DirAccess.make_dir_recursive_absolute(frame_dir)
		for i in range(frames.size()): frames[i].save_png(frame_dir.path_join("%03d.png" % i))

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/representative_combat_20261124/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size = Vector2i.ZERO; root.content_scale_factor = 1.0
	Input.emulate_mouse_from_touch = true
	RenderingServer.frame_post_draw.connect(observe)
	if OS.get_environment("QA_MOTION_LIVE") == "1":
		root.size = Vector2i(1920,1080)
		await public_actions("single","natural_1920x1080","normal",true)
		RenderingServer.frame_post_draw.disconnect(observe)
		return finish()
	for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size = extent
		var suffix := "%dx%d" % [extent.x,extent.y]
		for gun in ["single","deadbolt"]:
			await static_frames(gun,suffix)
			if OS.get_environment("QA_MOTION_STAGE") != "before":
				for mode in ["normal","fast","instant"]: await public_actions(gun,suffix,mode)
	RenderingServer.frame_post_draw.disconnect(observe)
	finish()

func finish() -> void:
	FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"trace":traces},"  "))
	print("REPRESENTATIVE COMBAT COMPLETE checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
