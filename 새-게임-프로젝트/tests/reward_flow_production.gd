extends "res://tests/reward_flow_rules.gd"
const Live = preload("res://redesign/live_campaign.gd")
const CombatLog = preload("res://redesign/combat_log.gd")
var audit_output := ""

func reopen(c, name: String):
	var path := audit_output.path_join(name + ".json")
	if not check(c.save(path) == OK, name + " saves"): return null
	var next := Live.new()
	if not check(next.restore(path), name + " restores"): return null
	next.draw_seed_for_replay = c.draw_seed_for_replay
	check(next.s.credits == c.s.credits and next.model.s.deck == c.model.s.deck and next.equipped_parts() == c.equipped_parts(), name + " keeps credits, deck, parts")
	return next

func check_log_export(c: Live) -> void:
	var before := c.model.serialized_state()
	var path := audit_output.path_join("combat-log.json")
	check(CombatLog.write(path, CombatLog.snapshot(c.s, c.model.s)) == OK, "combat log writes JSON")
	var file = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(file is Dictionary and file.get("format") == "orvask_combat_log", "saved log has the portable format"): return
	check(file.run.seed == c.s.seed and int(file.run.floor) == int(c.s.floor) and int(file.run.node) == int(c.s.node), "log identifies the run and location")
	check(file.actions == JSON.parse_string(JSON.stringify(c.model.s.history)), "export matches the entire recorded history")
	var entries: Array = file.actions.filter(func(event): return event.action == "encounter" and int(event.get("node", -1)) == int(c.s.node))
	check(entries.size() == 1 and int(entries[0].detail.region) == 1 and not entries[0].detail.opening.is_empty(), "log includes the starting formation")
	check(file.actions.any(func(event): return event.action == "fire"), "log includes real firing actions")
	check(c.model.serialized_state() == before, "log export leaves combat state intact")

func check_noble_patrol() -> void:
	var run := Live.new()
	if not check(run.restore("res://redesign/samples/opening_build/checkpoints/spike_r4.json"), "earned noble shop restores"): return
	if not check(run.leave(), "noble shop returns to its route"): return
	var patrols := run.choices().filter(func(node): return node.kind == "combat" and not node.get("elite", false))
	if not check(not patrols.is_empty() and run.enter(int(patrols.front().id)), "new noble patrol starts"): return
	var noble = run.Model.Noble
	var enemies: Array = run.model.s.enemies + run.model.s.reinforcements
	var shooter: Dictionary = enemies.filter(func(enemy): return enemy.species == noble.PRESSURE).front()
	check(int(shooter.ranged_left) == run.Model.Ranged.PREPARE_TURNS and int(shooter.get("ranged_rearm", -1)) == noble.PRESSURE_REARM_ACTIONS,
		"patrol keeps its first shell and spaces follow-ups")
	var saved = reopen(run, "noble_new_patrol")
	if saved != null:
		var restored: Array = saved.model.s.enemies + saved.model.s.reinforcements
		var combat_values := func(enemy: Dictionary) -> Array:
			return [str(enemy.species), int(enemy.hp), int(enemy.max_hp), int(enemy.distance), int(enemy.get("barrier", -1)),
				int(enemy.get("ranged_left", -1)), int(enemy.get("ranged_rearm", -1))]
		check(restored.map(combat_values) == enemies.map(combat_values), "new noble patrol retains HP, shield and pressure clock when resumed")

