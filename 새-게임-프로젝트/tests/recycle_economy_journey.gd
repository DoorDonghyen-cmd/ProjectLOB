extends "res://tests/live_economy_journey.gd"
## Current production map, real rewards and prices, one free workshop work.
## Public decisions by default. QA_ASSISTED=1 is a separate possibility test
## with hidden draw/RNG search; used_search records every assisted encounter.
var works: Array = []

func pick_action(m: Model) -> Dictionary:
	if m.can_recycle(): return {"kind": "reload"}
	var chosen := super.pick_action(m)
	if OS.get_environment("QA_POLICY") not in ["reload_aware", "survival"]: return chosen
	if OS.get_environment("QA_POLICY") == "survival":
		var danger := Model.new()
		danger.s = Model.simulation_state(m.s)
		if act(danger, chosen) and danger.s.phase == "lost":
			# Cooling/reloading is not automatically safe. Try visible shots,
			# including a forced overheat, then a legal front-round ejection.
			var limit := mini(m.s.magazine.size(), int(Model.MagazineTrial.WEAPON_PULSES[m.s.gun]) + Model.Roles.pulse_bonus(m.s))
			for amount in range(limit, 0, -1):
				danger.s = Model.simulation_state(m.s)
				if act(danger, {"kind": "fire", "rounds": amount}) and danger.s.phase != "lost":
					return {"kind": "fire", "rounds": amount}
			danger.s = Model.simulation_state(m.s)
			if danger.eject_magazine_rounds([0]):
				var next := super.pick_action(danger)
				if act(danger, next) and danger.s.phase != "lost": return {"kind": "eject"}
	if chosen.kind != "fire": return chosen
	# Avoid emptying the last usable round when the public reload preview is
	# lethal. Never read the cards obtained by a simulated reload.
	var probe := Model.new()
	probe.s = Model.simulation_state(m.s)
	act(probe, chosen)
	if probe.s.phase != "ready" or not probe.s.magazine.is_empty(): return chosen
	var reload := Model.new()
	reload.s = Model.simulation_state(probe.s)
	if not reload.reload_magazine() or reload.s.phase != "lost": return chosen
	for amount in range(int(chosen.rounds) - 1, 0, -1):
		probe.s = Model.simulation_state(m.s)
		if not act(probe, {"kind": "fire", "rounds": amount}) or probe.s.phase == "lost": continue
		var next := super.pick_action(probe)
		if act(probe, next) and probe.s.phase != "lost": return {"kind": "fire", "rounds": amount}
	reload.s = Model.simulation_state(m.s)
	if reload.reload_magazine() and reload.s.phase != "lost": return {"kind": "reload"}
	return chosen

func fight_step(c) -> bool:
	var m: Model = c.model
	if int(c.s.region) >= 3:
		check(c.save(output.path_join("entry_r%d_f%d_n%d.json" % [int(c.s.region) + 1, c.s.floor, c.s.node])) == OK, "save actual late entry")
	var cycles: int = m.s.get("recycles", 0)
	var spending: int = Model.Reserve.spent(m.s)
	var ok := super.fight_step(c)
	rows.back().recycles = int(m.s.get("recycles", 0)) - cycles
	rows.back().spent = Model.Reserve.spent(m.s) - spending
	return ok

func shop_step(c) -> bool:
	check(not c.place_roles() or not c.s.offers.any(func(o): return o.get("upgrade", false) and not o.sold), "natural shop excludes workshop services")
	if int(c.s.region) >= 3:
		check(c.save(output.path_join("shop_r%d_f%d.json" % [int(c.s.region) + 1, c.s.floor])) == OK, "save actual late shopping fork")
	return super.shop_step(c)

