extends "res://tests/credit_reward_compare.gd"
## A fresh production run, then paid alternatives from the same region-two save.
## Public next-volley policy only. A loss is a measurement, not a failed assertion.
const Live = preload("res://redesign/live_campaign.gd")
const PART_ORDER := ["third_striker", "lens", "magazine_tail", "opening", "capacitor", "support_link", "reload_vent", "rammer", "breaker", "executioner", "radiator"]
var output := ""
var arm := "prefix"
var rows: Array = []
var transactions: Array = []
var milestones := {}
var route: Array = []
var seed_value := 17
var gun := "single"
var fork_parts: Array = []

func status(c) -> Dictionary:
	return {"region": int(c.s.region) + 1, "floor": int(c.s.floor), "node": int(c.s.node), "phase": c.s.phase,
		"credits": int(c.s.credits), "parts": c.equipped_parts(), "owned": c.s.parts.duplicate(),
		"deck": c.model.s.deck.duplicate(), "mastery": c.model.s.get("mastery", {}).duplicate(true),
		"upgrades": c.model.s.get("shop_upgraded_parts", []).duplicate(), "striker": Live.PartTuning.StrikerUpgrade.upgraded(c.model.s)}

func receipt(c, action: String, before: int, detail = {}) -> void:
	transactions.append({"region": int(c.s.region) + 1, "floor": c.s.floor, "node": c.s.node,
		"action": action, "before": before, "after": int(c.s.credits), "detail": detail})

func checkpoint(c, label: String):
	var path := output.path_join(label + ".json")
	if not check(c.save(path) == OK, "save " + label): return null
	var copy := Live.new()
	if not check(copy.restore(path), "restore " + label): return null
	copy.draw_seed_for_replay = c.draw_seed_for_replay
	if not check(JSON.parse_string(JSON.stringify(status(copy))) == JSON.parse_string(JSON.stringify(status(c))), "loadout and wallet survive " + label): return null
	return copy

func selected_room(c) -> Dictionary:
	var choices: Array = c.choices()
	choices.sort_custom(func(a, b):
		var weights := {"shop": 0, "combat": 1, "supply": 2, "event": 3, "boss": 5}
		var left: int = weights.get(a.kind, 4) + 3 * int(a.get("elite", false))
		var right: int = weights.get(b.kind, 4) + 3 * int(b.get("elite", false))
		return int(a.id) < int(b.id) if left == right else left < right)
	return choices.front() if not choices.is_empty() else {}

func spare(c, id: String) -> String:
	if c.can_acquire_ammo(id): return ""
	var basics: Array = c.replaceable_basics()
	basics.sort_custom(func(a, b): return int(Live.Ammo.AMMO[a].dmg) < int(Live.Ammo.AMMO[b].dmg))
	return str(basics.front()) if not basics.is_empty() else ""

func round_choice(c, options: Array) -> String:
	if c.first_ammo_reward():
		for id in ["pierce_p2", "precise_p2", "bore"]:
			if options.has(id): return id
	var best := ""
	var rank := -100
	for value in options:
		var id := str(value)
		if not Live.Ammo.AMMO.has(id) or Live.Ammo.is_temporary(id): continue
		var removed := spare(c, id)
		if not c.can_acquire_ammo(id, removed): continue
		var family := Live.Ammo.source_id(id)
		var spec: Dictionary = Live.Ammo.AMMO[id]
		var score := 4 * int(Live.Ammo.is_compressed(id)) + int(spec.dmg) + 2 * int(family in ["pierce", "arc", "bypass"])
		score -= 3 * c.model.s.deck.count(id)
		if not Live.Ammo.is_attack(id): score = 3 if c.model.s.deck.count(id) == 0 else -10
		if score > rank: best = id; rank = score
	return best

func part_choice(c, ids: Array) -> String:
	for id in PART_ORDER + ids:
		if not ids.has(id) or c.s.parts.has(id) or Live.Ammo.DRIVE_PARTS.has(id): continue
		if Live.Ammo.valid_part_set(str(c.s.gun), c.equipped_parts() + [id], c.model.s): return str(id)
	return ""

