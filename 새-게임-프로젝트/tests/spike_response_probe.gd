extends "res://tests/response_purchase_journey.gd"
## Natural second deck plus same-input one-shot diagnostic interventions.
## No new damage model, future-draw search, free natural-run funds or cards.
const ZONES := ["deck", "hand", "draw", "discard", "magazine", "plan", "plan_load_order", "prepared", "held_front", "magazine_loaded"]
var probe_prefix := false
var shot_probes: Array = []

func workshop_step(c) -> bool:
	if not probe_prefix or c.region_number() > 2:
		return super.workshop_step(c)
	# Existing declared ammo-first prefix, using only real quoted purchases.
	var start: Dictionary = growth_status(c)
	var choices: Array = []
	for step in range(3):
		if not c.workshop_open(): break
		var id: String = _ammo_choice(c)
		if id.is_empty(): break
		var before: int = int(c.s.credits)
		var price: int = c.ammo_growth_price(id)
		if not check(c.resolve("grow_ammo", id), "earned alternate early growth"): return false
		check(before - int(c.s.credits) == price, "alternate prefix pays exact quote")
		var choice := {"kind": "grow_ammo", "id": id, "price": price, "after": growth_status(c)}
		choices.append(choice)
		receipt(c, "growth_grow_ammo", before, choice)
	if not c.s.resolved and not check(c.resolve("skip"), "alternate prefix passes unused works"): return false
	audits.append({"kind": "workshop", "region": c.region_number(), "floor": c.s.floor,
		"before": start, "after": growth_status(c), "choices": choices, "reserve": reserve(c),
		"remaining_ammo_options": c.growable_ammo_ids(), "remaining_part_options": c.workshop_part_options(), "works": c.workshop_works()})
	return check(c.leave(), "alternate prefix workshop exit")

func hp_rows(m: Model) -> Array:
	return m.s.enemies.map(func(e): return {"species": e.get("species", e.kind), "hp": e.hp, "barrier": e.get("barrier", 0), "def": e.def, "distance": e.distance})

func _counter_probe(m: Model, action: Dictionary, id: String) -> void:
	var before: String = m.serialized_state()
	var base: String = Live.Ammo.AMMO[id].get("growth_base", id)
	var samples: Array = []
	for mask in range(8):
		var copy := Model.new()
		copy.s = Model.simulation_state(m.s)
		if (mask & 1) == 0:
			for zone in ZONES:
				for i in range(copy.s.get(zone, []).size()):
					if copy.s[zone][i] == id: copy.s[zone][i] = base
		for pair in [[2, "siege_drive"], [4, "lens"]]:
			if mask & int(pair[0]):
				copy.s.equipped_parts.erase(pair[1])
				if copy.s.part == pair[1]: copy.s.part = copy.s.equipped_parts[0] if not copy.s.equipped_parts.is_empty() else "none"
		var parts: Array = Live.Ammo.equipped_parts(copy.s)
		var card: String = str(copy.s.magazine[0])
		var profile := {"damage": Live.Ammo.damage(card, copy.s), "heat": Live.Ammo.heat_delta(card, copy.s), "pen": Live.Ammo.penetration(card, copy.s), "effect": Live.Ammo.effect_value(card, copy.s)}
		var enemies: Array = hp_rows(copy)
		if not check(super.act(copy, action), "same legal public volley for counter diagnostic"): continue
		var detail: Dictionary = copy.s.history.back().detail
		samples.append({"mask": mask, "profile": profile, "parts": parts, "before": enemies,
			"after": hp_rows(copy), "phase": copy.s.phase, "heat": copy.s.heat,
			"results": detail.get("results", []), "forced": not detail.get("forced_cooling", {}).is_empty()})
	check(m.serialized_state() == before, "counter/card/part diagnostic preserves actual state and RNG")
	shot_probes.append({"region": active_campaign.region_number(), "floor": active_campaign.s.floor,
		"turn": int(m.s.turns) - battle_start_turn, "id": id, "rounds": action.rounds, "samples": samples})

func act(m: Model, action: Dictionary) -> bool:
	var probed := false
	if not probe_prefix and m == battle_model and action.kind == "fire" and not m.s.magazine.is_empty():
		var id: String = str(m.s.magazine[0])
		if transactions.any(func(t): return t.action == "counter_ammo" and t.detail.id == id):
			_counter_probe(m, action, id)
			probed = true
	var accepted: bool = super.act(m, action)
	if probed and accepted:
		var control: Dictionary = shot_probes.back().samples[1]
		# Public policy can request several rounds; the Spike model caps the actual shot.
		check(m.s.history.back().detail.results.size() == 1, "Spike actually resolves one round")
		check(control.after == hp_rows(m) and control.results == m.s.history.back().detail.results,
			"unmodified same-shot probe matches actual resolution")
	return accepted

func run() -> void:
	study_root = OS.get_environment("QA_JOURNEY_ROOT")
	output = OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_ASSISTED", "0")
	OS.set_environment("QA_POLICY", "survival")
	OS.set_environment("QA_OWNED_TOOLS", "0")
	OS.set_environment("QA_COUNTER_DECISIONS", "both")
	probe_prefix = OS.get_environment("QA_SPIKE_STAGE") == "prefix"
	var path: String = OS.get_environment("QA_SPIKE_INPUT")
	var c := Live.new()
	if not check(c.restore(path), "restore actual Spike source"): quit(1); return
	gun = str(c.s.gun)
	seed_value = int(c.s.seed)
	arm = "build"
	growth_case = OS.get_environment("QA_SPIKE_CASE")
	growth_arm = "mixed" if probe_prefix else OS.get_environment("QA_JOURNEY_ARM")
	draw_seed = OS.get_environment("QA_JOURNEY_SHUFFLE")
	draw_rng.seed = int(draw_seed)
	draw_mode = "stream"
	c.draw_seed_for_replay = _next_draw
	var start: Dictionary = growth_status(c)
	var result: Dictionary = await journey(c, 4 if probe_prefix else 0)
	if probe_prefix:
		var reached: bool = int(result.end.display_region) == 4 and result.end.phase == "map" and int(result.end.floor) == 0
		result.prefix_reached = reached
		# journey replaces its local campaign through save/restore; its continuation is the actual fork.
		if reached:
			var checkpoint_run := Live.new()
			if check(checkpoint_run.restore(output.path_join("continuation.json")), "actual alternate continuation restores"):
				check(checkpoint_run.save(OS.get_environment("QA_SPIKE_ALT")) == OK, "save alternate without changing earned contents")
	result.merge({"source_path": path, "source": {"path": path}, "start": start, "arm": growth_arm, "shuffle": draw_seed,
		"draw_mode": draw_mode, "workshop_reserve": 12, "decision_policy_version": DECISION_POLICY_VERSION,
		"route": route, "draw_seeds": draw_stream, "audits": audits, "transactions": transactions,
		"checks": checks, "failures": failures, "decision_mode": decision_mode(), "response_stats": response_stats,
		"cooling_changes": cooling_changes, "shot_probes": shot_probes, "prefix": probe_prefix,
		"scope": "actual paid journey; masks are same-shot card/part diagnostics, not acquired builds"}, true)
	FileAccess.open(output.path_join("result.json"), FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("SPIKE PROBE ", growth_case, "/", growth_arm, " completed=", result.completed, " checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