func workshop_step(c) -> bool:
	var choice := "skip"
	var id := ""
	var removed := ""
	var parts: Array = c.workshop_part_options()
	if not parts.is_empty():
		choice = "part_tune"
		for candidate in ["lens", "magazine_tail", "third_striker", "support_link", "coil"] + parts:
			if parts.has(candidate): id = str(candidate); break
	elif not c.workshop_ammo_options().is_empty():
		id = round_choice(c, c.workshop_ammo_options())
		var starters: Array = c.model.s.deck.filter(func(round_id): return Live.Ammo.source_id(str(round_id)) in ["basic", "bore_starter", "arc_starter"] or str(round_id) in ["pierce_p1", "precise_p1"])
		starters.sort_custom(func(a, b): return int(Live.Ammo.AMMO[a].dmg) < int(Live.Ammo.AMMO[b].dmg))
		if not id.is_empty() and not starters.is_empty() and c.can_acquire_ammo(id, str(starters[0])):
			choice = "refit"
			removed = str(starters[0])
	if choice == "skip" and not c.compressible_ids().is_empty():
		choice = "compress"
		id = str(c.compressible_ids()[0])
	var before: int = c.s.credits
	if not check(c.resolve(choice, id, removed), "legal workshop work " + choice): return false
	var detail := {"choice": choice, "id": id, "removed": removed, "paid": before - int(c.s.credits)}
	works.append({"region": int(c.s.region) + 1, "detail": detail})
	receipt(c, "workshop", before, detail)
	return check(c.leave(), "leave workshop after one free work")

func journey(c, stop_region: int) -> Dictionary:
	for step in range(300):
		if stop_region > 0 and int(c.s.region) + 1 == stop_region and int(c.s.floor) == 0: break
		match str(c.s.phase):
			"map":
				if c.field_shop_ready():
					if not check(c.open_field_shop(), "open earned field terminal"): break
					continue
				var room := selected_room(c)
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
				var id: String = c.gate_part_offer()
				if not Live.Ammo.DRIVE_PARTS.has(id) and c.can_buy_gate_part(id) and c.equipped_parts().size() < 5:
					var before: int = c.s.credits
					if not check(c.buy_gate_part(id), "buy ordinary gate part"): break
					receipt(c, "gate_part", before, id)
				if not check(c.depart_gate(), "depart gate"): break
				milestones["entry_r%d" % (int(c.s.region) + 1)] = status(c)
			"shop":
				if not shop_step(c): break
			"supply", "event", "bypass":
				if c.s.phase == "supply" and c.node().get("workshop", false):
					if not workshop_step(c): break
				else:
					if c.s.phase in ["supply", "event"] and not check(c.resolve("skip"), "skip optional service"): break
					if not check(c.leave(), "leave optional service"): break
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
		"transactions": transactions.duplicate(true), "milestones": milestones.duplicate(true),
		"route": route.duplicate(), "workshops": works.duplicate(true), "failures": failures.duplicate()}

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/recycle_economy_20261119/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	seed_value = int(OS.get_environment("QA_SEED"))
	if seed_value == 0: seed_value = 17
	gun = OS.get_environment("QA_GUN")
	if gun.is_empty(): gun = "single"
	arm = OS.get_environment("QA_ARM")
	if arm.is_empty(): arm = "build"
	var c := Live.new()
	c.draw_seed_for_replay = func() -> String: return ""
	var source := OS.get_environment("QA_SOURCE")
	if source.is_empty():
		c.start(gun, seed_value, 0, "balanced", Live.Content.RouteMap.VERSION, "work", true)
		c.begin_ascension()
		check(c.advance_departure(true), "fresh production departure")
	else:
		if not check(c.restore(source), "restore actual earned source"): quit(2); return
		seed_value = int(c.s.seed)
		gun = str(c.s.gun)
		fork_parts = c.equipped_parts()
	milestones.start = status(c)
	var result: Dictionary = await journey(c, 0)
	result.merge({"seed": seed_value, "gun": gun, "outfit": "work", "arm": arm, "source": source,
		"map_version": c.s.map_version,
		"battle_policy": "public next volley; limited hidden-draw search on policy losses" if OS.get_environment("QA_ASSISTED") == "1" else "public next volley and recycle; no future draw search",
		"policy_variant": OS.get_environment("QA_POLICY"),
		"assisted": OS.get_environment("QA_ASSISTED") == "1",
		"draw_policy": "node-seeded QA replay", "shop_policy": "real offers, actual prices; one acquisition then response bundle",
		"workshop_policy": "one free work; eligible part upgrade, otherwise starter refit, otherwise compression"})
	FileAccess.open(output.path_join("audit.json"), FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("RECYCLE JOURNEY ", gun, "/", seed_value, "/", arm, " ", result.end.phase, " r", result.end.region, " f", result.end.floor, " checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
