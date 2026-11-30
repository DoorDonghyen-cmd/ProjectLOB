extends SceneTree
## 탄환 v3 계열 숙련 on the real gate scene (2026-11-28, docs/direction/ammo-v3-design.md 본편 구현).
## A fresh v3 run walks to its first gate (fights won by weakening enemies), the production screen
## mounts, the 계열 숙련 cards show with the gun mods, one branch is applied by touch, then the second
## gate shows that family as one 강화 card. 희귀 카드: elite and boss rewards on the way offer one; the
## first boss reward is shown on the real screen, its rare card is taken and survives a save.
## Captures v3_gate_*.png and v3_rare_*.png. Isolated user data only.
const SpecialHand = preload("res://redesign/special_hand.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
var host
var checks := 0
var failures: Array = []
var output := ""
var boss_rewards := 0
var boss_rare := 0
var elite_rewards := 0
var elite_rare := 0
var taken_rare := ""
var encounters_seen: Array = []
var encounter_picks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label); print("FAIL: " + label)
	return ok

func settle() -> void:
	for i in range(8): await process_frame
	await RenderingServer.frame_post_draw

func capture(label: String) -> void:
	await settle()
	root.get_texture().get_image().save_png(output.path_join(label + ".png"))

func find(id: String) -> Control:
	var gate: Node = host.find_child("GateScreen", true, false)
	if gate != null:
		var inside: Node = gate.find_child(id, true, false)
		if inside != null: return inside as Control
	return host.find_child(id, true, false) as Control

func tap(id: String) -> void:
	var button := find(id) as Button
	if not check(button != null and button.is_visible_in_tree() and not button.disabled, "available " + id): return
	await settle()
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = point; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await settle()

func mount(c) -> void:
	if is_instance_valid(host): host.free()
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host)
	host.campaign = c; host.model = c.model; host.page = "run"; host.redraw()
	await settle()

func fight(c) -> void:
	var m = c.model
	for step in range(400):
		if m.s.phase != "ready": break
		for e in m.s.enemies: e.hp = mini(int(e.hp), 1)
		if SpecialHand.pending(m.s):
			SpecialHand.deal(m.s, m.capacity()); SpecialHand.auto_place(m.s); SpecialHand.complete(m.s); continue
		m.s.fire_heat_trial.rounds = 64
		if int(m.s.heat) >= 8 and m.cool_magazine(): continue
		if not m.fire():
			if not m.reload_magazine(): m.emergency_resupply()
	c.sync_combat()

func rare_of(options: Array) -> String:
	for id in options:
		if AmmoV3.RARE.has(str(id)): return str(id)
	return ""

## The first boss reward: the rare card on the real reward screen, then taken (swapping a special).
func boss_reward(c) -> void:
	var rare := rare_of(c.reward_options())
	await mount(c)
	var card := host.find_child("city_reward_" + rare, true, false) as Button if not rare.is_empty() else null
	check(card != null and card.is_visible_in_tree(), "the boss reward screen shows the rare card %s" % rare)
	if card != null:
		await tap("city_reward_" + rare)
		var tag := card.get_node_or_null("Quantity") as Label
		check(tag != null and tag.visible and tag.text == "희귀", "the rare card carries its 희귀 tag")
	await capture("v3_rare_boss_reward_1280x800")
	if is_instance_valid(host): host.free(); host = null
	if rare.is_empty(): return
	if c.can_acquire_ammo(rare, ""): c.reward(rare)
	else:
		for owned in c.model.s.deck.filter(func(id): return not SpecialHand.is_basic(str(id))):
			if c.can_acquire_ammo(rare, str(owned)) and c.reward(rare, str(owned)): break
	if check(c.model.s.deck.has(rare), "the rare card is taken (%s)" % rare): taken_rare = rare

## A 조우 on the production screen: its title and two choices, captured once per scene.
func encounter_screen(c, kind: String) -> void:
	await mount(c)
	# The production 조우 screen (samples/event_review/preview.gd) names its choices Choice_<id>.
	var buttons: Array = host.find_children("Choice_*", "Button", true, false).filter(func(button): return button.is_visible_in_tree())
	check(buttons.size() == 2, "조우 %s shows its two choices (%d)" % [kind, buttons.size()])
	await capture("v3_encounter_%s_1280x800" % kind)
	if is_instance_valid(host): host.free(); host = null

