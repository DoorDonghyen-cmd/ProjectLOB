extends SceneTree
## Probe (2026-11-28, 탄환 v3 정식): walk fresh v3 runs (fights won by weakening enemies, first offers
## taken) and record every round offered — rewards, salvage, shop, workshop, supply, opening package,
## the deck at each region — to confirm only v3 cards appear. QA_GUNS / QA_SEEDS select runs.
const Content = preload("res://redesign/content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
var foreign := {}
var seen := {}
var notes: Array = []

func note_ids(where: String, ids: Array) -> void:
	for id in ids:
		var text := str(id)
		if not Content.AMMO.has(text): continue
		if Content.source_id(text) == "basic": continue
		var card := AmmoV3.family(text, Content.AMMO)
		seen[text] = int(seen.get(text, 0)) + 1
		if card.is_empty() or AmmoV3.translate(text, Content.AMMO) != text:
			foreign["%s:%s" % [where, text]] = true

func fight(c) -> void:
	var m = c.model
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

func walk(gun: String, seed_value: int) -> String:
	var c = preload("res://redesign/live_campaign.gd").new()
	c.start(gun, seed_value, 0, "balanced", preload("res://redesign/campaign_content.gd").RouteMap.VERSION, "work", true)
	c.begin_ascension()
	c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(false)
	var last_region := -1
	for iteration in range(400):
		if int(c.s.region) != last_region:
			last_region = int(c.s.region)
			note_ids("deck_r%d" % last_region, c.model.s.deck)
		match str(c.s.phase):
			"map":
				var choices: Array = c.choices()
				if choices.is_empty(): return "stuck map"
				var pick: Dictionary = choices[iteration % choices.size()]
				if not c.enter(int(pick.id)): return "enter refused %s" % str(pick.kind)
				c.sync_combat()
			"combat": fight(c)
			"reward":
				var ammo: Array = c.reward_options()
				note_ids("reward", ammo)
				var salvage: Dictionary = c.salvage_card()
				if salvage.has("id"): note_ids("salvage", [salvage.id])
				if c.first_ammo_reward():
					for id in ammo: note_ids("package", c.opening_ammo_package(str(id)))
				var parts: Array = c.part_rewards()
				for p in parts:
					if AmmoV3.DEAD_PARTS.has(str(p)): foreign["part:" + str(p)] = true
				var choice := "credits"
				if not parts.is_empty(): choice = str(parts[0])
				elif not ammo.is_empty():
					choice = str(ammo[0])
					if not c.can_acquire_ammo(choice, ""):
						var swap := ""
						for owned in c.model.s.deck:
							if not SpecialHand.is_basic(str(owned)) and c.can_acquire_ammo(choice, str(owned)): swap = str(owned); break
						if not swap.is_empty() and c.reward(choice, swap): continue
						choice = "skip" if c.boss_loot() else "credits"
				if not c.reward(choice) and not c.reward("skip") and not c.reward("credits"): return "reward refused"
			"shop":
				var ids: Array = []
				for offer in c.s.offers:
					if offer.type == "part":
						if AmmoV3.DEAD_PARTS.has(str(offer.id)): foreign["shop_part:" + str(offer.id)] = true
						continue
					ids.append(offer.id)
					if offer.get("rounds") is Array: ids.append_array(offer.rounds)
				note_ids("shop", ids)
				for i in range(c.s.offers.size()):
					var offer: Dictionary = c.s.offers[i]
					if offer.type != "part" and not offer.sold and int(c.s.credits) >= int(offer.price) and c.can_acquire_ammo(str(offer.id)):
						c.buy(i); break
				c.leave()
			"supply":
				note_ids("supply", c.reward_options())
				note_ids("workshop", c.workshop_ammo_options())
				if not c.resolve("skip"): pass
				c.leave()
			"event":
				note_ids("event", c.reward_options())
				c.resolve("skip"); c.leave()
			"bypass": c.leave()
			"gate":
				var options: Array = c.gate_options()
				c.gate(str(options[0]) if not options.is_empty() else "skip")
				if not c.depart_gate():
					c.gate("skip"); c.depart_gate()
			"won", "lost":
				note_ids("deck_end", c.model.s.deck)
				return "%s region=%d" % [c.s.phase, int(c.s.region) + 1]
			_: return "phase " + str(c.s.phase)
	return "ran out at %s region=%d" % [c.s.phase, int(c.s.region) + 1]

func _initialize() -> void:
	var guns := OS.get_environment("QA_GUNS").split(",") if not OS.get_environment("QA_GUNS").is_empty() else PackedStringArray(["single", "burst", "amplifier"])
	var seeds := OS.get_environment("QA_SEEDS").split(",") if not OS.get_environment("QA_SEEDS").is_empty() else PackedStringArray(["731042", "17"])
	for gun in guns:
		for seed_text in seeds:
			print("RUN %s %s → %s" % [gun, seed_text, walk(gun, int(seed_text))])
	var keys: Array = seen.keys(); keys.sort()
	print("SEEN ", " ".join(keys.map(func(k): return "%s×%d" % [k, seen[k]])))
	print("FOREIGN ", foreign.keys())
	quit(0)
