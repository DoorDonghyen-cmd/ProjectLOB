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

## QA_SWAP=1 (2026-12-02): a part that arrives with every slot full goes to storage (campaign.gd
## _acquire_part). A player can swap it in from the parts screen; this does the same for a drive or a
## higher grade, replacing the lowest-grade non-drive part, so a full rack does not hide a boss part.
func swap_in(c, id: String) -> void:
	if OS.get_environment("QA_SWAP") != "1" or c.is_equipped(id) or not c.s.parts.has(id): return
	var grade := func(p): return Content.part_grade(str(p), c.model.s)
	var drive := Content.DRIVE_PARTS.has(id)
	var outgoing := ""
	for owned in c.equipped_parts():
		if Content.DRIVE_PARTS.has(str(owned)): continue
		if outgoing.is_empty() or int(grade.call(owned)) < int(grade.call(outgoing)): outgoing = str(owned)
	if outgoing.is_empty(): return
	if (drive or int(grade.call(id)) > int(grade.call(outgoing))) and c.replace_part(outgoing, id):
		print("SWAP %s in for %s" % [id, outgoing])

func walk(gun: String, seed_value: int) -> String:
	var c = preload("res://redesign/live_campaign.gd").new()
	c.start(gun, seed_value, 0, "balanced", preload("res://redesign/campaign_content.gd").RouteMap.VERSION, "work", true)
	c.begin_ascension()
	c.enable_special_hand()
	# QA_V3 (2026-12-02): replay an older ammo_v3 rule set on the same seed, e.g. 9 = no 일반 전투 파츠.
	if not OS.get_environment("QA_V3").is_empty(): c.model.s.ammo_v3 = int(OS.get_environment("QA_V3"))
	while c.departure_pending(): c.advance_departure(false)
	var last_region := -1
	# QA_TIMELINE=1 (2026-12-02, 파츠 획득 시점 점검): OFFER = every part shown (zone in play order,
	# floor, source, part:grade, rare cards beside it, slots used); GOT = every part that entered the run.
	var timeline := OS.get_environment("QA_TIMELINE") == "1"
	var owned_before: Array = c.s.parts.duplicate()
	var source := ""
	for iteration in range(500):
		if timeline and c.s.parts.size() != owned_before.size():
			for id in c.s.parts:
				if not owned_before.has(id): print("GOT %s %d z%d f%d %s %s:%d equipped=%s" % [gun, seed_value, c.region_number(), int(c.s.floor), source, str(id), Content.part_grade(str(id), c.model.s), "yes" if c.is_equipped(str(id)) else "no"])
			owned_before = c.s.parts.duplicate()
		var region := int(c.s.region)
		if region != last_region:
			last_region = region
			bump(region, "runs")
			bump(region, "specials_at_start", specials(c).size())
			bump(region, "cap", c.special_capacity())
			bump(region, "credits_at_start", int(c.s.credits))
		match str(c.s.phase):
			"map":
				# QA_TERMINAL=1 (2026-12-02): open the 보급 단말기 whenever the map offers it, as a player would.
				if OS.get_environment("QA_TERMINAL") == "1" and c.field_shop_ready() and c.open_field_shop():
					bump(region, "terminal_open"); continue
				var choices: Array = c.choices()
				if choices.is_empty(): return "stuck map"
				var pick: Dictionary = choices[(iteration * 7 + seed_value) % choices.size()]
				bump(region, "node_" + str(pick.kind) + ("_elite" if bool(pick.get("elite", false)) else "") + ("_workshop" if bool(pick.get("workshop", false)) else ""))
				if not c.enter(int(pick.id)): return "enter refused %s" % str(pick.kind)
				c.sync_combat()
			"combat": fight(c)
			"reward":
				# QA_FIGHT_BONUS=N (2026-12-02, 크레딧·파츠 값 결정 자료): N more credits per normal fight won.
				# Measurement only — the rules are unchanged.
				if not c.boss_loot() and not bool(c.node().get("elite", false)) and not c.s.has("probe_bonus_%d_%d" % [region, int(c.s.node)]):
					c.s.credits += int(OS.get_environment("QA_FIGHT_BONUS"))
					c.s["probe_bonus_%d_%d" % [region, int(c.s.node)]] = true
				var ammo: Array = c.reward_options()
				var parts: Array = c.part_rewards()
				source = "boss" if c.boss_loot() else ("elite" if bool(c.node().get("elite", false)) else "combat")
				if timeline and not parts.is_empty(): print("OFFER %s %d z%d f%d %s parts=%s rares=%s slots=%d" % [gun, seed_value, c.region_number(), int(c.s.floor), source, ",".join(parts.map(func(id): return "%s:%d" % [id, Content.part_grade(str(id), c.model.s)])), str(ammo.filter(func(id): return AmmoV3.RARE.has(str(id))).size()), c.equipped_parts().size()])
				for p in parts: part_seen[str(p)] = int(part_seen.get(str(p), 0)) + 1
				if not ammo.is_empty(): bump(region, "reward_ammo_offer")
				if not parts.is_empty(): bump(region, "reward_part_offer")
				if c.salvage_card().has("id"): bump(region, "salvage_offer")
				# 희귀 카드 (ammo_v3 4): count the offers and take one when shown, so the walks fire them.
				var rares: Array = ammo.filter(func(id): return AmmoV3.RARE.has(str(id)))
				# QA_POLICY=parts (2026-12-01, 파츠 등장 시점): take a part whenever one is offered, to see
				# when a run can first hold one; PART lines give region, floor and the room.
				if OS.get_environment("QA_POLICY") == "parts" and not parts.is_empty() and c.reward(str(parts[0])):
					swap_in(c, str(parts[0]))
					print("PART %s %d take r%d f%d %s%s %s" % [c.s.gun, seed_value, region + 1, int(c.s.floor), str(c.node().kind), " elite" if bool(c.node().get("elite", false)) else "", str(parts[0])])
					bump(region, "part_take"); continue
				if not rares.is_empty():
					bump(region, "rare_offer_" + ("boss" if c.boss_loot() else "elite"))
					if take_ammo(c, str(rares[0]), region, "reward"):
						bump(region, "rare_take"); continue
				if not parts.is_empty() and c.reward(str(parts[0])):
					swap_in(c, str(parts[0]))
					bump(region, "part_take"); continue
				if not ammo.is_empty() and take_ammo(c, str(ammo[0]), region, "reward"): continue
				if not c.reward("credits") and not c.reward("skip"): return "reward refused"
			"shop":
				var bought := false
				# QA_PART_PRICE_PCT=P (2026-12-02, same decision): shop and terminal parts cost P% (rounded).
				if not OS.get_environment("QA_PART_PRICE_PCT").is_empty():
					for o in c.s.offers:
						if o.type == "part" and not o.sold and not o.get("upgrade", false) and not o.has("probe_priced"):
							o.price = int(round(int(o.price) * int(OS.get_environment("QA_PART_PRICE_PCT")) / 100.0)); o.probe_priced = true
				# QA_BUY_PARTS=1 (2026-12-02): rare cards at rewards, parts from shops — buy one affordable part
				# a visit while a slot is free or it outranks the weakest equipped one (QA_SWAP swaps it in).
				if OS.get_environment("QA_BUY_PARTS") == "1" and OS.get_environment("QA_POLICY") != "parts":
					for i in range(c.s.offers.size()):
						var o: Dictionary = c.s.offers[i]
						if o.type != "part" or o.sold or int(c.s.credits) < int(o.price) or o.get("upgrade", false): continue
						var weakest := 9
						for owned in c.equipped_parts():
							if not Content.DRIVE_PARTS.has(str(owned)): weakest = mini(weakest, Content.part_grade(str(owned), c.model.s))
						if c.equipped_parts().size() < 5 or Content.part_grade(str(o.id), c.model.s) > weakest:
							if c.buy(i): swap_in(c, str(o.id)); bump(region, "part_buy"); break
				source = "shop"
				# QA_RESTORE=1 (2026-12-02): every shop and terminal on a real walk must survive a save. Run with
				# an isolated APPDATA; the file goes to the user data dir.
				if OS.get_environment("QA_RESTORE") == "1":
					var saved := OS.get_user_data_dir().path_join("probe_shop.json")
					var ok: bool = c.save(saved) == OK and preload("res://redesign/live_campaign.gd").new().restore(saved)
					print("RESTORE %s %s %d z%d f%d field=%s %s" % ["ok" if ok else "FAIL", gun, seed_value, c.region_number(), int(c.s.floor), str(c.field_shop_active()), str(c.s.offers.map(func(o): return "%s/%s/%d" % [o.type, o.id, int(o.price)]))])
				if OS.get_environment("QA_SHOP_DUMP") == "1": print("SHOPDUMP z%d f%d field=%s %s" % [c.region_number(), int(c.s.floor), str(c.field_shop_active()), str(c.s.offers.map(func(o): return "%s/%s/%d%s" % [o.get("type",""), o.get("id",""), int(o.get("price",0)), "/up" if o.get("upgrade", false) else ""]))])
				if timeline:
					var shown: Array = c.s.offers.filter(func(o): return o.type == "part" and not o.sold).map(func(o): return "%s:%d@%d" % [o.id, Content.part_grade(str(o.id), c.model.s), int(o.price)])
					if not shown.is_empty(): print("OFFER %s %d z%d f%d shop parts=%s credits=%d slots=%d" % [gun, seed_value, c.region_number(), int(c.s.floor), ",".join(shown), int(c.s.credits), c.equipped_parts().size()])
				for i in range(c.s.offers.size()):
					var offer: Dictionary = c.s.offers[i]
					if offer.type == "part": part_seen[str(offer.id)] = int(part_seen.get(str(offer.id), 0)) + 1
					bump(region, "shop_" + str(offer.type))
					if OS.get_environment("QA_POLICY") == "parts" and offer.type == "part" and not offer.sold:
						var afford := int(c.s.credits) >= int(offer.price)
						print("PART %s %d shop r%d f%d price=%d credits=%d %s %s" % [c.s.gun, seed_value, region + 1, int(c.s.floor), int(offer.price), int(c.s.credits), "buy" if afford else "short", str(offer.id)])
						if afford and c.buy(i): swap_in(c, str(offer.id)); bump(region, "part_buy"); continue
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
				source = "gate"
				if timeline and not c.gate_part_offer().is_empty(): print("OFFER %s %d z%d gate parts=%s:%d credits=%d" % [gun, seed_value, c.region_number(), c.gate_part_offer(), Content.part_grade(c.gate_part_offer(), c.model.s), int(c.s.credits)])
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
				return "%s region=%d parts=%d specials=%d grown=%d equipped=%s" % [c.s.phase, region + 1, c.s.parts.size(), specials(c).size(), specials(c).filter(func(id): return Content.Growth.level(str(id), Content.AMMO) > 0).size(), str(c.equipped_parts())]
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
