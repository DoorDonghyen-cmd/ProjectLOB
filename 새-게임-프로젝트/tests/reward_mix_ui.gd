extends "res://tests/reward_trim_ui.gd"
## Mixed round rewards (2026-11-11, reward_mix.gd): main card / another attack round / support,
## on earned fights won into the real reward screen. Old saves keep the main-heavy cards.
const RewardMix = preload("res://redesign/reward_mix.gd")
const Ammo = preload("res://redesign/content.gd")
const Focus = preload("res://redesign/focus_build.gd")
const Tags = preload("res://redesign/tag_build.gd")

func mixed(c) -> void:
	c.model.s.reward_mix_version = RewardMix.VERSION

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR"); Input.emulate_mouse_from_touch = true
	if FileAccess.file_exists(Campaign.SAVE): DirAccess.remove_absolute(Campaign.SAVE)
	# Picking the other attack round.
	check(RewardMix.other_attack(["precise", "pierce", "bore", "charge"], ["precise", "precise", "bore"], "precise", 0) == "pierce", "least-held other attack family (pierce, none held)")
	check(RewardMix.other_attack(["precise", "charge", "cool"], ["precise"], "precise", 3) == "", "no other attack in the pool → none")
	var fresh = Campaign.new(); fresh.start("burst", 731042, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	check(RewardMix.enabled(fresh.model.s), "new runs carry mixed rewards")
	for file in ["combat_burst_17_r2_n10101.json", "combat_single_17_r2_n10101.json", "combat_heavy_17_r2_n10101.json"]:
		var old = won_fight(file, false)
		var old_cards: Array = old.reward_options()
		var c = won_fight(file, false)
		mixed(c)
		var cards: Array = c.reward_options()
		var main: String = Focus.main_round(c.model.s)
		var family: String = Ammo.source_id(main)
		print("CARDS %s main %s old %s new %s" % [file, main, old_cards, cards])
		check(cards.size() == 3, "three cards " + file)
		check(Ammo.source_id(str(cards[0])) == family, "first card is the main round (copy or upgrade) " + file)
		check(Ammo.is_attack(str(cards[1])) and Ammo.source_id(str(cards[1])) not in ["basic", family], "second card is another attack round " + file)
		check(Focus.supports_for(c.model.s, family).has(Ammo.source_id(str(cards[2]))), "third card supports the main round " + file)
		check(cards.filter(func(id): return Ammo.source_id(str(id)) == family).size() == 1, "only one main card (was %d) %s" % [old_cards.filter(func(id): return Ammo.source_id(str(id)) == family).size(), file])
		var before: int = c.model.s.deck.size()
		check(c.reward(str(cards[1]), "") and c.model.s.deck.has(str(cards[1])) and c.model.s.deck.size() == before + 1, "taking the other attack round adds it " + file)
	var broken: Dictionary = JSON.parse_string(fresh.model.serialized_state())
	broken.reward_mix_version = 3
	check(not Campaign.Model.new().restore_state(broken), "unknown mix version rejected")
	# Screen: the three cards (plus 탄 1장 빼기) on the real reward screen.
	for extent in [Vector2i(1280, 800), Vector2i(1008, 454)]:
		root.size = extent
		var suffix := "%dx%d" % [extent.x, extent.y]
		var c = won_fight("combat_burst_17_r2_n10101.json")
		mixed(c)
		await mount(c)
		var cards: Array = c.reward_options()
		for id in cards:
			var card := find("city_reward_" + str(id)) as Control
			check(card != null and card.is_visible_in_tree(), "card shown: %s %s" % [id, suffix])
		await capture("reward_mix_" + suffix)
		var shared = won_fight("combat_single_17_r2_n10101.json", false)
		mixed(shared)
		shared.model.s.ember_pursuit_version = Campaign.Model.ConditionalParts.VERSION
		shared.s.parts.append(Tags.SHARED_SINGLE)
		check(shared.equip(Tags.SHARED_SINGLE), "reward room allows equipping the shared part")
		await mount(shared)
		var eligible: Array = shared.reward_options().filter(func(id):return Tags.shared_match(shared.model.s, str(id)))
		check(not eligible.is_empty(), "real reward offers a compatible round")
		if eligible.is_empty(): continue
		var choice: String = eligible[-1]
		var choice_name := "city_reward_" + choice
		var badge := find(choice_name).get_node("Quantity") as Label
		check(badge.visible and badge.text.contains("단타 +1"), "reward flags the equipped-part connection")
		await tap(choice_name)
		var reward_screen := find(choice_name).get_parent().get_parent()
		while reward_screen != null and reward_screen.get_node_or_null("%Cost") == null:
			reward_screen = reward_screen.get_parent()
		var effect := reward_screen.get_node("%Cost") as Label
		check(effect.visible and effect.text.contains("단타 조준경 · 직접 피해 +1"), "selected reward names its actual bonus")
		await capture("shared_ammo_reward_" + suffix)
		var before: int = shared.model.s.deck.count(choice)
		await tap("Confirm")
		check(shared.s.phase == "map" and shared.model.s.deck.count(choice) == before + 1, "matching reward still uses normal claim and deck storage")
		check(saved().model.s.deck.count(choice) == before + 1, "chosen matching round survives autosave")
		var fire = won_fight("combat_heavy_17_r2_n10101.json", false)
		mixed(fire)
		fire.model.s.ember_pursuit_version = Campaign.Model.ConditionalParts.VERSION
		# Control the deck so the earned reward has one missing fire family.
		fire.model.s.deck = fire.model.s.deck.filter(func(id):return Ammo.source_id(str(id)) != "detonate")
		fire.s.parts.append(Tags.SHARED_FIRE)
		check(fire.equip(Tags.SHARED_FIRE), "fire part can be equipped before taking a reward")
		var partner := ""
		for id in fire.reward_options():
			if Ammo.source_id(str(id)) == "detonate": partner = str(id); break
		check(not partner.is_empty(), "the missing fire family appears in the actual reward")
		if partner.is_empty(): continue
		await mount(fire)
		var partner_card := find("city_reward_" + partner)
		var partner_badge := partner_card.get_node("Quantity") as Label
		check(partner_badge.visible and partner_badge.text == "화염 연계", "reward marks the conditional pair")
		await tap(str(partner_card.name))
		await capture("fire_combo_reward_" + suffix)
		await tap("Confirm")
		check(fire.s.phase == "map" and saved().model.s.deck.has(partner), "public reward and save keep the selected fire partner")
	print("REWARD MIX UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