## A fresh v3 run standing at a region-1 조우 of `kind` (seeds searched), or null.
func staged_encounter(kind: String):
	for seed_value in range(731042, 731242):
		var c = preload("res://redesign/live_campaign.gd").new()
		c.start("single", seed_value, 0, "balanced", preload("res://redesign/campaign_content.gd").RouteMap.VERSION, "work", true)
		c.begin_ascension(); c.enable_special_hand()
		while c.departure_pending(): c.advance_departure(false)
		var nodes: Array = c.current_nodes()
		var events: Array = nodes.filter(func(room): return str(room.kind) == "event" and str(room.get("event", "")) == kind)
		if events.is_empty(): continue
		var prior: Array = nodes.filter(func(room): return room.next.has(events[0].id))
		if prior.is_empty(): continue
		c.s.node = prior[0].id; c.s.floor = prior[0].floor; c.s.credits = 30
		if c.enter(int(events[0].id)) and str(c.s.phase) == "event": return c
	return null

## The four new scenes on the production screen; the 수리소 paid choice grows a special.
func new_encounters() -> void:
	for kind in ["lift", "repair", "memorial", "wreck"]:
		var c = staged_encounter(kind)
		if not check(c != null, "a run stands at the new 조우 %s" % kind): continue
		await encounter_screen(c, kind)
		if kind != "repair": continue
		var grown_before: int = c.model.s.deck.filter(func(id): return preload("res://redesign/content.gd").Growth.level(str(id), preload("res://redesign/content.gd").AMMO) > 0).size()
		check(c.resolve("encounter", "pay") and int(c.s.credits) == 16, "수리소: the paid choice is taken (%dCr left)" % int(c.s.credits))
		var grown_after: int = c.model.s.deck.filter(func(id): return preload("res://redesign/content.gd").Growth.level(str(id), preload("res://redesign/content.gd").AMMO) > 0).size()
		check(grown_after == grown_before + 1 and c.s.resolved, "수리소: one special grew (%d → %d)" % [grown_before, grown_after])
		await mount(c)
		await capture("v3_encounter_repair_done_1280x800")
		if is_instance_valid(host): host.free(); host = null

## 탄창 자동 성장 (ammo_v3 6): the third region's first fight on the production screen — the loading
## panel takes three specials and the magazine has one more slot.
func third_region_fight(c) -> void:
	if c.gate_ready(): c.depart_gate()
	while c.departure_pending(): c.advance_departure(false)
	for i in range(40):
		if str(c.s.phase) == "combat": break
		match str(c.s.phase):
			"map":
				var choices: Array = c.choices()
				if choices.is_empty(): break
				c.enter(int(choices[0].id)); c.sync_combat()
			"event": c.resolve("skip"); c.leave()
			"supply": c.resolve("skip"); c.leave()
			"shop", "bypass": c.leave()
			_: break
	if not check(str(c.s.phase) == "combat", "the run reaches a third-region fight"): return
	var s: Dictionary = c.model.s
	var older: Dictionary = s.duplicate(true)
	older.ammo_v3 = AmmoV3.MAGAZINE_VERSION - 1
	check(SpecialHand.inserts(s) == 3 and c.model.capacity() == preload("res://redesign/content.gd").capacity(older) + AmmoV3.outfit_magazine(s), "third region: 3 specials, the outfit's magazine and no growth (%d slots)" % c.model.capacity())
	await mount(c)
	var panel: Node = host.find_child("HandLoading", true, false)
	var waited := Time.get_ticks_msec()
	while panel != null and panel.has_method("animating") and panel.animating() and Time.get_ticks_msec() - waited < 4000: await process_frame
	check(panel != null and panel.is_visible_in_tree(), "the loading panel is open")
	await capture("v3_magazine_third_region_1280x800")
	root.size = Vector2i(1920, 1080)
	await capture("v3_magazine_third_region_1920x1080")
	root.size = Vector2i(1280, 800)
	if is_instance_valid(host): host.free(); host = null

## Walk on until the run stands at a gate (or ends).
func to_gate(c) -> bool:
	for i in range(300):
		match str(c.s.phase):
			"gate": return true
			"map":
				var choices: Array = c.choices()
				if choices.is_empty(): return false
				c.enter(int(choices[i % choices.size()].id)); c.sync_combat()
			"combat": fight(c)
			"reward":
				if c.boss_loot():
					boss_rewards += 1
					if not rare_of(c.reward_options()).is_empty(): boss_rare += 1
					if boss_rewards == 1:
						await boss_reward(c)
						if c.s.phase != "reward": continue
				elif bool(c.node().get("elite", false)) and not c.s.resolved:
					elite_rewards += 1
					if not rare_of(c.reward_options()).is_empty(): elite_rare += 1
				var parts: Array = c.part_rewards()
				if not parts.is_empty() and c.reward(str(parts[0])): continue
				if not c.reward("credits") and not c.reward("skip"): return false
			"event":
				# 조우 7종 (ammo_v3 5): each new scene once on the real screen, then a choice is taken.
				var kind := str(c.node().get("event", ""))
				var stage := str(c.s.get("encounter", {}).get("stage", ""))
				if stage.is_empty() and not encounters_seen.has(kind):
					encounters_seen.append(kind)
					await encounter_screen(c, kind)
				if stage.is_empty():
					var picked := false
					for option in c.encounter_scene().choices:
						if int(option.cost) <= int(c.s.credits) and c.resolve("encounter", str(option.id)):
							picked = true; encounter_picks += 1; break
					if not picked: c.resolve("skip")
				elif stage == "ambush": c.resolve("fight"); c.sync_combat()
				elif stage == "loot": c.resolve("skip")
				if c.s.phase == "event" and c.s.resolved: c.leave()
			"supply", "shop", "bypass":
				if c.s.phase == "supply": c.resolve("skip")
				c.leave()
			_: return false
	return false

