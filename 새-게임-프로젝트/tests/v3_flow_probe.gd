extends SceneTree
## Probe (2026-11-28, 탄환 v3 후속 점검, docs/direction/ammo-v3-followup.md): walk fresh v3 runs (fights
## won by weakening enemies) and log when rounds and parts are offered and taken — rewards, salvage,
## 탄약고, 공방 (growth / refit / remove / part ★), shop — with the special pile against its 탄띠 cap.
## Policy: take the first ammo (swap the weakest special when the pile is full), the first part,
## grow a round at the 공방, buy the first affordable round. QA_GUNS / QA_SEEDS select runs.
const Content = preload("res://redesign/content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
var region_stats := {}
var part_seen := {}

func bump(region: int, key: String, amount: int = 1) -> void:
	if not region_stats.has(region): region_stats[region] = {}
	region_stats[region][key] = int(region_stats[region].get(key, 0)) + amount

func specials(c) -> Array:
	return c.model.s.deck.filter(func(id): return not SpecialHand.is_basic(str(id)))

func fight(c) -> void:
	var m = c.model
	# Enemy traits per region (which v3 card answers the region): armor, speed, shields, special actions.
	var region := int(c.s.region)
	bump(region, "fights")
	if m.s.enemies.size() >= 4: bump(region, "crowd_fights")
	for e in m.s.enemies:
		bump(region, "enemies")
		bump(region, "enemy_hp", int(e.max_hp))
		if int(e.get("def", 0)) > 0: bump(region, "armored")
		if int(e.get("speed", 0)) >= 2: bump(region, "fast")
		if int(e.get("barrier", 0)) > 0 or int(e.get("shield", 0)) > 0: bump(region, "shielded")
		if e.has("charge_max") or e.has("prepare") or e.has("support") or str(e.get("kind", "")) in ["ranged", "gunner", "sniper"]: bump(region, "special_actor")
	for e in m.s.enemies: e.hp = 1
	for step in range(400):
		if m.s.phase != "ready": break
		if SpecialHand.pending(m.s):
			SpecialHand.deal(m.s, m.capacity()); SpecialHand.auto_place(m.s); SpecialHand.complete(m.s); continue
		for e in m.s.enemies: e.hp = mini(int(e.hp), 1)
		m.s.fire_heat_trial.rounds = 99
		if not m.fire():
			if not m.reload_magazine(): m.emergency_resupply()
	c.sync_combat()

func take_ammo(c, id: String, region: int, where: String) -> bool:
	if c.can_acquire_ammo(id, ""):
		bump(region, where + "_take")
		return true if where == "shop" else c.reward(id) if where == "reward" else c.resolve("ammo", id)
	for owned in specials(c):
		if c.can_acquire_ammo(id, str(owned)):
			bump(region, where + "_swap")
			return c.reward(id, str(owned)) if where == "reward" else c.resolve("ammo", id, str(owned))
	return false

func walk(gun: String, seed_value: int) -> String:
	var c = preload("res://redesign/live_campaign.gd").new()
	c.start(gun, seed_value, 0, "balanced", preload("res://redesign/campaign_content.gd").RouteMap.VERSION, "work", true)
	c.begin_ascension()
	c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(false)
	var last_region := -1
	for iteration in range(500):
		var region := int(c.s.region)
		if region != last_region:
			last_region = region
			bump(region, "runs")
			bump(region, "specials_at_start", specials(c).size())
			bump(region, "cap", c.special_capacity())
			bump(region, "credits_at_start", int(c.s.credits))
		match str(c.s.phase):
			"map":
				var choices: Array = c.choices()
				if choices.is_empty(): return "stuck map"
				var pick: Dictionary = choices[(iteration * 7 + seed_value) % choices.size()]
				bump(region, "node_" + str(pick.kind) + ("_elite" if bool(pick.get("elite", false)) else "") + ("_workshop" if bool(pick.get("workshop", false)) else ""))
				if not c.enter(int(pick.id)): return "enter refused %s" % str(pick.kind)
				c.sync_combat()
			"combat": fight(c)
			"reward":
				var ammo: Array = c.reward_options()
				var parts: Array = c.part_rewards()
				for p in parts: part_seen[str(p)] = int(part_seen.get(str(p), 0)) + 1
				if not ammo.is_empty(): bump(region, "reward_ammo_offer")
				if not parts.is_empty(): bump(region, "reward_part_offer")
				if c.salvage_card().has("id"): bump(region, "salvage_offer")
				# 희귀 카드 (ammo_v3 4): count the offers and take one when shown, so the walks fire them.
				var rares: Array = ammo.filter(func(id): return AmmoV3.RARE.has(str(id)))
				# QA_POLICY=parts (2026-12-01, 파츠 등장 시점): take a part whenever one is offered, to see
				# when a run can first hold one; PART lines give region, floor and the room.
				if OS.get_environment("QA_POLICY") == "parts" and not parts.is_empty() and c.reward(str(parts[0])):
					print("PART %s %d take r%d f%d %s%s %s" % [c.s.gun, seed_value, region + 1, int(c.s.floor), str(c.node().kind), " elite" if bool(c.node().get("elite", false)) else "", str(parts[0])])
					bump(region, "part_take"); continue
				if not rares.is_empty():
					bump(region, "rare_offer_" + ("boss" if c.boss_loot() else "elite"))
					if take_ammo(c, str(rares[0]), region, "reward"):
						bump(region, "rare_take"); continue
				if not parts.is_empty() and c.reward(str(parts[0])):
					bump(region, "part_take"); continue
				if not ammo.is_empty() and take_ammo(c, str(ammo[0]), region, "reward"): continue
				if not c.reward("credits") and not c.reward("skip"): return "reward refused"
			"shop":
				var bought := false
				for i in range(c.s.offers.size()):
					var offer: Dictionary = c.s.offers[i]
					if offer.type == "part": part_seen[str(offer.id)] = int(part_seen.get(str(offer.id), 0)) + 1
					bump(region, "shop_" + str(offer.type))
					if OS.get_environment("QA_POLICY") == "parts" and offer.type == "part" and not offer.sold:
						var afford := int(c.s.credits) >= int(offer.price)
						print("PART %s %d shop r%d f%d price=%d credits=%d %s %s" % [c.s.gun, seed_value, region + 1, int(c.s.floor), int(offer.price), int(c.s.credits), "buy" if afford else "short", str(offer.id)])
						if afford and c.buy(i): bump(region, "part_buy"); continue
					if not bought and offer.type != "part" and not offer.sold and int(c.s.credits) >= int(offer.price) and c.can_acquire_ammo(str(offer.id)):
						if c.buy(i): bought = true; bump(region, "shop_buy")
				c.leave()
			"supply":
				if bool(c.node().get("workshop", false)):
					bump(region, "workshop_visit")
					var growable: Array = c.growable_ammo_ids().filter(func(id): return not SpecialHand.is_basic(str(id)))
					bump(region, "workshop_growable", growable.size())
					bump(region, "workshop_refit_options", c.workshop_ammo_options().size())
					bump(region, "workshop_part_options", c.workshop_part_options().size())
					if not growable.is_empty() and c.resolve("grow_ammo", str(growable[0])): bump(region, "workshop_grow")
					elif not c.workshop_part_options().is_empty() and c.resolve("part_tune", str(c.workshop_part_options()[0])): bump(region, "workshop_star")
					else: c.resolve("skip")
				else:
					bump(region, "supply_visit")
					var ammo: Array = c.reward_options()
					bump(region, "supply_options", ammo.size())
					if ammo.is_empty() or not take_ammo(c, str(ammo[0]), region, "supply"): c.resolve("skip")
				c.leave()
			"event":
				bump(region, "event")
				c.resolve("skip"); c.leave()
			"bypass": c.leave()
			"gate":
				bump(region, "gate")
				var options: Array = c.gate_options()
				# Prefer a 계열 숙련 card, so the walks take the gate's v3 mastery path.
				var masteries: Array = options.filter(func(id): return str(id).begins_with("v3m_"))
				if not masteries.is_empty(): bump(region, "gate_mastery")
				c.gate(str(masteries[0]) if not masteries.is_empty() else str(options[0]) if not options.is_empty() else "skip")
				if not c.depart_gate():
					c.gate("skip"); c.depart_gate()
			"won", "lost":
				bump(region, "specials_at_end", specials(c).size())
				print("MASTERY %s %d %s rares=%s" % [gun, seed_value, str(c.model.s.get("v3_mastery", {})), str(c.model.s.deck.filter(func(id): return AmmoV3.RARE.has(str(id))))])
				if str(c.s.phase) == "lost":
					var left: Array = c.model.s.enemies.filter(func(e): return int(e.hp) > 0).map(func(e): return "%s hp%d d%d" % [e.name, int(e.hp), int(e.get("distance", 0))])
					print("LOSS %s %d floor=%d node=%s enemies=%s deck=%s msg=%s cmsg=%s hist=%s" % [gun, seed_value, int(c.s.floor), str(c.node().get("name", "")), str(left), str(specials(c)), str(c.model.s.get("message", "")), str(c.s.get("message", "")), str(c.model.s.get("history", []).slice(-3).map(func(h): return str(h.get("text", h.get("kind", ""))).left(80)))])
				return "%s region=%d parts=%d specials=%d grown=%d" % [c.s.phase, region + 1, c.s.parts.size(), specials(c).size(), specials(c).filter(func(id): return Content.Growth.level(str(id), Content.AMMO) > 0).size()]
			_: return "phase " + str(c.s.phase)
	return "ran out at %s region=%d" % [c.s.phase, int(c.s.region) + 1]

func _initialize() -> void:
	var guns := OS.get_environment("QA_GUNS").split(",") if not OS.get_environment("QA_GUNS").is_empty() else PackedStringArray(["single", "burst", "amplifier", "deadbolt"])
	var seeds := OS.get_environment("QA_SEEDS").split(",") if not OS.get_environment("QA_SEEDS").is_empty() else PackedStringArray(["731042", "17", "43"])
	for gun in guns:
		for seed_text in seeds:
			print("RUN %s %s → %s" % [gun, seed_text, walk(gun, int(seed_text))])
	var regions: Array = region_stats.keys(); regions.sort()
	for region in regions:
		var row: Dictionary = region_stats[region]
		var keys: Array = row.keys(); keys.sort()
		print("REGION %d " % (int(region) + 1), " ".join(keys.map(func(k): return "%s=%s" % [k, row[k]])))
	var parts: Array = part_seen.keys(); parts.sort_custom(func(a, b): return int(part_seen[a]) > int(part_seen[b]))
	print("PARTS ", " ".join(parts.map(func(p): return "%s×%d" % [p, part_seen[p]])))
	quit(0)