func check_late_patrol_health() -> void:
	for region in range(2, 5):
		var run := Live.new()
		run.start("single", 43, 0, "balanced", 4, "work", true)
		run.s.region = region
		run.advance_departure(true)
		var patrols := run.current_nodes().filter(func(room): return room.kind == "combat" and not room.get("elite", false))
		if not check(not patrols.is_empty(), "region %d provides a patrol" % (region + 1)): continue
		for room in patrols:
			var base := Live.Content.encounter_pack(room, 43, "single", 0, 0, run.s.roster_version, run.s.combat_revision)
			var openings: Array = base.active
			var eligible_kinds: Array = [["wall"], ["absorber"], ["wall", "absorber"]][region - 2]
			var lead := openings.find_custom(func(e): return e.kind in eligible_kinds)
			if not check(lead >= 0, "patrol has a durable opening enemy"): continue
			run.s.node = int(room.id)
			run.s.floor = int(room.floor)
			run._begin_combat(room)
			var actual: Array = run.model.s.enemies
			for i in range(openings.size()):
				var raw: Dictionary = openings[i]
				var base_hp := ceili(int(raw.hp) * Model.MagazineBuild.hp_scale(raw, Model.MagazineBuild.HP_SCALE.normal))
				if region == 3 and raw.species == Model.Noble.LABOR: base_hp -= Model.Noble.PATROL_SERVANT_HP_REDUCTION
				var expected := base_hp + (region if i == lead else 0)
				check(int(actual[i].hp) == expected and int(actual[i].max_hp) == expected,
					"region %d floor %d front row HP at index %d follows the patrol budget" % [region + 1, room.floor, i])

func check_garden_pressure() -> void:
	for level in [0, 6]:
		var run := Live.new()
		run.profile.ascension = level
		run.start("single", 17, level, "balanced", 4, "work", true)
		run.begin_ascension()
		run.s.region = 2
		run.advance_departure(true)
		var rooms := run.choices().filter(func(room): return room.kind == "combat" and not room.get("elite", false))
		if not check(not rooms.is_empty() and run.enter(int(rooms.front().id)), "enter a garden patrol at ascension %d" % level): continue
		var m: Model = run.model
		var shooter: Dictionary = m.s.enemies.filter(func(e): return e.species == "pressure_toad").front()
		var expected := 9 if level == 0 else 7
		check(int(shooter.ranged_left) == 2 and int(shooter.ranged_rearm) == expected, "garden pressure entry has first and follow-up clocks")
		var old: Dictionary = JSON.parse_string(JSON.stringify(m.s))
		old.enemies.filter(func(e): return e.species == "pressure_toad").front().erase("ranged_rearm")
		check(Model.new().restore_state(old), "old patrol without a follow-up field still restores")
		var misplaced: Dictionary = JSON.parse_string(JSON.stringify(m.s))
		misplaced.encounter_id = 101
		check(not Model.Ranged.valid_state(misplaced), "garden rearm is rejected outside the garden")
		m._advance(1, true)
		check(Model.Ranged.active(m.s).is_empty(), "first pressure shell is still preparing on action one")
		m._advance(1, true)
		var active := Model.Ranged.active(m.s)
		if not check(active.size() == 1 and m.s.projectile_serial == 1, "first pressure shell launches on action two"): continue
		active[0].hp = 0
		m._advance(1, true)
		check(int(shooter.ranged_left) == expected, "the follow-up clock starts after recovery")
		var path := audit_output.path_join("garden_pressure_%d.json" % level)
		check(m.save_run(path) == OK, "save the combat model while the toad prepares")
		m = Model.new()
		if not check(m.restore_run(path), "restore the combat model with the follow-up timer"): continue
		m._advance(expected - 1, true)
		check(int(m.s.projectile_serial) == 1, "resumed patrol retains the full preparation time")
		m._advance(1, true)
		check(int(m.s.projectile_serial) == 2, "the resumed patrol can fire a second shell")

