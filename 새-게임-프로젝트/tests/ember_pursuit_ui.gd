extends "res://tests/build_engine_ui.gd"

const Ember = preload("res://redesign/conditional_parts.gd")
const Ammo = preload("res://redesign/content.gd")
const Ranged = preload("res://redesign/ranged.gd")

func check_spike_single_shot() -> void:
	root.size = Vector2i(1008, 454)
	var campaign := Campaign.new()
	campaign.start("amplifier", 17, 0, "balanced", 4, "carrier", true)
	if not check(campaign.advance_departure(true) and campaign.enter(int(campaign.choices()[0].id)), "Spike enters the campaign HUD"): return
	campaign.model.s.enemies[0].hp = 1
	await mount(campaign)
	host.save_enabled = false
	var hud = host.campaign_hud
	var previous: int = campaign.model.s.shots
	check(hud.node("FireName").text == "1발 사격" and hud.last_prediction.shots.size() == 1, "Spike shows one shot even with a kill")
	check(not hud.node("BudgetRow").visible and hud.maximum_budget() == 1, "Spike hides the salvo control")
	await tap("Fire")
	check(int(campaign.model.s.shots) == previous + 1, "the live Fire button spends one cartridge")

func check_alternating_armor() -> void:
	root.size = Vector2i(844, 390)
	var campaign := Campaign.new()
	campaign.start("single", 60, 0, "balanced", 4, "work", true)
	campaign.advance_departure(true)
	var rooms := campaign.current_nodes().filter(func(node): return int(node.id) == 401)
	if not check(rooms.size() == 1, "generated route contains the alternating shield"): return
	campaign.s.floor = 4
	campaign.s.node = 401
	campaign._begin_combat(rooms[0])
	var enemy: Dictionary = campaign.model.s.enemies[0]
	check(int(enemy.distance) == 24 and int(enemy.speed) == 2 and int(enemy.def) == 6,
		"live approach gives the shield six more meters with the same speed and armor")
	await mount(campaign)
	host.save_enabled = false
	host.preferences.data.motion = "instant"
	var hud = host.campaign_hud
	check(hud.node("Cool").disabled and hud.node("CoolCost").text.is_empty(), "cold gun cannot cool to open the shield")
	for unused in range(2):
		hud.select_budget(1, false)
		await tap("Fire")
		var until := Time.get_ticks_msec() + 6000
		while hud.busy and Time.get_ticks_msec() < until: await process_frame
	hud.refresh()
	await settle()
	var text: Label = hud.node("CoolCost")
	check(text.text == "장갑 개방" and hud.node("Cool").accessibility_name.contains(text.text), "safe cooling names the opening")
	check(text.get_theme_font("font").get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text.get_theme_font_size("font_size")).x <= text.size.x,
		"the cooling forecast fits at 844x390")
	await tap("Cool")
	var until := Time.get_ticks_msec() + 6000
	while hud.busy and Time.get_ticks_msec() < until: await process_frame
	check(not campaign.model.s.enemies[0].stance_closed and int(campaign.model.s.enemies[0].def) == 0,
		"touching Cool opens the real armor as predicted")