func retention(c, id: String) -> int:
	# Preserve the current engine. An unrelated new item is not automatically
	# better; trade out a dormant condition before an upgraded damage source.
	if id == "sequencer" and not c.model.s.deck.any(func(round_id): return Live.Ammo.source_id(str(round_id)) in ["charge", "charge_hot", "charge_keep"]): return 0
	if id in ["coil", "igniter"] and not Live.Ammo.has_incendiary_round(c.model.s): return 0
	if id == "lens": return 100 if c.model.s.deck.any(func(round_id): return int(Live.Ammo.AMMO[round_id].pen) > 0) else 0
	if id == "third_striker": return 100
	if id == "opening": return 80
	if id == "tag_hot_mult": return 55
	if id == "igniter": return 60
	return 20

func reward_step(c) -> bool:
	var before: int = c.s.credits
	if not c.combat_credit_receipt().is_empty(): return check(c.reward("skip"), "close paid receipt")
	var part := part_choice(c, c.part_rewards()) if c.equipped_parts().size() < 5 else ""
	var id := part if not part.is_empty() else round_choice(c, c.reward_options())
	var removed := spare(c, id) if part.is_empty() and not c.first_ammo_reward() else ""
	if id.is_empty(): id = "skip"
	var offers := {"parts": c.part_rewards(), "ammo": c.reward_options()}
	if not check(c.reward(id, removed), "claim legal reward " + id): return false
	receipt(c, "free_reward", before, {"id": id, "removed": removed, "offered": offers})
	return true

func purchase(c, index: int) -> bool:
	var offer: Dictionary = c.s.offers[index].duplicate(true)
	var before: int = c.s.credits
	var old: Array = c.equipped_parts()
	var removed := spare(c, str(offer.id)) if offer.type == "ammo" and not offer.has("rounds") else ""
	if not check(c.buy(index, removed), "legal advertised purchase " + str(offer)): return false
	if offer.type == "part" and not offer.get("upgrade", false) and not c.is_equipped(offer.id):
		var outgoing := ""
		for id in old:
			if outgoing.is_empty() or retention(c, str(id)) < retention(c, outgoing): outgoing = str(id)
		if not check(not outgoing.is_empty() and c.replace_part(outgoing, offer.id), "replace one existing slot"): return false
	receipt(c, "purchase", before, {"offer": offer, "removed": removed, "old_parts": old, "new_parts": c.equipped_parts()})
	return true

func shop_step(c) -> bool:
	var offers: Array = c.s.offers.duplicate(true)
	var desired := -1
	if arm in ["prefix", "build"]:
		var part := part_choice(c, offers.filter(func(o): return o.type == "part").map(func(o): return o.id))
		desired = offers.find_custom(func(o): return o.type == "part" and o.id == part) if not part.is_empty() else -1
		if arm == "build" and desired < 0:
			desired = offers.find_custom(func(o): return o.get("upgrade", false) and not o.sold)
			if desired < 0: desired = offers.find_custom(func(o): return o.type == "ammo" and o.has("rounds") and not o.sold)
	elif arm == "upgrade":
		desired = offers.find_custom(func(o): return o.type == "part" and o.get("upgrade", false) and not o.sold)
	elif arm == "swap":
		desired = offers.find_custom(func(o): return (o.type == "part" and not o.get("upgrade", false) and not o.sold
			and not c.s.parts.has(o.id) and (o.has("intel") or c.equipped_parts().size() < 5)))
	elif arm == "bundle":
		desired = offers.find_custom(func(o): return o.type == "ammo" and o.has("rounds") and not o.sold)
		if desired < 0:
			var id := round_choice(c, offers.filter(func(o): return o.type == "ammo").map(func(o): return o.id))
			desired = offers.find_custom(func(o): return o.type == "ammo" and o.id == id) if not id.is_empty() else -1
	if desired >= 0:
		var offer: Dictionary = c.s.offers[desired]
		var legal: bool = (not offer.has("rounds") or not c.shop_bundle_sources(offer).is_empty())
		if offer.type == "ammo" and not offer.has("rounds"): legal = c.can_acquire_ammo(str(offer.id), spare(c, str(offer.id)))
		if int(c.s.credits) >= int(offer.price) and legal:
			if not purchase(c, desired): return false
		else: receipt(c, "unavailable_purchase", int(c.s.credits), offer)
	if arm == "swap" and not c.field_shop_active():
		# Keep the fork's engine for a later offensive fight; only spare acquisitions
		# are sold. Sale income must not silently replace a damage upgrade's value.
		for id in c.s.parts.duplicate():
			if fork_parts.has(id) or c.is_equipped(str(id)) or not c.can_sell_part(str(id)): continue
			var before: int = c.s.credits
			if not check(c.sell_part(str(id)), "sell stored outgoing part"): return false
			receipt(c, "sale", before, id)
			break
	var kit := OS.get_environment("QA_KIT")
	if c.can_buy_boss_supply(kit):
		var before: int = c.s.credits
		if not check(c.buy_boss_supply(kit), "buy available boss preparation at the actual price"): return false
		receipt(c, "boss_supply", before, kit)
	receipt(c, "shop_close", int(c.s.credits), {"offers": offers, "equipped": c.equipped_parts()})
	if not check(c.leave(), "leave paid shop"): return false
	return true