func check_independent_draw() -> void:
	var seeds := {}
	var openings := {}
	var example: Live
	for _attempt in 12:
		var fresh := Live.new()
		fresh.start("single", 17, 0, "balanced", 4, "work", true)
		check(fresh.advance_departure(true) and fresh.enter(int(fresh.choices()[0].id)), "enter the same first combat")
		var saved_seed: String = str(fresh.model.s.history[-2].detail.get("draw_seed", ""))
		check(saved_seed.is_valid_int(), "combat records an independent draw seed as an integer string")
		seeds[saved_seed] = true
		openings[JSON.stringify(fresh.model.s.magazine)] = true
		if example == null: example = fresh
		else:
			check(fresh.s.node == example.s.node and fresh.model.s.enemies == example.model.s.enemies, "independent draw preserves the matching map and formation")
			check(fresh.model.s.target_rng_state == example.model.s.target_rng_state, "independent draw leaves targeting on its own stream")
	check(seeds.size() > 1 and openings.size() > 1, "same map seed and node can have different opening orders")
	var replay := Live.new()
	var example_seed: String = example.model.s.history[-2].detail.draw_seed
	replay.draw_seed_for_replay = func() -> String: return example_seed
	replay.start("single", 17, 0, "balanced", 4, "work", true)
	check(replay.advance_departure(true) and replay.enter(int(replay.choices()[0].id)), "replay the recorded draw seed")
	check(replay.model.s.magazine == example.model.s.magazine and replay.model.s.draw == example.model.s.draw, "recorded draw seed reproduces magazine and reserve")
	var resumed = reopen(example, "independent_draw")
	if resumed != null:
		check(resumed.model.s.magazine == example.model.s.magazine and resumed.model.s.draw == example.model.s.draw, "resume keeps the remaining order")
		var rng_at_entry: String = resumed.model.s.rng_state
		check(resumed.model.reload_magazine() and resumed.model.s.rng_state == rng_at_entry, "normal reload does not sample a new shuffle")

func check_foundry_formation() -> void:
	var run := Live.new()
	run.start("single", 43, 0, "balanced", 4, "work", true)
	run.begin_ascension()
	run.s.region = 1
	run.advance_departure(true)
	var room: Dictionary = run.choices()[0]
	var preview := run.preview_encounter_formation(room, 2 if room.route == "duct" else 0)
	check(preview.active.size() == 3 and preview.reserve.size() == 1 and int(preview.total) == 4,
		"foundry map lists three machines and a single reserve")
	if not check(run.enter(int(room.id)), "enter the previewed foundry patrol"): return
	var state: Dictionary = run.model.s
	var entry := func(enemy: Dictionary) -> Array:
		return [enemy.species, int(enemy.hp), int(enemy.distance), int(enemy.lane)]
	check(preview.active.map(entry) == state.enemies.map(entry) and preview.reserve.map(entry) == state.reinforcements.map(entry),
		"foundry roster, HP, distance and lanes match the preview")
	check(int(state.encounter_total) == 4 and int(state.deployed) == 3, "foundry deployment counters reflect the new formation")
	var mold: Dictionary = state.enemies.filter(func(enemy): return enemy.species == "mold_worker").front()
	check(int(mold.hp) == 22 and int(mold.def) == 2, "the lead mold worker holds the concentrated HP budget")
	var shooter: Dictionary = state.enemies.filter(func(enemy): return enemy.species == "pressure_worker").front()
	check(int(shooter.ranged_left) == 2 and int(shooter.ranged_rearm) == run.Foundry.PRESSURE_REARM_ACTIONS,
		"pressure worker keeps first and follow-up preparation")
	var resumed := Model.new()
	var saved: Dictionary = JSON.parse_string(run.model.serialized_state())
	if check(resumed.restore_state(saved), "the active foundry combat state restores"):
		check(resumed.s.enemies.map(entry) == state.enemies.map(entry) and resumed.s.reinforcements.map(entry) == state.reinforcements.map(entry),
			"continuing an active foundry patrol retains the opening and reserve")

