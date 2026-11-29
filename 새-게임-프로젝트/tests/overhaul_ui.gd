extends "res://tests/supply_live_ui.gd"
## Ammo/part overhaul on screen (2026-11-10): the gate with 구동 강화 / 탄종 숙련 / 보조 숙련
## options, and the shop's 구동 정비 button (the hidden compressor slot), both in v2 runs built
## from earned 2026-11-06 states.
const GrowthV2 = preload("res://redesign/growth_structure.gd")

func find(id: String) -> Control:
	for name in ["GateScreen", "WorkspaceOverlay"]:
		var scene: Node = host.find_child(name, true, false)
		if scene != null and id != name:
			var inside: Node = scene.find_child(id, true, false)
			if inside != null: return inside as Control
	return host.find_child(id, true, false) as Control

func earned(file: String):
	var c = Campaign.new()
	check(c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_BUILD_DIR").path_join(file)))), "earned state restores " + file)
	c.model.s.growth_structure_version = GrowthV2.VERSION
	return c

func check_boss_reward() -> void:
	var run := Campaign.new()
	run.start("single", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "work", true)
	run.model.s.erase("parts_version")  # the growth v2 first-boss reward (before 파츠 등급 v3)
	run.s.erase("opening_parts_version")
	run.s.erase("gate_part_bought")
	run.s.phase = "reward"; run.s.floor = 8; run.s.node = 802
	run.s.clears = 4; run.s.opening_reward_step = 2; run.s.resolved = false
	run.model.s.phase = "reward"
	run.model.s.deck = ["pierce", "pierce_p2", "charge"] + run.model.s.deck
	await mount(run)
	host.save_enabled = false
	var candidates := run.part_rewards()
	if not check(candidates.size() == 4 and candidates[1] == "opening", "three rare drives and a visible deck-matched part"): return
	for id in candidates:
		check(find("city_reward_" + id) != null, "part is a selectable reward " + id)
	var card := find("city_reward_opening")
	if not check(card != null and card.get_parent().get_parent().get_global_rect().grow(1).encloses(card.get_global_rect()), "deck-fit part is inside the initial card viewport"): return
	# 파츠 등급 v3 (2026-11-19): the grade name follows the run (고급 before v3, 희귀 for 선두 격발기 on v3).
	check(card.get_node("Meta").text.begins_with(preload("res://redesign/content.gd").part_grade_name("opening", run.model.s)), "deck-fit reward shows its acquisition grade")
	await tap("city_reward_opening")
	var reward := find("RewardScreen")
	if reward != null:
		var status := reward.get_node("%Status") as Label
		check(status.text.contains("장착"), "boss reward shows equipping result")
	await capture("first_boss_fit_reward_%dx%d" % [root.size.x, root.size.y])
	await tap("Confirm")
	check(run.s.phase == "gate" and run.equipped_parts() == ["opening"], "claiming the fit part proceeds to the gate and fills a slot")

func check_mid_reward() -> void:
	var run := Campaign.new()
	run.start("single", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "work", true)
	var room: Dictionary = run.current_nodes().filter(func(n): return n.floor == 3 and n.kind == "combat")[0]
	run.s.phase = "reward"; run.s.node = room.id; run.s.floor = room.floor
	run.s.clears = 2; run.s.opening_reward_step = 2; run.s.resolved = false
	run.model.s.phase = "reward"
	run.model.s.deck = ["pierce", "pierce_p2", "charge"] + run.model.s.deck
	await mount(run)
	host.save_enabled = false
	var card := find("city_reward_lens")
	if not check(card != null, "mid-sector reward exposes the common card"): return
	check(card.get_index() == 0 and card.get_node("Meta").text.begins_with("일반"), "the common is the first visible card")
	await tap("city_reward_lens")
	await capture("opening_part_reward_%dx%d" % [root.size.x, root.size.y])
	await tap("Confirm")
	check(run.s.phase == "map" and run.equipped_parts() == ["lens"], "the player can claim the first part with touch")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR"); Input.emulate_mouse_from_touch = true
	if FileAccess.file_exists(Campaign.SAVE): DirAccess.remove_absolute(Campaign.SAVE)
	for extent in [Vector2i(1280, 800), Vector2i(844, 390)]:
		root.size = extent
		var suffix := "%dx%d" % [extent.x, extent.y]
		# Gate: new options are real buttons on screen.
		var gate = earned("gate_burst_17_r2.json")
		gate.model.s.engine.levels = {"volley_drive": 6}
		await mount(gate)
		for id in ["drive", "mastery", "mastery_support"]:
			var option := find("Option_" + id)
			# The option row scrolls sideways on short screens (up to 8 options in v2).
			var scroller: Node = option.get_parent() if option != null else null
			while scroller != null and not scroller is ScrollContainer: scroller = scroller.get_parent()
			if scroller != null: scroller.ensure_control_visible(option); await settle()
			check(option != null and option.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(option.get_global_rect()), "gate shows %s on screen %s" % [id, suffix])
		await tap("Option_drive")
		await capture("gate_drive_" + suffix)
		await tap("Apply")
		check(int(gate.model.s.engine.levels.volley_drive) == 10 and int(saved().model.s.engine.levels.volley_drive) == 10, "구동 강화 from the gate screen: 6 → 10, saved")
		# Shop: an equipped rare drive opens the maintenance action.
		var shop = earned("shop_burst_17_r5_n40401.json")
		shop.model.s.engine.levels = {"volley_drive": 8}
		shop.s.credits = 80
		await mount(shop)
		var wide: bool = extent.x >= 1000
		var tune := find("Charge") as Button
		if wide:
			check(tune != null and tune.is_visible_in_tree() and tune.text.contains("연쇄 구동") and tune.text.contains("Lv8→10") and tune.text.contains("36Cr") and not tune.disabled, "shop names the equipped rare drive and upgrade price " + suffix)
			await capture("shop_drive_" + suffix)
			await tap("Charge")
		else:
			# Short screens: the six-key row would overflow, so 구동 정비 sits in the shop menu.
			check(tune == null or not tune.is_visible_in_tree(), "short screen keeps the action row to five keys")
			await tap("Tools")
			var item := find("shop_drive_tune") as Button
			check(item != null and item.text.contains("36Cr") and not item.disabled, "shop menu offers 구동 정비 Lv8→10 · 36Cr " + suffix)
			await capture("shop_drive_" + suffix)
			await tap("shop_drive_tune")
		check(int(shop.model.s.engine.levels.volley_drive) == 10 and int(shop.s.credits) == 44 and int(saved().model.s.engine.levels.volley_drive) == 10, "구동 정비 spends 36Cr, +2 levels, saved " + suffix)
		if wide: check(find("Charge").text.contains("Lv10→12") and find("Charge").text.contains("42Cr") and not find("Charge").disabled, "next step priced (44Cr left, 42Cr needed)")
		else: check(find("WorkspaceOverlay") == null, "the menu closes after tuning")
	for extent in [Vector2i(1008, 454), Vector2i(844, 390)]:
		root.size = extent
		await check_boss_reward()
		await check_mid_reward()
	print("OVERHAUL UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