func check_foundry_swap() -> void:
	root.size = Vector2i(1008, 454)
	var campaign := Campaign.new()
	campaign.start("single", 17, 0, "balanced", 4, "carrier", true)
	campaign.s.region = 1
	campaign.advance_departure(true)
	var bosses := campaign.current_nodes().filter(func(place): return place.kind == "boss")
	if not check(not bosses.is_empty(), "find the region-two boss"): return
	campaign.s.floor = int(bosses[0].floor) - 1
	campaign._begin_combat(bosses[0])
	campaign.s.node = int(bosses[0].id)
	campaign.s.floor = int(bosses[0].floor)
	campaign.s.parts = ["opening"]
	campaign.s.equipped_parts = ["opening"]
	campaign._sync_equipped_parts()
	await mount(campaign)
	host.save_enabled = false
	var hud = host.campaign_hud
	var note: Label = hud.combo_label
	check(hud.opens_foundry_armor_after_swap(), "two-action swap ends in the real boss opening")
	check(note.text == "탄창 교체 후 주조 감독 장갑 개방", "HUD names the opening before changing magazines")
	await capture("foundry_swap_1008x454")
	var state: Dictionary = campaign.model.s
	state.enemies[0].windup = 1
	hud.refresh()
	check(not hud.opens_foundry_armor_after_swap(), "no promise if the armor re-closes before the swap finishes")
	state.enemies[0].windup = 0
	state.enemies[0].distance = 3
	hud.refresh()
	check(not hud.opens_foundry_armor_after_swap() and not note.text.contains("장갑 개방"), "contact danger takes priority")
	state.enemies[0].distance = 26
	state.projectiles = [{"uid":1,"source":3,"kind":"pressure","name":"압력탄","hp":1,"max_hp":1,"def":0,"speed":Ranged.PROJECTILE_SPEED,"distance":14,"burn":0}]
	hud.refresh()
	# 전투 표기는 '압력탄' 대신 '발사체' (사용자 지시 2026-11-19, docs/direction/enemy-projectile-art.md).
	check(hud.node("ReloadCost").text == "발사체 임박" and not hud.opens_foundry_armor_after_swap(),
		"shell arriving right after the swap takes priority over the boss opening")
	state.projectiles.clear()
	hud.refresh()
	await tap("Reload")
	var reload_limit := Time.get_ticks_msec() + 8000
	while hud.busy and Time.get_ticks_msec() < reload_limit:
		await process_frame
	if not check(not hud.busy, "swap animation completes before choosing the next shot"): return
	state = campaign.model.s
	check(int(state.enemies[0].def) == 0 and bool(state.enemies[0].recovering), "real swap leaves the boss exposed")
	# Pick a direct shot and move the escort behind the opened boss.
	state.magazine = ["pierce_p2", "basic_p2"]
	state.deck = state.hand + state.draw + state.discard + state.magazine
	state.projectiles.clear()
	state.enemies[0].distance = 20
	for enemy in state.enemies.slice(1): enemy.distance = 28
	hud.select_budget(1, false)
	check(note.text == "주조 감독 개방 · 첫 발 ×2", "a selected shot to the open boss shows the opening multiplier")
	await capture("foundry_opening_hit_1008x454")
	state.enemies[1].distance = 14
	hud.refresh()
	check(note.text == "장갑 개방 · 보스 타격 없음", "when the escort takes the shot the HUD does not promise a boss hit")
	state.projectiles = [{"uid":1,"source":0,"kind":"pressure","name":"압력탄","hp":1,"max_hp":1,"def":0,"speed":Ranged.PROJECTILE_SPEED,"distance":Ranged.PROJECTILE_SPEED,"burn":0}]
	state.magazine[0] = "charge"
	hud.refresh()
	check(hud.last_prediction.get("loss_reason") == "projectile" and hud.node("Fire").accessibility_name.contains("발사체 피격"), "a losing shot names the incoming pressure round")
	check(not note.text.contains("장갑 개방"), "no exposure hint competes with a lethal pressure round")
	await capture("foundry_pressure_danger_1008x454")
	state.magazine[0] = "pierce_p2"
	hud.refresh()
	check(hud.last_prediction.get("phase") == "ready" and not hud.node("Fire").accessibility_name.contains("발사체 피격"), "a shot that intercepts the hazard clears the lethal warning")
	check(hud.node("FireCost").text.begins_with("요격"), "safe deterministic shot names the interception before firing")
	state.enemies[0].distance = 11
	state.enemies[1].distance = 28
	state.projectiles[0].distance = 12
	state.heat = 2
	hud.refresh()
	check(campaign.model.target_index() == 0 and hud.node("CoolCost").text == "요격 준비",
		"cooling prepares a safe interception when the shell is about to pass the boss")
	await capture("foundry_intercept_preparation_1008x454")
	await tap("Cool")
	var cooling_limit := Time.get_ticks_msec() + 8000
	while hud.busy and Time.get_ticks_msec() < cooling_limit: await process_frame
	check(Ranged.is_projectile(campaign.model.target_index()) and hud.node("FireCost").text.begins_with("요격"),
		"the real cooling command brings the shell into the path of the saved cartridge")
	await capture("foundry_intercept_1008x454")