func check_full_deck_shuffle() -> void:
	var mixed_openings := 0
	var sample: Live
	for draw_seed in range(1, 13):
		var run := Live.new()
		run.start("single", 17, 0, "balanced", 4, "work", true)
		run.model.s.deck = ["basic_p2", "basic_p2", "basic_p2", "basic_p2", "basic_p3", "basic_p3",
			"pierce_p1", "pierce_p1", "precise_p1", "precise_p1", "bore", "bore", "arc", "arc"]
		run.draw_seed_for_replay = func() -> String: return str(draw_seed)
		if not check(run.advance_departure(true) and run.enter(int(run.choices()[0].id)), "enter a first fight with an owned mixed deck"): continue
		var state: Dictionary = run.model.s
		check(Model.Reserve.shuffles_all(state) and not Model.GrowthV2.prefers_special_draw(state), "production uses the whole shuffled deck")
		var entry: Dictionary = state.history[-2].detail
		check(int(entry.get("draw_shuffle_version", 0)) == Model.Reserve.SHUFFLE_VERSION and entry.draw_seed == str(draw_seed),
			"encounter log identifies both shuffle rules and draw seed")
		var raw := Model.new()
		raw.s = state.duplicate(true)
		raw.s.erase("growth_structure_version")
		raw.s.erase("reserve_version")
		raw.s.erase("draw_shuffle_version")
		raw.begin_encounter(1, str(draw_seed))
		check(state.magazine + state.draw == raw.s.hand + raw.s.draw, "opening keeps the sampled full-deck order")
		var owned: Array = state.magazine + state.draw + state.hand + state.discard
		owned.sort()
		var expected: Array = state.deck.duplicate()
		expected.sort()
		check(owned == expected, "shuffle conserves each physical ammunition card")
		var basic_count: int = state.magazine.filter(func(id): return Model.GrowthV2.is_basic(str(id))).size()
		if basic_count > 0 and basic_count < state.magazine.size(): mixed_openings += 1
		if sample == null: sample = run
	check(mixed_openings > 0, "mixed ownership produces magazines containing both basic and special rounds")
	if sample == null: return
	var resumed = reopen(sample, "full_deck_shuffle")
	if resumed != null:
		var original: Model = sample.model
		var reserve: Array = original.s.draw.duplicate()
		var unused: Array = original.s.magazine.duplicate()
		var seed_before: String = original.s.rng_state
		var expected := Model.MagazineTrial.take(reserve + unused, original.capacity(), Model.Content.slot_cost, Model.Content.anchor)
		check(original.reload_magazine() and resumed.model.reload_magazine(), "reload a mixed magazine before and after resume")
		check(original.s.magazine == expected.selected and original.s.draw == expected.remaining, "reload draws the reserve before returning unused rounds")
		check(original.s.magazine == resumed.model.s.magazine and original.s.draw == resumed.model.s.draw and original.s.rng_state == seed_before,
			"save and reload retain the sampled reserve order")
		var malformed: Dictionary = JSON.parse_string(original.serialized_state())
		malformed.draw_shuffle_version = 2
		check(not Model.new().restore_state(malformed), "unsupported shuffle versions are rejected")

func check_mixed_start() -> void:
	for gun in Model.Content.GUNS:
		var run := Live.new()
		run.start(gun, 17, 0, "balanced", 4, "work", true)
		var deck: Array = run.model.s.deck
		check(deck.size() == Model.MagazineBuild.start_deck(gun).size(), "mixed start preserves weapon ammunition budget " + gun)
		for id in ["pierce_p1", "precise_p1", "bore_starter", "arc_starter"]:
			check(deck.count(id) == 2, "each starting special is owned twice " + gun + "/" + id)
		var resumed = reopen(run, "mixed_start_" + gun)
		check(resumed != null and int(resumed.model.s.get("mixed_start_version", 0)) == 1, "mixed starting loadout can resume " + gun)
	for id in ["bore_starter", "arc_starter"]:
		var target: String = Model.Content.compressed_id(id)
		var temporary: String = Model.Content.field_id(id)
		check(not target.is_empty() and Model.Content.AMMO.has(target) and Model.Content.AMMO.has(temporary), "starting special supports permanent and field strengthening")
		check(Model.Content.compression_source(target) == id and Model.Content.compression_source(temporary) == id, "strengthened rounds retain their exact original identity")

