extends "res://tests/campaign_magazine_ui.gd"
## Current production entry, controlled high-HP art fixture, public Fire/Cool/Reload inputs.
const Live = preload("res://redesign/live_campaign.gd")
const Content = preload("res://redesign/content.gd")
const Actor = preload("res://redesign/weapon_actor.gd")
var observing := false
var label := ""
var observed: Dictionary = {}
var pictures: Dictionary = {}
var runs: Array = []

func observe() -> void:
	if not observing or not is_instance_valid(host.campaign_hud): return
	var b = host.campaign_hud.board
	var a = b.weapon_viewport.get_node("Actor")
	var key: String = a.pose_id + "_%d" % roundi(a.reload_amount * 4)
	if observed.has(key): return
	var frame: Dictionary = Actor.frame_for(a.outfit_id, a.gun_id, a._art_action())
	var grip: Vector2 = Actor.FOOT + (frame.grip - frame.foot) * float(frame.scale)
	var rear_error := grip.distance_to(a.registered_transform() * Actor.WEAPONS[a.gun_id].grip)
	check(a.outfit_id == b.display_state.outfit, "pose keeps the selected outfit " + label + key)
	check(a.outfit_grid_region().has_area(), "pose uses the approved G body grid " + label + key)
	if a.pose_id in ["idle", "reload_open", "reload_seat", "cooling"]:
		check(rear_error < 0.01, "lowered and servicing grip stays on the wrist " + label + key)
	var expected: Vector2 = a.registered_muzzle(b.player_feet(), b.character_scale()) + b._recoil()
	check(expected.distance_to(b.player_muzzle()) < 0.1, "visible barrel and launch origin share the same transform " + label + key)
	observed[key] = {"pose": a.pose_id, "opening": a.reload_amount, "rear_error": rear_error, "muzzle": str(expected), "body": a.body_texture().resource_path}
	var image := root.get_texture().get_image()
	var foot: Vector2 = b.get_global_transform_with_canvas() * b.player_feet()
	var area := Rect2i(Vector2i(maxi(0, int(foot.x) - 180), maxi(0, int(foot.y) - 290)), Vector2i(540, 320)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	pictures[key] = image.get_region(area)
	if a.pose_id in ["cooling", "reload_open"] and a.gun_id in ["single", "deadbolt"]:
		pictures[key + "_full"] = image

func command(c, id: String) -> bool:
	var oracle = Model.new()
	oracle.s = c.model.s.duplicate(true)
	var ok: bool = oracle.fire() if id == "Fire" else oracle.cool_magazine() if id == "Cool" else oracle.reload_magazine()
	if not check(ok, "legal model command " + label + id): return false
	await tap(id)
	check(canonical(c.model.s) == canonical(oracle.s), "complete model, history and RNG match after " + label + id)
	return true

func exercise(gun: String, outfit: String) -> void:
	var c = Live.new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, 731042, 0, "balanced", c.Content.RouteMap.VERSION, outfit, true)
	while c.departure_pending(): c.advance_departure(false)
	var first: Array = c.choices().filter(func(node): return str(node.kind) == "combat")
	if not check(not first.is_empty() and c.enter(int(first[0].id)), "production campaign opens the first combat"): return
	# An animation fixture, not an earned build/balance run: keep enemies alive and away while
	# exercising all servicing actions, including firing Deadbolt's real seal to unlock reload.
	c.model.s.deck.clear()
	for i in range(14): c.model.s.deck.append("basic")
	c.model.s.magazine = c.model.s.deck.slice(0, c.model.capacity())
	c.model.s.magazine_loaded = c.model.s.magazine.duplicate()
	c.model.s.draw = c.model.s.deck.slice(c.model.capacity())
	c.model.s.hand = []; c.model.s.discard = []
	c.model._record("load", {"load_order": c.model.s.magazine.duplicate(), "whole_magazine": true})
	for enemy in c.model.s.enemies:
		enemy.hp = 500; enemy.max_hp = 500; enemy.distance = 50; enemy.speed = 1
	c.sync_combat()
	await mount(c)
	host.save_enabled = false
	host.campaign_hud.hud.feedback.preferences.data.effects_volume = 0.0
	host.campaign_hud.hud.feedback.configure()
	var b = host.campaign_hud.board
	b.speed_scale = 1.0 if root.size.x == 1920 else 0.55
	host.campaign_hud.select_budget(1)
	label = gun + "_" + outfit
	observed.clear(); pictures.clear()
	observing = true
	await settle()
	await command(c, "Fire")
	await command(c, "Cool")
	var reloaded := false
	for i in range(10):
		var trial = Model.new(); trial.s = c.model.s.duplicate(true)
		if trial.reload_magazine():
			reloaded = await command(c, "Reload")
			break
		if c.model.s.heat > 0: await command(c, "Cool")
		host.campaign_hud.select_budget(1)
		if not await command(c, "Fire"): break
	observing = false
	check(reloaded, "real seal/weapon rules allow a completed reload " + label)
	for pose in ["aim", "recoil", "cooling", "reload_open", "reload_seat"]:
		check(observed.values().any(func(row): return row.pose == pose), "actual rendered pose " + label + pose)
	check(b.hero_action == "aim" and is_zero_approx(b.flash) and b.reload_tick == 0, "servicing returns to a settled aiming state " + label)
	var path := output.path_join(label + "_after.json")
	check(c.save(path) == OK, "save after the visual action sequence " + label)
	var restored = Live.new()
	check(restored.restore(path) and canonical(restored.model.s) == canonical(c.model.s), "resume retains the full combat state " + label)
	for key in pictures: pictures[key].save_png(output.path_join(label + "_" + key + ".png"))
	runs.append({"gun": gun, "outfit": outfit, "poses": observed.duplicate(true)})

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/weapon_pose_continuity_20261124/"): quit(2); return
	var size_text := OS.get_environment("QA_POSE_SIZE")
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	root.content_scale_size = Vector2i.ZERO; root.content_scale_factor = 1
	Input.emulate_mouse_from_touch = true
	RenderingServer.frame_post_draw.connect(observe)
	for gun in Content.GUNS: await exercise(gun, "carrier")
	for gun in ["single", "amplifier"]: await exercise(gun, "work")
	RenderingServer.frame_post_draw.disconnect(observe)
	if is_instance_valid(host): host.free()
	FileAccess.open(output.path_join("results.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures, "runs": runs}, "  "))
	print("WEAPON POSE LIVE COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