func check_igniter_hud() -> void:
	root.size = Vector2i(844, 390)
	var campaign := Campaign.new()
	campaign.start("heavy", 23, 0, "balanced", 4, "carrier", true)
	if not check(campaign.advance_departure(true) and campaign.enter(int(campaign.choices()[0].id)), "igniter build enters real combat"): return
	campaign.s.parts = ["coil", "igniter"]
	campaign.s.equipped_parts = campaign.s.parts.duplicate()
	campaign._sync_equipped_parts()
	var state: Dictionary = campaign.model.s
	state.magazine = ["bore", "basic_p2"]
	state.deck = state.hand + state.draw + state.discard + state.magazine
	state.enemies[0].hp = 80
	state.enemies[0].max_hp = 80
	await mount(campaign)
	host.save_enabled = false
	var hud = host.campaign_hud
	hud.select_budget(1, false)
	check(not hud.combo_label.text.contains("점화 약실"), "the round that starts the fire does not trigger igniter")
	hud.select_budget(2, false)
	var label: Label = hud.combo_label
	check(label.text == "2번째 발 · 점화 약실 피해 +2", "adding the follow-up shows igniter on the second round")
	await settle()
	check(label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x, "the igniter hint fits at 844x390")
	await capture("igniter_followup_844x390")
	state.magazine.reverse()
	hud.refresh()
	check(not label.text.contains("점화 약실"), "the reverse shot order has no igniter preview")

func check_mixed_hud() -> void:
	root.size = Vector2i(1008, 454)
	var campaign := Campaign.new()
	campaign.start("single", 17, 0, "balanced", 4, "carrier", true)
	if not check(campaign.advance_departure(true) and campaign.enter(int(campaign.choices()[0].id)), "mixed build enters the campaign HUD"): return
	campaign.s.parts = [Ember.PART, Ember.CONTROL, Ember.HEAT]
	campaign.s.equipped_parts = campaign.s.parts.duplicate()
	campaign._sync_equipped_parts()
	var state: Dictionary = campaign.model.s
	state.magazine = ["pierce", "basic_p2"]
	state.deck = state.hand + state.draw + state.discard + state.magazine
	state.heat = Ammo.hot_threshold(state)
	state.enemies[0].hp = 64
	state.enemies[0].max_hp = 64
	state.enemies[0].burn = 3
	state.enemies[0].slow_left = 2
	state.enemies[0].slow_used = true
	await mount(campaign)
	host.save_enabled = false
	var hud = host.campaign_hud
	hud.select_budget(1, false)
	await settle()
	var labels := "잔불 ×2 · 경직 ×2 · 고열 ×1.5"
	var combo: Label = hud.combo_label
	check(combo.text == "1번째 발 · " + labels and combo.get_theme_font("font").get_string_size(combo.text, HORIZONTAL_ALIGNMENT_LEFT, -1, combo.get_theme_font_size("font_size")).x <= combo.size.x, "all three sources fit in the mobile HUD")
	await capture("mixed_forecast_1008x454")
	hud.board.speed_scale = 1.0
	await press(hud.node("Fire"))
	var until := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < until and is_instance_valid(hud):
		await process_frame
		if hud.board.damage_popups.any(func(entry): return str(entry.get("label", "")).contains(labels)):
			check(true, "actual hit displays all three sources")
			await capture("mixed_impact_1008x454")
			return
	check(false, "actual hit displays all three sources")