func check_legacy_start_supply() -> void:
	var old := Live.new()
	old.start("single", 17, 0, "balanced", 4, "work", true)
	old.model.s.erase("mixed_start_version")
	old.model.s.deck = Model.MagazineBuild.start_deck("single")
	old.s.opening_reward_step = 0
	old.draw_seed_for_replay = func() -> String: return ""
	check(old.advance_departure(true) and old.enter(int(old.choices()[0].id)), "previous starting deck enters normally")
	if not check(fight(old).phase == "reward" and old.reward("skip") and old.opening_supply_ready(), "previous run retains its first supply"): return
	var restored = reopen(old, "legacy_first_supply")
	if restored == null: return
	check(restored.opening_supply_ready() and restored.open_field_shop() and restored.opening_supply_active(), "previous supply is still available after resume")
	check(restored.reward(str(restored.reward_options().front())) and restored.s.phase == "map", "previous supply claim remains usable")

func check_shop_workshop_roles() -> void:
	var paid := Live.new()
	if check(paid.restore(MID_SHOPS.rivet2), "legacy paid service fixture restores"):
		paid._stock_shop(paid.node())
		var row: int = paid.s.offers.find_custom(func(o): return o.get("upgrade", false))
		if check(row >= 0 and paid.buy(row), "legacy map can still buy its upgrade"):
			var funds: int = paid.s.credits
			var part: String = paid.s.offers[row].id
			paid.s.map_version = 5
			paid = reopen(paid, "map5_already_paid_upgrade")
			if paid != null:
				check(int(paid.s.credits) == funds and paid.s.offers[row].sold and Live.PartTuning.shop_upgraded(paid.model.s, part), "map 5 load preserves paid service without refund or duplicate gain")
	var c := Live.new()
	if not check(c.restore(MID_SHOPS.rivet2), "role fixture restores earned midgame shop"): return
	c.s.map_version = 5
	c.s.credits = 999 # Command coverage; journey measurements never grant test credits.
	c._stock_shop(c.node())
	check(c.s.offers.size() == 3 and not c.s.offers.any(func(o): return o.get("upgrade", false)), "map 5 shop sells ammo, new part and response rounds")
	check(c.s.offers[1].type == "part" and not c.s.parts.has(c.s.offers[1].id), "map 5 keeps a genuine new part")
	var old_wallet: int = c.s.credits
	var stale := {"id": "lens", "type": "part", "upgrade": true, "price": c.charge(20), "sold": false}
	check(not c._buy_upgrade(stale) and int(c.s.credits) == old_wallet, "map 5 rejects old upgrade command without spending")
	check(c.reroll() and not c.s.offers.any(func(o): return o.get("upgrade", false)), "reroll cannot bring back workshop services")
	c = reopen(c, "map5_shop")
	if c == null: return
	var ordinary: Array = c.s.offers.duplicate(true)
	c.s.offers[0] = stale
	c = reopen(c, "map5_stale_service")
	if c == null: return
	check(c.s.offers.size() == 3 and c.s.offers[0].type == "ammo" and not c.s.offers.any(func(o): return o.get("upgrade", false)), "load replaces only the unbought legacy service")
	check(c.s.offers[1] == ordinary[1] and c.s.offers[2] == ordinary[2], "load preserves other stock and receipts")
	c = reopen(c, "map5_migrated_shop")
	if c == null: return
	check(c.buy(1), "new acquisition remains purchasable after migration")
	c = reopen(c, "map5_purchased_part")
	if c == null: return
	check(c.leave(), "leave modern shop")
	c.s.shopless_wins = c.Economy.FIELD_SHOP_WINS
	check(c.open_field_shop() and not c.s.offers.any(func(o): return o.get("upgrade", false)), "field terminal also excludes upgrades")
	c.s.offers.append(stale.duplicate(true))
	c = reopen(c, "map5_stale_field_service")
	if c == null: return
	check(c.s.offers.size() == 2 and not c.s.offers.any(func(o): return o.get("upgrade", false)), "field migration preserves both acquisition rows")
	c = reopen(c, "map5_field_terminal")
	if c == null: return
	check(c.leave(), "leave modern field terminal")
	var rooms: Array = c.current_nodes()
	var target: Dictionary = rooms.filter(func(n): return n.get("workshop", false))[0]
	var parent: Dictionary = rooms.filter(func(n): return n.next.has(target.id))[0]
	var path: Array = [parent.id]
	var walk: Dictionary = parent
	while int(walk.floor) > 1:
		walk = rooms.filter(func(n): return n.next.has(walk.id))[0]
		path.push_front(walk.id)
	c.s.node = parent.id
	c.s.floor = parent.floor
	c.s.visited = c.s.visited.filter(func(id): return int(id) / 10000 < int(c.s.region)) + path
	check(c.enter(int(target.id)), "enter guaranteed modern workshop")
	var options: Array = c.workshop_part_options()
	if check(not options.is_empty(), "owned build has a workshop upgrade"):
		var before: int = c.s.credits
		check(c.resolve("part_tune", str(options[0])) and int(c.s.credits) == before, "same upgrade is a free workshop work")
		reopen(c, "map5_workshop_upgrade")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/reward_flow_production/"): quit(2); return
	audit_output = OS.get_environment("QA_OUTPUT_DIR")
	check_shop_workshop_roles()
	check_independent_draw()
	check_full_deck_shuffle()
	check_foundry_formation()
	check_mixed_start()
	check_legacy_start_supply()
	var c := Live.new()
	c.draw_seed_for_replay = func() -> String: return ""
	c.start("single", 17, 0, "balanced", 4, "work", true)
	check(c.advance_departure(true) and c.credit_rewards and c.s.credits == 12, "production starts the approved reward flow")
	check(c.enter(int(c.choices()[0].id)), "legal first fight")
	var first := fight(c)
	var receipt := c.combat_credit_receipt()
	if not check(first.phase == "reward" and receipt.get("summary_only", false), "live first victory has the new result"): quit(1); return
	var wallet: int = int(c.s.credits)
	check(c.reward_options().is_empty() and c.part_rewards().is_empty() and not c.reward("credits"), "normal settlement has no duplicate rewards")
	c = reopen(c, "first_receipt")
	if c == null: quit(1); return
	check_log_export(c)
	c.sync_combat()
	check(c.s.credits == wallet and JSON.parse_string(JSON.stringify(c.combat_credit_receipt())) == JSON.parse_string(JSON.stringify(receipt)), "resume does not repay or lose receipt")
	check(c.reward("skip") and c.s.phase == "map" and not c.opening_supply_ready(), "mixed start goes directly from settlement to map")
	c = reopen(c, "mixed_first_map")
	if c == null: quit(1); return
	check(not c.opening_supply_ready() and int(c.s.opening_reward_step) == 2, "mixed start does not reissue the previous supply after resume")
	check(c.enter(int(c.choices()[0].id)), "second legal fight")
	var second := fight(c)
	if not check(second.phase == "reward" and c.reward("skip"), "second victory finishes with credits"): quit(1); return
	check(c.first_supply_terminal() and c.open_field_shop(), "first part terminal opens after two victories")
	c = reopen(c, "first_terminal")
	if c == null: quit(1); return
	check(c.early_terminal_open and c.first_supply_terminal() and c.field_shop_active(), "first terminal state survives reload")
	var slot: int = c.s.offers.find_custom(func(offer): return offer.type == "part")
	check(c.s.offers.size() == 3 and c.s.offers.all(func(offer): return offer.type == "part") and c.s.offers.any(func(offer): return offer.id == "magazine_tail"),
		"first terminal offers two specialties and a general part")
	check(slot >= 0 and c.buy(slot), "first part can be bought using the actual winnings")
	check(not c.buy((slot + 1) % 3), "first terminal allows a single specialization purchase")
	c = reopen(c, "first_terminal_bought")
	if c == null: quit(1); return
	check(c.leave() and not c.first_supply_terminal(), "first terminal is not offered again")
	check(reopen(c, "first_terminal_left") != null, "continuation after early terminal")
	for sample in MID_SHOPS:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MID_SHOPS[sample]))
		var branch := Live.new()
		if not check(branch.restore_state(data), "earned old shop upgrades to live flow " + sample): continue
		var part_slot := 0 if branch.field_shop_active() else 1
		if branch.field_shop_active(): branch._set_midgame_stock(0, 1)
		else: branch._stock_shop(branch.node())
		if not check(reopen(branch, sample + "_stock") != null, "new shop stock is save valid"): continue
		var upgrade_slot: int = branch.s.offers.find_custom(func(o): return o.get("upgrade", false))
		var bundle_slot: int = branch.s.offers.find_custom(func(o): return o.has("rounds"))
		var new_part: Dictionary = branch.s.offers[part_slot]
		check(new_part.type == "part" and not new_part.get("upgrade", false) and not branch.s.parts.has(new_part.id), "midgame keeps a real unowned part " + sample)
		var alternate := Live.new()
		if check(alternate.restore(audit_output.path_join(sample + "_stock.json")), "new-part alternative uses the same save"):
			var wallet_before: int = alternate.s.credits
			check(alternate.buy(part_slot) and alternate.s.parts.has(new_part.id) and alternate.s.credits == wallet_before - int(new_part.price), "new part is actually purchasable " + sample)
			check(reopen(alternate, sample + "_new_part") != null, "new part purchase persists")
		var cost: int = int(branch.s.offers[upgrade_slot].price) + int(branch.s.offers[bundle_slot].price)
		if int(branch.s.credits) >= cost and not branch.field_shop_active():
			check(branch.buy(upgrade_slot) and branch.buy(bundle_slot), "live midgame purchases " + sample)
		else:
			check(branch.buy(bundle_slot), "live midgame response bundle " + sample)
		check(reopen(branch, sample + "_bought") != null, "midgame purchase restores")
		check(branch.leave() and branch.s.offers.is_empty(), "leaving discards the previous region's stock " + sample)
		check(reopen(branch, sample + "_left") != null, "continuation after middle shop restores")
	var old_map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(audit_output.path_join("first_terminal_left.json")))
	var old_shop: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(audit_output.path_join("rivet3_stock.json")))
	old_map.campaign.offers = old_shop.campaign.offers.duplicate(true)
	var stale := Live.new()
	var old_wallet: int = old_map.campaign.credits
	check(stale.restore_state(old_map) and stale.s.offers.is_empty() and stale.s.credits == old_wallet, "old continuation ignores expired stock without altering credits")
	old_map.campaign.offers = 1
	check(not Live.new().restore_state(old_map), "malformed stock is still rejected")
	var before := Flow.new()
	check(play_resupply_win(before), "isolate a legal old-format pending receipt")
	before.normalize_for_save()
	var data := {"campaign": before.s.duplicate(true), "combat": JSON.parse_string(before.model.serialized_state()), "profile": before.profile.duplicate(true)}
	var already_paid := Live.new()
	check(already_paid.restore_state(data) and already_paid.s.credits == before.s.credits, "already paid comparison receipt is not granted again")
	data.campaign.credits -= before.payout.total
	data.campaign.log = data.campaign.log.filter(func(event): return event.action != "combat_payout")
	var migrated := Live.new()
	check(migrated.restore_state(data) and migrated.s.credits == before.s.credits and migrated.combat_credit_receipt().total == 4, "an old pending normal victory receives one correct payout")
	check(reopen(migrated, "migrated_receipt") != null, "migrated normal receipt persists")
	check_noble_patrol()
	check_late_patrol_health()
	check_garden_pressure()
	print("REWARD FLOW PRODUCTION checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