func run() -> void:
	output = OS.get_environment("QA_OUTPUT")
	if output.is_empty(): output = OS.get_user_data_dir().path_join("v3_gate_ui")
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 800)
	var c = preload("res://redesign/live_campaign.gd").new()
	c.start("single", 731042, 0, "balanced", preload("res://redesign/campaign_content.gd").RouteMap.VERSION, "work", true)
	c.begin_ascension(); c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(false)
	if check(await to_gate(c), "a v3 run reaches its first gate"):
		check(encounter_picks > 0 and encounters_seen.all(func(kind): return AmmoV3.ENCOUNTERS.has(kind)), "조우 on the way resolve by choice (%s)" % str(encounters_seen))
		check(boss_rewards == 1 and boss_rare == 1, "the boss reward offered a rare card (%d / %d)" % [boss_rare, boss_rewards])
		check(elite_rewards == 0 or elite_rare == elite_rewards, "every elite reward offered a rare card (%d / %d)" % [elite_rare, elite_rewards])
		if not taken_rare.is_empty():
			var path := OS.get_user_data_dir().path_join("v3_rare_save.json")
			var restored = preload("res://redesign/live_campaign.gd").new()
			check(c.save(path) == OK and restored.restore(path) and restored.model.s.deck.has(taken_rare), "the taken rare card survives a save")
		var options: Array = c.gate_options()
		# The family the pile holds most of (the boss reward's rare card may have swapped a 관통 out).
		var family: String = AmmoV3.mastery_families(c.model.s, preload("res://redesign/content.gd").AMMO)[0]
		check(options.has("v3m_%s_a" % family) and options.has("v3m_%s_b" % family) and not options.has("mastery"), "first gate offers the 계열 숙련 branches of %s (%s)" % [family, str(options)])
		check(options.size() <= 5 and options.slice(0, 2) == ["cadence", "efficiency"] and not options.has("drive") and not options.has("magazine"), "관문 한 질문: the gun (급탄 · 저발열) or a 계열 숙련, five cards at most (%s)" % str(options))
		await mount(c)
		check(find("GateScreen") != null, "the production gate scene mounts")
		var strip := find("OptionsScroll")
		var cards: Array = host.find_children("Option_*", "Button", true, false)
		check(strip != null and cards.size() == options.size() and cards.all(func(card): return strip.get_global_rect().grow(1.0).encloses(card.get_global_rect())), "every gate card fits the strip without scrolling at 1280 (%d cards)" % cards.size())
		await capture("v3_gate_first_1280x800")
		await tap("Option_v3m_%s_b" % family)
		await capture("v3_gate_selected_1280x800")
		await tap("Apply")
		var service_step := find("ServiceStep")
		var depart_step := find("DepartStep") as Label
		var apply := find("Apply") as Button
		check(service_step != null and not service_step.visible and depart_step != null and depart_step.text.begins_with("02") and apply != null and apply.text == "출발" and not apply.disabled, "the empty 재정비 step is skipped: 01 개조 → 02 출발")
		check(AmmoV3.mastery_level(c.model.s, family, "b") == 1, "the touched branch is applied (%s)" % str(c.model.s.get("v3_mastery", {})))
		root.size = Vector2i(1920, 1080)
		await settle()
		await capture("v3_gate_applied_1920x1080")
		root.size = Vector2i(1280, 800)
		if is_instance_valid(host): host.free(); host = null
		if c.gate_ready(): c.depart_gate()
		while c.departure_pending(): c.advance_departure(false)
		if check(await to_gate(c), "the run reaches its second gate"):
			var second: Array = c.gate_options()
			check(second.has("v3m_" + family) and not second.has("v3m_%s_a" % family), "the chosen family comes back as one 강화 card (%s)" % str(second))
			await mount(c)
			await capture("v3_gate_second_1280x800")
			if is_instance_valid(host): host.free(); host = null
			var mods: Array = c.gate_options()
			c.gate(str(mods[0]) if not mods.is_empty() else "skip")
			await third_region_fight(c)
	await new_encounters()
	print("V3 GATE UI COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(1 if not failures.is_empty() else 0)
