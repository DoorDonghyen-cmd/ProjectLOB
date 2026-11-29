extends "res://tests/campaign_magazine_ui.gd"
## Regional rosters and public inspection/fire, with unchanged real model/RNG.
const RegionalCases = preload("res://tests/faction_combat_cases.gd")
const Live = preload("res://redesign/live_campaign.gd")
var records: Array = []
var revised := false

func region_pixels(image: Image, isolated: Image, area: Rect2i, blocked: Array) -> Dictionary:
	var tested := 0
	var visible := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			if blocked.any(func(rect): return rect.has_point(Vector2(x, y))): continue
			var expected := isolated.get_pixel(x, y)
			if expected.a < 0.995: continue
			tested += 1
			var pixel := image.get_pixel(x, y)
			if Vector3(pixel.r - expected.r, pixel.g - expected.g, pixel.b - expected.b).length() < 0.04: visible += 1
	return {"pixels": tested, "visible": visible, "ratio": float(visible) / maxi(1, tested)}

func verify_patrol_depth(b, label: String) -> Dictionary:
	var chosen := -1
	var common := Rect2()
	var best_area := 0.0
	for i in b.patrol_sprites:
		for j in b.creature_sprites:
			var overlap: Rect2 = body_rect(b, i).intersection(body_rect(b, j))
			if overlap.get_area() > best_area:
				best_area = overlap.get_area(); chosen = i; common = overlap
	if not check(chosen >= 0, "machine/boss overlap exists for actual pixel test " + label): return {}
	await move_mouse(b, chosen)
	var sprite: Sprite2D = b.patrol_sprites[chosen]
	check(sprite.z_index == b.actor_layer(chosen), "machine uses the same actual CanvasItem depth as the boss " + label)
	var full := root.get_texture().get_image()
	var old_z := sprite.z_index
	RenderingServer.frame_pre_draw.connect(func(): sprite.z_index = 0, CONNECT_ONE_SHOT)
	await RenderingServer.frame_post_draw
	var wrong := root.get_texture().get_image()
	sprite.z_index = old_z
	# A separate native viewport supplies the opaque source mask; hiding live
	# nodes can be undone by a pending parent redraw and is not a reliable mask.
	var isolation := SubViewport.new()
	isolation.size = root.size; isolation.transparent_bg = true
	isolation.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(isolation)
	var copy: Sprite2D = sprite.duplicate()
	copy.transform = root.get_final_transform() * sprite.get_global_transform_with_canvas(); copy.z_index = 0
	var parent = sprite.get_parent()
	while parent is CanvasItem:
		copy.modulate *= parent.modulate
		parent = parent.get_parent()
	isolation.add_child(copy)
	for i in range(3): await process_frame
	await RenderingServer.frame_post_draw
	var isolated := isolation.get_texture().get_image()
	var transform: Transform2D = root.get_final_transform() * b.get_global_transform_with_canvas() * b.finish_camera()
	var area := Rect2i(transform * common).intersection(Rect2i(Vector2i.ZERO, full.get_size()))
	var blocked: Array = []
	for i in b._alive_indices(): blocked.append(root.get_final_transform() * b.get_global_transform_with_canvas() * b.enemy_plaque(i).grow(2))
	var actual := region_pixels(full, isolated, area, blocked)
	var regression := region_pixels(wrong, isolated, area, blocked)
	check(actual.pixels >= 10 and actual.ratio > 0.95, "focused machine pixels remain visible across the boss overlap " + label)
	check(regression.visible < actual.visible - 5, "pixel test detects the old behind-boss depth " + label)
	full.save_png(output.path_join(label + "_depth_correct.png"))
	wrong.save_png(output.path_join(label + "_depth_wrong.png"))
	isolation.free()
	var identity := sprite.get_instance_id()
	var hp: int = b.enemies[chosen].hp
	b.enemies[chosen].hp = 0; b.queue_redraw(); await settle()
	check(not sprite.visible, "dead machine does not leave a stale actor node " + label)
	b.enemies[chosen].hp = hp; b.queue_redraw(); await settle()
	check(sprite.visible and sprite.get_instance_id() == identity, "actor node is reused on the next draw " + label)
	return {"focus": chosen, "actual": actual, "wrong_depth": regression}

