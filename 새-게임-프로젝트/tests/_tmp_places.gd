extends SceneTree
const SpecialHand = preload("res://redesign/special_hand.gd")
func fight(c) -> void:
	var m = c.model
	for step in range(400):
		if m.s.phase != "ready": break
		for e in m.s.enemies: e.hp = mini(int(e.hp), 1)
		if SpecialHand.pending(m.s):
			SpecialHand.deal(m.s, m.capacity()); SpecialHand.auto_place(m.s); SpecialHand.complete(m.s); continue
		m.s.fire_heat_trial.rounds = 99
		if int(m.s.heat) >= 8: m.cool_magazine(); continue
		if not m.fire():
			if not m.reload_magazine(): m.emergency_resupply()
	c.sync_combat()
func _initialize() -> void:
	var c = preload("res://redesign/live_campaign.gd").new()
	c.start("single", 17, 0, "balanced", preload("res://redesign/campaign_content.gd").RouteMap.VERSION, "work", true)
	c.begin_ascension(); c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(false)
	for i in range(300):
		var ph := str(c.s.phase)
		match ph:
			"map":
				var ch: Array = c.choices()
				var line := []
				for n in ch: line.append("%s%s" % [n.kind, "*" if n.get("elite", false) else ""])
				print("R%d F%d MAP %s" % [c.s.region + 1, c.s.floor + 1, line])
				var pick = ch[i % ch.size()]
				c.enter(int(pick.id)); c.sync_combat()
			"combat": fight(c)
			"reward":
				var ammo: Array = c.reward_options(); var parts: Array = c.part_rewards(); var sal: Dictionary = c.salvage_card()
				print("R%d F%d REWARD ammo=%s parts=%s salvage=%s first=%s boss=%s credits=%d" % [c.s.region + 1, c.s.floor + 1, ammo, parts, sal.get("id", ""), c.first_ammo_reward(), c.boss_loot(), int(c.s.credits)])
				if not parts.is_empty() and c.reward(str(parts[0])): continue
				if not c.reward("credits") and not c.reward("skip"): print("stuck reward"); break
			"supply":
				if c.node().get("workshop", false):
					print("R%d WORKSHOP grow=%d refit=%s parts=%s cost=%s" % [c.s.region + 1, c.growable_ammo_ids().size(), c.workshop_ammo_options(), c.workshop_part_options(), c.workshop_cost_text()])
				else:
					print("R%d DEPOT %s" % [c.s.region + 1, c.reward_options()])
				c.resolve("skip"); c.leave()
			"shop":
				print("R%d SHOP %s" % [c.s.region + 1, c.s.offers.map(func(o): return "%s:%s:%d" % [o.type, o.id, int(o.price)])])
				c.leave()
			"event": print("R%d EVENT %s" % [c.s.region + 1, str(c.node().get("event", ""))]); c.resolve("skip"); c.leave()
			"bypass": c.leave()
			"gate":
				var o: Array = c.gate_options()
				print("R%d GATE options=%s" % [c.s.region + 1, o])
				c.gate(str(o[0]) if not o.is_empty() else "skip")
				if not c.depart_gate(): c.gate("skip"); c.depart_gate()
			_:
				print("END ", ph, " R", c.s.region + 1); break
	quit(0)