func fight_step(c) -> bool:
	var m: Model = c.model
	var before := status(c)
	var start_turn: int = m.s.turns
	var start_shots: int = m.s.shots
	var actions: Array = []
	var counts := {"reload": 0, "cool": 0, "forced": 0, "supply": 0, "eject": 0, "intercepts": 0, "tool": 0}
	var minimum := 10000
	var plan: Array = []
	var visible := {}
	if OS.get_environment("QA_ASSISTED") == "1":
		var probe := Model.new()
		probe.s = Model.simulation_state(m.s)
		var supplies := 0
		for step in range(400):
			if probe.s.phase != "ready": break
			var action := pick_action(probe)
			supplies += int(action.kind == "supply")
			if not act(probe, action): break
		visible = {"phase": probe.s.phase, "supply": supplies, "turns": int(probe.s.turns) - start_turn}
		if probe.s.phase == "lost":
			plan = Search.new().ranged(Model.simulation_state(m.s), 24, 85, true)
			print("JOURNEY SEARCH ", seed_value, "/", arm, " ", int(c.s.region) + 1, "/", c.s.floor, " path=", plan.size())
	var used_search := not plan.is_empty()
	for step in range(400):
		if c.s.phase != "combat": break
		var planned: Dictionary = plan.pop_front() if not plan.is_empty() else {}
		var action := pick_action(m) if planned.is_empty() else {"kind": "supply" if planned.action == "emergency" else str(planned.action), "rounds": planned.get("rounds", 0)}
		action.magazine = m.s.magazine.duplicate()
		action.heat = m.s.heat
		if not check(act(m, action) if planned.is_empty() else planned_action(m, planned), "legal combat input"): return false
		if action.kind == "fire":
			var detail: Dictionary = m.s.history.back().detail
			action.fired = detail.get("results", []).map(func(r): return r.id)
			counts.forced += int(not detail.get("forced_cooling", {}).is_empty())
			counts.intercepts += detail.get("results", []).filter(func(r): return r.get("intercept", false)).size()
		else: counts[action.kind] += 1
		for enemy in m.s.enemies:
			if int(enemy.hp) > 0: minimum = mini(minimum, int(enemy.distance))
		actions.append(action)
		c.sync_combat()
	var payout: Dictionary = c.combat_credit_receipt().duplicate(true)
	if not payout.is_empty(): check(int(c.s.credits) == int(before.credits) + int(payout.total), "receipt matches actual wallet")
	rows.append({"before": before, "name": c.node().name, "kind": "boss" if c.node().kind == "boss" else "elite" if c.node().get("elite", false) else "normal",
		"phase": c.s.phase, "shots": int(m.s.shots) - start_shots, "turns": int(m.s.turns) - start_turn,
		"counts": counts, "payout": payout, "remaining": Model.Reserve.remaining(m.s), "minimum_distance": minimum,
		"actions": actions, "loss": m.s.get("loss_reason", ""), "end_enemies": m.s.enemies})
	rows.back().merge({"used_search": used_search, "visible": visible})
	print("JOURNEY FIGHT ", seed_value, "/", arm, " ", int(c.s.region) + 1, "/", c.s.floor, " ", c.s.phase,
		" shots=", rows.back().shots, " emergency=", counts.supply, " credits=", c.s.credits)
	return c.s.phase == "reward"

