extends "res://tests/reward_flow_ui.gd"
## Launch the production title without a comparison campaign or injected run.
const CombatLog = preload("res://redesign/combat_log.gd")

func launch_title() -> void:
	if is_instance_valid(host):
		host.queue_free()
		await settle()
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host)
	await settle()
	host.preferences.data.guide_seen = true

func play_first_fight(run: Flow) -> void:
	var id: int = run.choices()[0].id
	await tap("map_node_%d" % id)
	await tap("city_enter_%d" % id)
	if int(run.s.clears) == 0:
		await capture("production_mixed_opening_%dx%d" % [root.size.x, root.size.y])
	for _i in 40:
		if run.s.phase != "combat": break
		# 특수탄 손패 장전 (2026-11-27): a fresh magazine of a new run waits for its loading; the real
		# panel's 자동 배치 + 완료, then the fill.
		await settle()
		if host.campaign_hud.hand_loading_open():
			await tap("HandAuto")
			await tap("HandDone")
			# The rack sinks before the HUD fills the magazine (hand_loading.gd done).
			var closed_at := Time.get_ticks_msec()
			while (host.campaign_hud.hand_filling or host.campaign_hud.hand_loading_open()) and Time.get_ticks_msec() - closed_at < 5000: await process_frame
			continue
		host.campaign_hud.board.speed_scale = 0.01
		var m = run.model
		var action := "Fire"
		if m.s.magazine.is_empty(): action = "Reload"
		else:
			var probe := preload("res://redesign/model.gd").new()
			probe.s = probe.simulation_state(m.s)
			probe.fire()
			if int(m.s.heat) > 0 and not probe.s.history.back().detail.get("forced_cooling", {}).is_empty(): action = "Cool"
		var empty_reload: bool = action == "Reload" and not m.can_emergency_resupply()
		if empty_reload:
			var before: String = m.serialized_state()
			await settle()
			check(m.serialized_state() == before, "empty magazine waits for a player command")
			check(host.campaign_hud.node("MagazineTitle").text == "빈 탄창" and host.campaign_hud.node("Fire").disabled,
				"empty magazine is identified while firing is unavailable")
			check(host.campaign_hud.node("ReloadLight").visible and not host.campaign_hud.node("Reload").disabled,
				"available manual reload is illuminated")
			check(host.campaign_hud.node("FireCost").text.begins_with("예비 "), "empty magazine shows its remaining reserve")
			await capture("production_empty_magazine_%d_%dx%d" % [run.s.clears, root.size.x, root.size.y])
		await tap(action)
		if empty_reload and run.s.phase == "combat":
			check(not m.s.magazine.is_empty() and not host.campaign_hud.node("ReloadLight").visible,
				"manual replacement fills the magazine and clears the alert")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/reward_flow_production/"):
		quit(2)
		return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	root.content_scale_size = Vector2i.ZERO
	for extent in [Vector2i(1280, 800), Vector2i(1170, 540), Vector2i(844, 390)]:
		root.size = extent
		if FileAccess.file_exists(Campaign.SAVE): DirAccess.remove_absolute(Campaign.SAVE)
		await launch_title()
		var suffix := "%dx%d" % [extent.x, extent.y]
		host.preparation_seed = "17"
		await tap("new_run_setup")
		await tap("start_single")
		host.campaign.draw_seed_for_replay = func() -> String: return ""
		check(host.save_enabled and not host.debug_session and host.comparison_save_path.is_empty(), "uses production save and entry " + suffix)
		if not check(host.campaign.credit_rewards, "new game creates production reward flow " + suffix):
			quit(1)
			return
		# 2026-11-27: a new run also carries 14 basic rounds for hand loading (the specials form a pile).
		var basic_count: int = host.model.s.deck.filter(func(id): return preload("res://redesign/special_hand.gd").is_basic(str(id))).size()
		var hand_deck: bool = host.campaign.special_hand_enabled() and basic_count == 14 and host.model.s.deck.size() == 14 + 8
		# 2026-11-28 탄환 v3 정식: the eight v3 starters (관통 2 · 전격 · 소이 · 증폭 2 · 연타 · 감속).
		var specials: Array = host.model.s.deck.filter(func(id): return not preload("res://redesign/special_hand.gd").is_basic(str(id)))
		specials.sort()
		var starters: Array = preload("res://redesign/ammo_v3.gd").STARTER.duplicate()
		starters.sort()
		check(hand_deck and int(host.model.s.get("ammo_v3", 0)) == preload("res://redesign/ammo_v3.gd").VERSION and specials == starters,
			"production title starts with the v3 starting specials %s %s" % [str(specials), suffix])
		await tap("story_skip")
		await tap("city_map_details")
		var formation := host.find_child("FormationCount", true, false) as Label
		check(formation != null and shown("FormationCount") and formation.text.contains("전열 4") and formation.text.contains("증원 0"),
			"live map previews all four opening raiders " + suffix)
		await tap("workspace_close")
		# 탄띠 (2026-11-28): the special pile's loops in the map header, 8/8 in the 1구역.
		var belt := host.find_child("SpecialBelt", true, false) as Control
		check(not host.campaign.special_hand_enabled() or (belt != null and belt.is_visible_in_tree() and int(belt.get("capacity")) == 8 and (belt.get("rounds") as Array).size() == 8), "map header shows the 탄띠 8/8 " + suffix)
		await capture("production_map_belt_" + suffix)
		await play_first_fight(host.campaign)
		if not check(host.campaign.s.phase == "reward" and shown("PayoutPanel"), "real first battle opens new settlement " + suffix):
			quit(1)
			return
		check(shown("Total") and shown("Balance") and shown("Skip") and not shown("Choices"), "only receipt and continue are shown " + suffix)
		var backdrop = host.find_child("Backdrop", true, false)
		check(backdrop != null and backdrop.actor == null, "settlement has no character " + suffix)
		credit_row("Victory", "승리 보상", "+6 Cr")
		var payout: Dictionary = host.campaign.combat_credit_receipt()
		check(int(payout.target) == 13, "first payout reflects all four enemies " + suffix)
		credit_row("Efficiency", "탄약 절약", "+%d Cr" % int(payout.efficiency), "소모 %d발 / 기준 13발" % int(payout.used))
		var wallet: int = host.campaign.s.credits
		var total: String = host.find_child("Total", true, false).text
		await capture("production_receipt_" + suffix)
		await launch_title()
		await tap("resume")
		host.campaign.draw_seed_for_replay = func() -> String: return ""
		check(shown("PayoutPanel") and host.campaign.s.credits == wallet and host.find_child("Total", true, false).text == total, "restarting from title keeps the new receipt without repayment " + suffix)
		await tap("Skip")
		check(host.campaign.s.phase == "map" and not shown("OpeningSupply") and host.model.s.deck.size() == (22 if host.campaign.special_hand_enabled() else 14),
			"mixed start continues directly to map " + suffix)
		await play_first_fight(host.campaign)
		check(shown("PayoutPanel"), "second battle also settles in production " + suffix)
		await tap("Skip")
		check(shown("FieldShop"), "earned credits unlock the early terminal " + suffix)
		await tap("FieldShop")
		check(host.campaign.early_terminal_open and shown("Buy"), "production early part terminal is usable " + suffix)
		await capture("production_first_terminal_" + suffix)
		check(host.campaign.s.offers.size() == 3 and host.campaign.s.offers.all(func(offer): return offer.type == "part"),
			"first terminal has three part directions " + suffix)
		await tap("Buy")
		check(host.campaign.equipped_parts().size() == 1, "first part is purchased and equipped through the real UI " + suffix)
	# A naturally earned midgame shop also exposes the new acquisition alongside
	# the upgrade and response bundle without adding another row on short screens.
	root.size = Vector2i(844, 390)
	var mid = load("res://redesign/live_campaign.gd").new()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Rules.MID_SHOP))
	if check(mid.restore_state(data), "earned middle shop restores in production"):
		mid._stock_shop(mid.node())
		await mount(mid)
		var part: Dictionary = mid.s.offers[1]
		check(mid.s.offers.size() == 3 and mid.s.offers[0].get("upgrade", false) and part.type == "part" and not part.get("upgrade", false) and mid.s.offers[2].has("rounds"), "three product roles remain available")
		for id in ["Offer0", "Offer1", "Offer2", "Buy", "PartsButton", "Leave"]: check(shown(id), "middle shop target fits " + id)
		await tap("Offer1")
		await capture("production_midgame_part_844x390")
		var funds: int = mid.s.credits
		await tap("Buy")
		check(mid.s.parts.has(part.id) and mid.s.credits == funds - int(part.price), "new part can be bought through the real terminal")
		await tap("Offer0")
		check(shown("Buy") and host.find_child("Buy", true, false).text == "파츠 개조", "upgrade remains selectable after acquiring a different part")
	for size in [Vector2i(844, 390), Vector2i(1280, 800)]:
		root.size = size
		var modern := preload("res://redesign/live_campaign.gd").new()
		if not check(modern.restore_state(data.duplicate(true)), "modern shop fixture restores"): continue
		modern.s.map_version = 5
		modern._stock_shop(modern.node())
		await mount(modern)
		check(not modern.s.offers.any(func(o): return o.get("upgrade", false)), "modern terminal has no workshop service")
		for id in ["Offer0", "Offer1", "Offer2", "Buy", "PartsButton", "Leave"]:
			var target := host.find_child(id, true, false) as Control
			check(shown(id) and Rect2(Vector2.ZERO, Vector2(size)).encloses(target.get_global_rect()), "modern terminal target fits " + id)
		await tap("Offer1")
		await capture("production_map5_shop_%dx%d" % [size.x, size.y])
		var offer: Dictionary = modern.s.offers[1].duplicate()
		var before: int = modern.s.credits
		await tap("Buy")
		check(modern.s.parts.has(offer.id) and int(modern.s.credits) == before - int(offer.price), "modern acquisition works through Buy")
	root.size = Vector2i(844, 390)
	var combat := preload("res://redesign/live_campaign.gd").new()
	combat.start("single", 17, 0, "balanced", 4, "work", true)
	check(combat.advance_departure(true) and combat.enter(int(combat.choices()[0].id)), "open a production fight for export")
	await mount(combat)
	await tap("Menu")
	var export_button := host.find_child("CombatLogExport", true, false) as Button
	if check(shown("CombatLogExport") and export_button.size.y >= 44, "combat menu export fits on a short mobile viewport"):
		var payload := CombatLog.snapshot(combat.s, combat.model.s)
		var path := output.path_join("mobile-combat-log.json")
		host._finish_combat_log_export(false, [], 0, export_button, payload)
		check(not export_button.disabled and export_button.text == "전투 로그 저장", "cancel keeps the export action available")
		host._finish_combat_log_export(true, [path], 0, export_button, payload)
		check(export_button.text == "저장 완료" and FileAccess.get_file_as_string(path) == payload, "file selection callback saves the requested JSON")
		await capture("production_mobile_combat_log_844x390")
	host.queue_free()
	await settle()
	print("REWARD FLOW PRODUCTION UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