func body_rect(b, index: int) -> Rect2:
	return b.concept_rect(index) if b.has_method("concept_rect") else b.enemy_body_rect(index)

func move_mouse(b, index: int) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = b.get_global_transform_with_canvas() * b.enemy_plaque(index).get_center()
	root.push_input(motion, true)
	await settle()

func inspect(c, label: String, actions: bool = false) -> void:
	await mount(c)
	host.save_enabled = false
	var b = host.campaign_hud.board
	var away := InputEventMouseMotion.new(); away.position = Vector2(2, root.size.y - 2)
	root.push_input(away, true)
	await settle()
	b.set_process(false)
	b.actor_clock = 0.0
	b.queue_redraw()
	await settle()
	revised = b.line_readout.has_method("body_bounds")
	var exact: Dictionary = c.model.s.duplicate(true)
	var feet: Dictionary = {}
	var pairs: Array = []
	var bounds := Rect2(Vector2.ZERO, b.size)
	for i in b._alive_indices():
		feet[i] = b.enemy_feet(i)
		check(bounds.encloses(b.enemy_plaque(i)), "HP card remains inside battlefield " + label)
		check(b._enemy_at(b.enemy_plaque(i).get_center()) == i, "HP points to its own existing target " + label)
		for j in b._alive_indices():
			if j <= i: continue
			check(not b.enemy_plaque(i).intersects(b.enemy_plaque(j)), "HP cards remain separate " + label)
			var common: Rect2 = body_rect(b, i).intersection(body_rect(b, j))
			if common.size.x > 0 and common.size.y > 0: pairs.append([i, j])
	var badges: Dictionary = b.line_readout.badge_numbers().duplicate(true)
	if revised:
		check(badges == b.line_readout.badge_numbers(), "repeated queries keep the same crowd numbers " + label)
		if c.model.s.gun == "scatter":
			check(b.line_readout.readout_focus() == -1, "random fire does not advertise a certain target " + label)
			var old_target: int = b.target
			b.target = b._alive_indices()[0]
			check(b.line_readout.readout_focus() == -1, "random forecast also overrides a nearest-body hint " + label)
			b.target = old_target
		if label == "isolated": check(badges.is_empty(), "an isolated body needs no crowd marker")
		if label == "wreckage":
			check(not badges.is_empty(), "wreckage/body overlap keeps living enemies identifiable")
			for i in badges: check(int(b.enemies[i].hp) > 0, "wreckage never receives a living HP badge")
	var focus := -1
	if not pairs.is_empty(): focus = int(pairs.back()[1])
	await capture(label + "_ready")
	var details: Dictionary = {"case": label, "script": b.get_script().resource_path, "pairs": pairs, "badges": badges, "row_layout": b.line_readout.row_layout, "focus": focus}
	if focus >= 0:
		await move_mouse(b, focus)
		check(b.hovered == focus, "native pointer identifies the inspected HP card " + label)
		check(b.actor_layer(focus) >= b.actor_layer(b.target), "inspected silhouette is visible in front " + label)
		for i in feet: check(b.enemy_feet(i) == feet[i], "inspection never moves a physical anchor " + label)
		if revised:
			check(b.line_readout.readout_focus() == focus, "number/body focus agrees " + label)
			var link: PackedVector2Array = b.line_readout.focus_connector()
			if b.line_readout.row_layout and badges.has(focus):
				var room: bool = b.line_readout.body_bounds(focus).position.y - 3 > b.enemy_plaque(focus).end.y + 4
				check(link.size() == 2 if room else link.is_empty(), "one focused row card connects when there is clear space " + label)
			details.focus_link = str(link)
		await capture(label + "_hover")
		await tap("enemy_info_%d" % focus)
		check(host.campaign_hud.node("Detail").visible, "native HP input opens the original enemy details " + label)
		await tap("CloseDetail")
	if label == "region_5_boss" and b.get("patrol_sprites") != null:
		details.depth_pixels = await verify_patrol_depth(b, label)
	check(canonical(c.model.s) == canonical(exact), "inspection preserves complete model/history/RNG " + label)
	if actions:
		b.set_process(true)
		b.speed_scale = 0.55
		host.campaign_hud.select_budget(1)
		var oracle = Model.new(); oracle.s = c.model.s.duplicate(true)
		if check(oracle.fire(), "real current shot is legal " + label):
			await tap("Fire")
			check(canonical(c.model.s) == canonical(oracle.s), "focus/overlap leaves real fire and RNG exact " + label)
			await capture(label + "_after_fire")
	var path := output.path_join(label + "_after.json")
	if label == "earned_final":
		check(c.save(path) == OK, "earned campaign inspection/action state saves " + label)
		var restored = Live.new()
		check(restored.restore(path) and canonical(restored.model.s) == canonical(c.model.s), "earned campaign resumes exact combat " + label)
	else:
		check(c.model.save_run(path) == OK, "regional combat state saves " + label)
		var restored = Model.new()
		check(restored.restore_run(path) and canonical(restored.s) == canonical(c.model.s), "regional model resumes exact combat " + label)
	records.append(details)

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/actor_overlap_20261124/"): quit(2); return
	var size_text := OS.get_environment("QA_OVERLAP_SIZE")
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	root.content_scale_size = Vector2i.ZERO; root.content_scale_factor = 1
	Input.emulate_mouse_from_touch = true
	for region in range(6):
		var c = RegionalCases.make(region, 1, "boss", "single", 17)
		if check(c != null, "current regional boss is generated"):
			await inspect(c, "region_%d_boss" % region, OS.get_environment("QA_OVERLAP_STAGE") == "after" and region in [1, 3, 4, 5])
	if OS.get_environment("QA_OVERLAP_STAGE") == "after":
		await inspect(RegionalCases.make(5, 1, "boss", "scatter", 17), "random_boss", true)
		var single = RegionalCases.make(0)
		single.model.s.enemies.resize(1); single.model.s.reinforcements = []
		single.model.s.encounter_total = 1; single.model.s.deployed = 1
		await inspect(single, "isolated")
		var wreck = null
		var mold := -1
		for seed_value in range(1, 31):
			var candidate = RegionalCases.make(1, 1, "normal", "single", seed_value)
			mold = candidate.model.s.enemies.find_custom(func(enemy): return str(enemy.get("species", "")) == "mold_worker")
			if mold >= 0: wreck = candidate; break
		if check(wreck != null, "current foundry roster supplies the wreckage species"):
			RegionalCases.load_deck(wreck.model, Array(["basic", "basic", "basic", "basic", "basic", "basic", "basic", "basic", "basic", "basic", "basic", "basic", "basic", "basic"]), 17)
			wreck.model.s.enemies[mold].hp = 0; wreck.model.s.enemies[mold].wreckage = 2
			for i in range(wreck.model.s.enemies.size()): wreck.model.s.enemies[i].distance = 20 + (0 if i == mold else 1)
			await inspect(wreck, "wreckage", true)
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/ammo_growth_final_command_20261123/cases.json")))
	var earned = Live.new()
	var item: Dictionary = index.cases.filter(func(row): return row.gun == "single")[0]
	if check(earned.restore(item.source), "actual earned final-entry inventory restores"):
		await inspect(earned, "earned_final", OS.get_environment("QA_OVERLAP_STAGE") == "after")
	if is_instance_valid(host): host.free()
	FileAccess.open(output.path_join("results.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures, "revised": revised, "cases": records}, "  "))
	print("ACTOR OVERLAP UI COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