func journey(c, stop_region: int) -> Dictionary:
	for step in range(260):
		if stop_region > 0 and int(c.s.region) + 1 == stop_region and int(c.s.floor) == 0: break
		match str(c.s.phase):
			"map":
				if c.field_shop_ready():
					if not check(c.open_field_shop(), "open reachable field supply"): break
					continue
				var room := selected_room(c)
				if arm == "swap" and room.get("kind") == "boss" and fork_parts.all(func(id): return c.s.parts.has(id)) and c.equipped_parts() != fork_parts:
					var before: int = c.s.credits
					if not check(c.equip("none"), "clear situational mount before the boss"): break
					for id in fork_parts:
						if not check(c.equip(str(id)), "restore owned offensive part"): break
					receipt(c, "restore_boss_mount", before, fork_parts.duplicate())
				if room.is_empty() or not check(c.enter(int(room.id)), "enter public route"): break
				route.append(int(room.id))
			"combat":
				if c.node().kind == "boss" and int(c.s.region) == 4: milestones.before_final = status(c)
				if not fight_step(c): break
			"reward":
				if not reward_step(c): break
			"gate":
				var choice := "mastery_basic" if c.gate_options().has("mastery_basic") else "mastery" if c.gate_options().has("mastery") else "skip"
				if not check(c.gate(choice), "gate growth " + choice): break
				if arm in ["prefix", "build"]:
					var id: String = c.gate_part_offer()
					if not Live.Ammo.DRIVE_PARTS.has(id) and c.can_buy_gate_part(id):
						var prior: int = c.s.credits
						if not check(c.buy_gate_part(id), "first gate ordinary part"): break
						receipt(c, "gate_part", prior, id)
				if not check(c.depart_gate(), "depart completed gate"): break
				milestones["entry_r%d" % (int(c.s.region) + 1)] = status(c)
			"shop":
				if not shop_step(c): break
			"supply", "event", "bypass":
				if c.s.phase in ["supply", "event"] and not check(c.resolve("skip"), "skip optional service"): break
				if not check(c.leave(), "leave optional place"): break
			"won":
				if c.restoration_pending(): check(c.restore_supply(), "restore normal supply")
				break
			_: break
		if c.s.phase not in ["combat", "lost"]:
			var copy = checkpoint(c, "continuation")
			if copy == null: break
			c = copy
		await process_frame
	milestones.end = status(c)
	return {"end": status(c), "completed": c.s.phase == "won", "battles": rows.duplicate(true),
		"transactions": transactions.duplicate(true), "milestones": milestones.duplicate(true), "route": route.duplicate(), "failures": failures.duplicate()}

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/live_economy_20261118/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	seed_value = int(OS.get_environment("QA_SEED"))
	if seed_value == 0: seed_value = 17
	gun = OS.get_environment("QA_GUN")
	if gun.is_empty(): gun = "single"
	arm = OS.get_environment("QA_ARM")
	if arm.is_empty(): arm = "prefix"
	var c := Live.new()
	c.draw_seed_for_replay = func() -> String: return ""
	if arm in ["prefix", "build"]:
		c.start(gun, seed_value, 0, "balanced", 4, "work", true)
		c.begin_ascension()
		check(c.advance_departure(true), "fresh production departure")
	else:
		if not check(c.restore(OS.get_environment("QA_SOURCE")), "same naturally earned region-two save"):
			quit(2); return
		fork_parts = c.equipped_parts()
	milestones.start = status(c)
	var target := 2 if arm == "prefix" else 4 if arm == "build" else 0
	var result: Dictionary = await journey(c, target)
	if target > 0 and int(result.end.region) == target and int(result.end.floor) == 0:
		# journey returns state through its checkpoint; keep every in-memory flow field.
		c = Live.new()
		if check(c.restore(output.path_join("continuation.json")), "reload earned fork"): check(c.save(output.path_join("fork.json")) == OK, "write paired fork")
	result.merge({"seed": seed_value, "gun": gun, "outfit": "work", "arm": arm, "battle_policy": "public next volley; pressure interception, no future draw search",
		"draw_policy": "node-seeded QA replay",
		"route_policy": "shop, normal combat, supply, event, elite; ascending node id", "fork_parts": fork_parts,
		"assisted": OS.get_environment("QA_ASSISTED") == "1", "boss_kit": OS.get_environment("QA_KIT")})
	FileAccess.open(output.path_join("audit.json"), FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("LIVE ECONOMY JOURNEY ", gun, "/", seed_value, "/", arm, " ", result.end, " checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
