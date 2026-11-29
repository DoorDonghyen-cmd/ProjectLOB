extends "res://tests/text_harvest_more_ui.gd"
## 문구 수집 3차 (2026-11-22): the texts one more touch away — each reward card, each gate option,
## each part in the workshop ★ tab, each depot offer, each shop product and each encounter outcome.
## Every entry lists only what changed against the screen before the touch.
## QA_OUTPUT_DIR/text_harvest_details.txt. Not a pass/fail check.

func press_named(id: String) -> bool:
	var button := host.find_child(id, true, false) as Button
	if button == null or not button.is_visible_in_tree() or button.disabled: return false
	button.pressed.emit()
	await settle()
	return true

func named_buttons(prefix: String) -> Array:
	var names: Array = []
	for node in host.find_children(prefix + "*", "Button", true, false):
		if (node as Button).is_visible_in_tree() and not names.has(str(node.name)): names.append(str(node.name))
	return names

func place_run(kind: String, region: int = 0):
	var c = new_run()
	c.s.region = region
	var places: Array = c.current_nodes().filter(func(n): return kind_of(n) == kind)
	if places.is_empty(): return null
	walk_to(c, places[0])
	c.s.credits = 90
	return c

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1280, 800)
	# Reward cards: a battle reward and both boss chests.
	var c = new_run()
	var fight: Dictionary = c.current_nodes().filter(func(n): return str(n.kind) == "combat" and int(n.floor) == 3)[0]
	c.s.floor = fight.floor; c.s.node = fight.id; c.s.visited = [fight.id]; c.s.phase = "reward"; c.s.resolved = false
	c.s.clears = 3; c.s.opening_reward_step = 2
	await mount(c)
	for card in named_buttons("city_reward_"):
		var base := await visible_texts()
		if await press_named(card): await harvest_over("보상 카드 · " + card.trim_prefix("city_reward_"), base)
	for region in [0, 1]:
		c = new_run()
		var boss: Dictionary = Data.nodes(region, int(c.s.seed), int(c.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
		c.s.region = region; c.s.floor = boss.floor; c.s.node = boss.id; c.s.visited = [boss.id]; c.s.phase = "reward"; c.s.resolved = false
		await mount(c)
		for card in named_buttons("city_reward_"):
			var base := await visible_texts()
			if await press_named(card): await harvest_over("%d구역 보스 카드 · %s" % [region + 1, card.trim_prefix("city_reward_")], base)
		if region == 0:
			# Gate options.
			c.reward("skip")
			await mount(c)
			for option in named_buttons("Option_"):
				var base := await visible_texts()
				if await press_named(option): await harvest_over("관문 개조 · " + option.trim_prefix("Option_"), base)
	# Workshop: 파츠 개조 with one part per grade and a drive.
	c = place_run("workshop")
	if c != null:
		for id in ["executioner", "third_striker", "radiator", "volley_drive"]:
			c.s.parts.append(id); c.equip(id)
		await mount(c)
		await press_named("Tab5")
		for part in named_buttons("Part_"):
			var base := await visible_texts()
			if await press_named(part): await harvest_over("공방 파츠 개조 · " + part.trim_prefix("Part_"), base)
		await press_named("Tab1")
		await harvest("공방 탄환 강화")
	# Depot offers.
	c = place_run("supply")
	if c != null:
		await mount(c)
		for offer in named_buttons("Offer_"):
			var base := await visible_texts()
			if await press_named(offer): await harvest_over("탄약고 · " + offer.trim_prefix("Offer_"), base)
	# Shop products.
	c = place_run("shop")
	if c != null:
		await mount(c)
		for i in range(c.s.get("offers", []).size()):
			var base := await visible_texts()
			host.city_ui.shop_selection = i
			host.redraw()
			await harvest_over("상점 상품 %d" % i, base)
	# Encounter outcomes (second region; the first has no 조우 room on the current map).
	c = place_run("event", 1)
	if c != null:
		await mount(c)
		var choices: Array = named_buttons("Choice_")
		for choice in choices:
			c = place_run("event", 1)
			await mount(c)
			var base := await visible_texts()
			if await press_named(choice): await harvest_over("조우 결과 · " + choice.trim_prefix("Choice_"), base)
	# The longest gate caution on the phone size.
	root.size = Vector2i(844, 390)
	c = new_run()
	var first_boss: Dictionary = Data.nodes(0, int(c.s.seed), int(c.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
	c.s.floor = first_boss.floor; c.s.node = first_boss.id; c.s.visited = [first_boss.id]; c.s.phase = "reward"; c.s.resolved = false
	c.reward("skip")
	await mount(c)
	if await press_named("Option_chain"): await capture("gate_chain_844x390")
	FileAccess.open(output.path_join("text_harvest_details.txt"), FileAccess.WRITE).store_string("\n".join(lines))
	print("TEXT HARVEST DETAILS lines=%d" % lines.size())
	quit(0)
