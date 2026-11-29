extends "res://tests/launch_tour.gd"
## 파츠 등급 v3 on screen (2026-11-19): the first boss reward with three 에픽 beside its rounds
## (cards on screen, grade named 에픽, one pick), and the part details naming 일반 · 희귀 · 에픽.
## 844×390 and 1170×540.
const Data = preload("res://redesign/campaign_content.gd")
const Content = preload("res://redesign/content.gd")

func control(id: String) -> Control:
	return host.find_child(id, true, false) as Control

func boss_reward_run():
	var c = Campaign.new()
	c.start("deadbolt", 43, 0, "balanced", Data.RouteMap.VERSION, "carrier", true)
	var boss: Dictionary = Data.nodes(1, int(c.s.seed), int(c.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
	c.s.region = 1; c.s.floor = boss.floor; c.s.node = boss.id; c.s.phase = "reward"; c.s.resolved = false
	c.s.visited = [boss.id]
	return c

## A boss reward with one part of each grade, for the side-by-side card capture.
class LineupCampaign extends "res://redesign/live_campaign.gd":
	func part_rewards() -> Array:
		return ["support_link", "opening", "siege_drive"] if boss_loot() else super.part_rewards()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/part_grades_20261119/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	for size in [Vector2i(844, 390), Vector2i(1170, 540)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var c = boss_reward_run()
		var epics: Array = c.part_rewards()
		check(epics.size() == 3, tag + " three 에픽 offered: %s" % [epics])
		await mount(c)
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		for id in epics:
			var card := control("city_reward_" + str(id))
			check(card != null and card.is_visible_in_tree(), "%s 에픽 card %s shown" % [tag, id])
		var glows := epics.filter(func(id): return control("city_reward_" + str(id)) != null and control("city_reward_" + str(id)).get_node_or_null("EpicReveal") != null).size()
		check(glows == epics.size(), tag + " every 에픽 card carries the reveal (%d/%d)" % [glows, epics.size()])
		var section := control("Section") as Label
		check(section != null and section.text.begins_with("에픽 발견"), tag + " the reward header reads 에픽 발견")
		await capture("boss_epics_" + tag)
		var first := control("city_reward_" + str(epics[0])) as Button
		if first != null:
			first.pressed.emit(); await settle()
			await capture("boss_epic_selected_" + tag)
			var texts: Array = host.find_children("*", "Label", true, false).filter(func(l): return (l as Label).is_visible_in_tree()).map(func(l): return (l as Label).text)
			check(texts.any(func(t): return str(t).contains("에픽")), tag + " the selected 에픽 names its grade")
			check(not texts.any(func(t): return str(t).contains("고급")), tag + " no old grade name 고급 on screen")
		# 에픽 보강 (2026-11-23): a non-drive 에픽 card says which 일반탄 it swaps, and shows no cost.
		Content.PartsV3.epic_first_override = "arc_splitter"
		await mount(boss_reward_run())
		var kit_card := control("city_reward_arc_splitter") as Button
		check(kit_card != null, tag + " 분기 전이기 leads the chest")
		if kit_card != null:
			kit_card.pressed.emit(); await settle()
			await capture("boss_epic_kit_" + tag)
			var kit_texts: Array = host.find_children("*", "Label", true, false).filter(func(l): return (l as Label).is_visible_in_tree()).map(func(l): return (l as Label).text)
			# keep_words puts word joiners (U+2060) between Hangul letters and the label may wrap.
			check(kit_texts.any(func(t): return str(t).replace(char(0x2060), "").replace("\n", " ").contains("일반탄 2장이 전격으로")), tag + " the 분기 card says 일반탄 2장 → 전격탄")
			check(not kit_texts.any(func(t): return str(t).contains("직접 피해 −1")), tag + " the 분기 card shows no 직접 피해 −1")
		Content.PartsV3.epic_first_override = ""
	# Side by side: 일반 · 희귀 · 에픽 cards (design review capture).
	for size in [Vector2i(844, 390), Vector2i(1170, 540)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var line = LineupCampaign.new()
		line.start("deadbolt", 43, 0, "balanced", Data.RouteMap.VERSION, "carrier", true)
		var boss: Dictionary = Data.nodes(1, int(line.s.seed), int(line.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
		line.s.region = 1; line.s.floor = boss.floor; line.s.node = boss.id; line.s.phase = "reward"; line.s.resolved = false; line.s.visited = [boss.id]
		await mount(line)
		var frames := {}
		for id in ["support_link", "opening", "siege_drive"]:
			var card := control("city_reward_" + id)
			frames[id] = card != null and card.get_node_or_null("GradeFrame") != null
		check(frames.support_link and frames.opening and frames.siege_drive, tag + " gray/blue/amber printed cards: %s" % [frames])
		var rare_meta := control("city_reward_opening").get_node("Meta") as Label if control("city_reward_opening") else null
		check(rare_meta != null and not rare_meta.text.contains("희귀") and rare_meta.text.contains("×"), tag + " rare card shows its effect without a rarity label")
		await capture("grade_lineup_" + tag)
	# The build workspace: equipped slots and the owned list carry the grade look and ★.
	for size in [Vector2i(844, 390), Vector2i(1280, 800)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var b = Campaign.new()
		b.start("single", 17, 0, "balanced", Data.RouteMap.VERSION, "carrier", true)
		if b.has_method("advance_departure"): b.advance_departure(true)
		b.s.parts = ["siege_drive", "opening", "third_striker", "support_link", "executioner", "volley_drive", "igniter", "lens"]
		b.s.equipped_parts = ["siege_drive", "opening", "third_striker", "support_link", "executioner"]
		b._sync_equipped_parts()
		Content.PartsV3.apply_star(b.model.s, "siege_drive")
		Content.PartsV3.apply_star(b.model.s, "opening")
		await mount(b)
		await tap("city_deck")
		var slot_frames := 0
		for i in range(1, 6):
			var slot := control("Slot%d" % i)
			if slot != null and slot.get_node_or_null("GradeFrame") != null: slot_frames += 1
		check(slot_frames == 5, tag + " all five slots share material plates: %d" % slot_frames)
		var stored := control("Stored_volley_drive")
		var stored_name := stored.get_node("Inset/Line/PartName") as Label if stored else null
		check(stored_name != null and not stored_name.text.contains("에픽") and stored.get_node_or_null("GradeFrame") != null and stored.get_node("GradeFrame").grade==2, tag + " stored epic keeps its grade surface without label")
		var lens_row := control("Stored_lens")
		check(lens_row != null and lens_row.get_node_or_null("GradeFrame") != null and lens_row.get_node("GradeFrame").grade == 0 and not (lens_row.get_node("Inset/Line/PartName") as Label).text.contains("일반"), tag + " stored common keeps its gray surface without label")
		await capture("build_grades_" + tag)
	# 다듬기: a battle reward's main button swaps the weakest 일반탄; 보유 탄과 교체 picks another round.
	for size in [Vector2i(844, 390), Vector2i(1170, 540)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var rw = Campaign.new()
		rw.start("single", 17, 0, "balanced", Data.RouteMap.VERSION, "carrier", true)
		var fight: Dictionary = rw.current_nodes().filter(func(n): return str(n.kind) == "combat" and int(n.floor) == 3)[0]
		rw.s.floor = fight.floor; rw.s.node = fight.id; rw.s.visited = [fight.id]; rw.s.phase = "reward"; rw.s.resolved = false
		rw.s.clears = 3; rw.s.opening_reward_step = 2
		var ammo_offers: Array = rw.reward_options().filter(func(id): return not rw.basic_swap_target(str(id)).is_empty())
		if not check(not ammo_offers.is_empty(), tag + " a battle reward offers a special round: %s" % [rw.reward_options()]): continue
		await mount(rw)
		var card := control("city_reward_" + str(ammo_offers[0])) as Button
		if card != null:
			card.pressed.emit(); await settle()
		var confirm := control("Confirm") as Button
		var trade := control("Trade") as Button
		check(confirm != null and confirm.text == "일반탄과 교체" and Rect2(Vector2.ZERO, Vector2(size)).encloses(confirm.get_global_rect()), tag + " the main button swaps the weakest 일반탄")
		check(trade != null and trade.is_visible_in_tree() and control("AddOnly") == null, tag + " 보유 탄과 교체 stays for another round; no extra add button")
		await capture("reward_refine_" + tag)
		var size_before: int = rw.model.s.deck.size()
		var basics_before: int = rw.model.s.deck.filter(func(id): return Content.source_id(str(id)) == "basic").size()
		if confirm != null: confirm.pressed.emit(); await settle()
		check(rw.model.s.deck.size() == size_before and rw.model.s.deck.filter(func(id): return Content.source_id(str(id)) == "basic").size() == basics_before - 1, tag + " the swap keeps the deck size and drops one 일반탄")
	# The v3 gate sets direction only: no paid service block, one line pointing to the 공방 and 상점.
	for size in [Vector2i(844, 390), Vector2i(1280, 800)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var g = boss_reward_run()
		check(g.reward("skip") and str(g.s.phase) == "gate", tag + " the first boss reward opens the gate")
		var options: Array = g.gate_options()
		check(not options.has("production") and not options.is_empty(), tag + " gate options without 생산권: %s" % [options])
		if not options.is_empty(): g.gate(str(options[0]))
		await mount(g)
		check(control("GateBagService") == null and control("Option_bag") == null and control("Option_copy") == null, tag + " no paid bag or copy on the v3 gate")
		var texts: Array = host.find_children("*", "Label", true, false).filter(func(l): return (l as Label).is_visible_in_tree()).map(func(l): return (l as Label).text)
		check(texts.any(func(t): return str(t).begins_with("관문 보상: 총기 개조") and str(t).contains("탄환 구매: 상점")), tag + " the gate distinguishes upgrades from shop purchases")
		await capture("gate_v3_" + tag)
	print("PART GRADES V3 UI COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