func check_fire_combo_hud(extent: Vector2i) -> void:
	root.size = extent
	var campaign := Campaign.new()
	campaign.start("single", 17, 0, "balanced", 4, "carrier", true)
	if not check(campaign.advance_departure(true) and campaign.enter(int(campaign.choices()[0].id)), "fire combo enters the campaign HUD"): return
	campaign.s.parts = ["tag_fire_add"]
	campaign.s.equipped_parts = campaign.s.parts.duplicate()
	campaign._sync_equipped_parts()
	var state: Dictionary = campaign.model.s
	state.magazine = ["bore", "detonate", "basic_p2"]
	state.deck = state.hand + state.draw + state.discard + state.magazine
	state.enemies[0].hp = 80
	state.enemies[0].max_hp = 80
	await mount(campaign)
	host.save_enabled = false
	var hud = host.campaign_hud
	hud.select_budget(1, false)
	await settle()
	var first = hud.node("Face0").get_node("Tags")
	var second = hud.node("Face1").get_node("Tags")
	check(first.tags == ["화염"] and first.lit.is_empty() and second.lit.is_empty(), "eligible fire cards start unlit outside the combo")
	hud.select_budget(2, false)
	await settle()
	var label: Label = hud.combo_label
	check(first.lit.is_empty() and second.lit == ["화염"], "only the second selected round lights")
	check(label.text == "2번째 발 · 화염 연계 +1", "the existing HUD line explains the next shot")
	check(label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x, "the combo label fits")
	check(hud.node("Select1").accessibility_name.contains("화염 연계 +1"), "the card also exposes its predicted bonus")
	await capture("fire_combo_forecast_%dx%d" % [extent.x, extent.y])
	await press(hud.node("Select0"))
	await settle()
	check(hud.eject_mode and second.lit.is_empty(), "previewing removal of the first fire family clears the second card")
	await press(hud.node("Select0"))
	await settle()
	check(not hud.eject_mode and second.lit == ["화염"], "cancelling removal restores the mark")
	hud.board.speed_scale = 1.0
	await press(hud.node("Fire"))
	var until := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < until and is_instance_valid(hud):
		await process_frame
		if hud.board.damage_popups.any(func(entry): return str(entry.get("label", "")).contains("화염+1")):
			check(true, "the live impact shows the forecast bonus")
			return
	check(false, "the live impact shows the forecast bonus")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"):
		quit(2)
		return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	for extent in [Vector2i(1280, 800), Vector2i(1008, 454)]:
		var suffix := "%dx%d" % [extent.x, extent.y]
		root.size = extent
		var campaign := Campaign.new()
		campaign.start("single", 17, 0, "balanced", 4, "carrier", true)
		if not check(campaign.advance_departure(true) and campaign.enter(int(campaign.choices()[0].id)), "real campaign battle " + suffix): continue
		campaign.s.parts = [Ember.PART]
		campaign.s.equipped_parts = [Ember.PART]
		campaign._sync_equipped_parts()
		campaign.model.s.magazine = ["bore", "pierce", "basic_p2"]
		campaign.model.s.deck = campaign.model.s.hand + campaign.model.s.draw + campaign.model.s.discard + campaign.model.s.magazine
		campaign.model.s.heat = 0
		# 12, not 9: 리벳 공격탄 +2 on new runs (gun_balance_v3.gd, 2026-11-22) let the reverse order kill 9.
		campaign.model.s.enemies[0].hp = 12
		campaign.model.s.enemies[0].max_hp = 12
		await mount(campaign)
		host.save_enabled = false
		var hud = host.campaign_hud
		hud.select_budget(2, false)
		await settle()
		check(hud.combo_label.is_visible_in_tree() and hud.combo_label.text == "2번째 발 · " + Ember.LABEL, "HUD explains the follow-up " + suffix)
		check(hud.get_global_rect().encloses(hud.combo_label.get_global_rect()), "the combo text fits the HUD " + suffix)
		check(hud.last_prediction.enemies[0].hp == 0, "burn-first order reaches the first target's kill threshold " + suffix)
		campaign.model.s.magazine = ["pierce", "bore", "basic_p2"]
		hud.refresh()
		check(hud.last_prediction.enemies[0].hp > 0, "reverse order leaves the same target alive " + suffix)
		campaign.model.s.magazine = ["bore", "pierce", "basic_p2"]
		hud.refresh()
		await capture("forecast_" + suffix)
		hud.board.speed_scale = 1.0
		await press(hud.node("Fire"))
		var until := Time.get_ticks_msec() + 8000
		var found := false
		while not found and Time.get_ticks_msec() < until and is_instance_valid(hud):
			await process_frame
			for entry in hud.board.damage_popups:
				if not str(entry.get("label", "")).contains(Ember.LABEL): continue
				found = true
				await capture("impact_" + suffix)
				break
		check(found, "actual hit shows the ember multiplier " + suffix)
	await check_mixed_hud()
	await check_spike_single_shot()
	await check_alternating_armor()
	await check_foundry_swap()
	await check_igniter_hud()
	for extent in [Vector2i(1280, 800), Vector2i(1008, 454)]:
		await check_fire_combo_hud(extent)
	print("EMBER PURSUIT UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
