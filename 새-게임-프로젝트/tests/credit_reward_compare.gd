extends SceneTree

const Trial = preload("res://redesign/samples/opening_build/credit_reward_campaign.gd")
const Model = preload("res://redesign/model.gd")
const Search = preload("res://tests/fire_control_solver.gd")
const ROUTE_ORDER := {"combat": 0, "supply": 1, "shop": 2, "event": 3, "boss": 4}

var checks := 0
var failures: Array[String] = []
var route_plans: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures.append(message)
		printerr(message)
	return ok

func choose_node(c: Trial) -> Dictionary:
	var rooms := c.choices()
	rooms.sort_custom(func(a, b):
		var a_rank: int = int(ROUTE_ORDER.get(a.kind, 5)) + 5 * int(a.get("elite", false))
		var b_rank: int = int(ROUTE_ORDER.get(b.kind, 5)) + 5 * int(b.get("elite", false))
		return int(a.id) < int(b.id) if a_rank == b_rank else a_rank < b_rank)
	return rooms[0] if not rooms.is_empty() else {}

func forecast_fire(m: Model, rounds: int) -> Dictionary:
	var probe := Model.new()
	probe.s = Model.simulation_state(m.s)
	probe.s.fire_heat_trial.rounds = rounds
	if not probe.fire(): return {}
	return {"phase": probe.s.phase, "projectiles": Model.Ranged.active(probe.s),
		"forced": not probe.s.history.back().detail.get("forced_cooling", {}).is_empty()}

func pick_action(m: Model) -> Dictionary:
	if m.can_emergency_resupply(): return {"kind": "supply"}
	if m.s.magazine.is_empty(): return {"kind": "reload"}
	var max_rounds := mini(m.s.magazine.size(), int(Model.MagazineTrial.WEAPON_PULSES[m.s.gun]) + Model.Roles.pulse_bonus(m.s))
	var pressure := Model.Ranged.active(m.s)
	if not pressure.is_empty():
		var uid: int = pressure[0].uid
		for amount in range(1, max_rounds + 1):
			var probe := forecast_fire(m, amount)
			if not probe.is_empty() and probe.phase != "lost" and not probe.projectiles.any(func(p): return p.uid == uid):
				return {"kind": "fire", "rounds": amount}
		if Model.Ranged.arrival(pressure[0]) <= 2 and m.ejection_remaining() > 0 and m.s.magazine.size() > 1 and not Model.Content.is_attack(str(m.s.magazine[0])):
			var edit := Model.new()
			edit.s = Model.simulation_state(m.s)
			if edit.eject_magazine_rounds([0]):
				var next_shot := forecast_fire(edit, 1)
				if not next_shot.is_empty() and next_shot.phase != "lost" and not next_shot.projectiles.any(func(p): return p.uid == uid):
					return {"kind": "eject"}
	for amount in range(max_rounds, 0, -1):
		var probe := forecast_fire(m, amount)
		if not probe.is_empty() and probe.phase != "lost" and not probe.forced:
			return {"kind": "fire", "rounds": amount}
	return {"kind": "cool"} if int(m.s.heat) > 0 else {"kind": "fire", "rounds": 1}

func act(m: Model, action: Dictionary) -> bool:
	match action.kind:
		"fire":
			m.s.fire_heat_trial.rounds = int(action.rounds)
			return m.fire()
		"cool": return m.cool_magazine()
		"reload": return m.reload_magazine()
		"supply": return m.emergency_resupply()
		"eject": return m.eject_magazine_rounds([0])
	return false

func reach_gate_plan(m: Model) -> Array:
	var snapshot := Model.simulation_state(m.s)
	var key := JSON.stringify(snapshot)
	if route_plans.has(key): return route_plans[key].duplicate(true)
	var probe := Model.new()
	probe.s = snapshot.duplicate(true)
	for step in range(95):
		if probe.s.phase != "ready" or not act(probe, pick_action(probe)): break
	if probe.s.phase == "reward":
		route_plans[key] = []
		return []
	var result := Search.new().ranged(snapshot, 32, 64, true)
	route_plans[key] = result
	return result.duplicate(true)

func planned_action(m: Model, planned: Dictionary) -> bool:
	return m.eject_magazine_rounds(planned.indices) if planned.action == "eject" else act(m, {
		"kind": "supply" if planned.action == "emergency" else str(planned.action),
		"rounds": planned.get("rounds", 0)})

func fight(c: Trial) -> Dictionary:
	var m: Model = c.model
	var start_turn: int = m.s.turns
	var start_shots: int = m.s.shots
	var opening: Array = m.s.magazine.duplicate()
	var actions := []
	var credits_before: int = c.s.credits
	var counts := {"reload": 0, "cool": 0, "forced": 0, "supply": 0, "eject": 0, "intercepts": 0}
	var plan := reach_gate_plan(m) if int(c.s.region) == 0 else []
	var used_search := not plan.is_empty()
	for step in range(95):
		if c.s.phase != "combat": break
		var planned: Dictionary = plan.pop_front() if not plan.is_empty() else {}
		var action := pick_action(m) if planned.is_empty() else {"kind": "supply" if planned.action == "emergency" else str(planned.action), "rounds": planned.get("rounds", 0)}
		action.magazine = m.s.magazine.duplicate()
		action.heat = m.s.heat
		action.pressure = Model.Ranged.active(m.s).map(func(p): return [p.uid, Model.Ranged.arrival(p)])
		var accepted := act(m, action) if planned.is_empty() else planned_action(m, planned)
		if not check(accepted, "legal combat action at %s: %s" % [c.s.node, action]): break
		if action.kind == "fire":
			var detail: Dictionary = m.s.history.back().detail
			var results: Array = detail.get("results", [])
			action.fired = results.map(func(row): return row.id)
			action.hits = results.filter(func(row): return row.has("damage")).map(
				func(row): return [row.get("target", -1), row.get("damage", 0), row.get("combo", [])])
			action.intercepts = results.filter(func(row): return row.get("intercept", false)).map(func(row): return row.target)
			counts.intercepts += action.intercepts.size()
			counts.forced += int(not detail.get("forced_cooling", {}).is_empty())
		else:
			counts[action.kind] += 1
		actions.append(action)
		c.sync_combat()
	var pay := c.combat_credit_receipt().duplicate()
	if not pay.is_empty():
		check(int(c.s.credits) == credits_before + int(pay.total), "payout equals its components")
		c.sync_combat()
		check(int(c.s.credits) == credits_before + int(pay.total) and not c.reward("credits"), "no duplicate payout")
		var first_target := Model.Ranged.target_id({"uid": 1})
		var direct := actions.any(func(a): return a.get("intercepts", []).has(first_target))
		if direct: check(int(pay.intercept) == Trial.FIRST_INTERCEPT_CREDITS, "first real intercept pays")
		if counts.supply > 0: check(int(pay.efficiency) == 0, "emergency rounds are excluded")
	return {"room": c.s.node, "floor": c.s.floor, "name": c.node().name, "phase": c.s.phase,
		"loss": m.s.get("loss_reason", ""), "opening": opening, "actions": actions, "counts": counts,
		"shots": int(m.s.shots) - start_shots, "turns": int(m.s.turns) - start_turn,
		"remaining": Model.Reserve.remaining(m.s), "payout": pay, "used_search": used_search}

func spend(c: Trial, arm: String) -> Dictionary:
	var before: int = c.s.credits
	if not check(c.open_field_shop(), "supply terminal opens after two clears"): return {}
	if arm == "ammo":
		check(c.buy(0) and c.buy(1) and not c.buy(0), "both rounds bought once")
	elif arm == "part":
		check(c.buy(2) and c.is_equipped("magazine_tail"), "tail support mount installed")
	check(c.leave() and not c.field_shop_ready(), "terminal closes without reopening")
	return {"wins": c.s.clears, "cost": before - int(c.s.credits), "before": before, "after": c.s.credits,
		"deck": c.model.s.deck.duplicate(), "parts": c.equipped_parts()}

func capture_checkpoint(c: Trial, name: String) -> void:
	var file := FileAccess.open(OS.get_environment("QA_OUTPUT_DIR").path_join(name + ".json"), FileAccess.WRITE)
	if not check(file != null, "UI checkpoint is writable"): return
	file.store_string(JSON.stringify({"campaign": c.s, "combat": c.model.s, "profile": c.profile,
		"payout": c.combat_credit_receipt(), "terminal_used": c.early_terminal_used}))

func compare(seed_value: int, arm: String, basic_mastery: bool) -> Dictionary:
	var c := Trial.new()
	var report := {"seed": seed_value, "arm": arm, "mastery": basic_mastery, "fights": [], "purchase": {}, "route": []}
	if not check(c.prepare(arm != "existing", seed_value), "fresh Rivet workwear campaign"): return report
	var ui_source := seed_value == Trial.DEMO_SEED and arm == "ammo" and basic_mastery
	for step in range(30):
		match str(c.s.phase):
			"map":
				if int(c.s.region) == 0 and c.credit_rewards:
					if int(c.s.clears) < 2: check(not c.field_shop_ready(), "terminal hidden before two wins")
					elif report.purchase.is_empty(): report.purchase = spend(c, arm)
				var room := choose_node(c)
				if not check(not room.is_empty() and c.enter(int(room.id)), "route node is reachable"): break
				report.route.append(room.id)
			"combat":
				report.fights.append(fight(c))
				if int(c.s.region) == 1 or c.s.phase != "reward": break
			"reward":
				if ui_source and int(c.s.clears) in [2, 3]:
					capture_checkpoint(c, "reward_%d" % int(c.s.clears))
				var choice := "skip"
				if c.first_ammo_reward():
					var opening := OS.get_environment("QA_OPENING_AMMO")
					if opening.is_empty(): opening = "precise_p2"
					choice = opening if c.reward_options().has(opening) else str(c.reward_options()[0])
					report.opening = choice
				elif not c.boss_loot() and arm == "existing":
					choice = c.opening_part_offer() if not c.opening_part_offer().is_empty() else "credits"
				if not check(c.reward(choice), "legal reward " + choice): break
			"gate":
				if ui_source: capture_checkpoint(c, "first_gate")
				var choice := "mastery_basic" if basic_mastery else "mastery" if c.gate_options().has("mastery") else "skip"
				if not check(c.gate(choice), "legal gate choice " + choice): break
				report.gate = choice
				if not check(c.depart_gate(), "departed first gate"): break
			"shop", "event", "supply", "bypass":
				if c.s.phase in ["event", "supply"]: check(c.resolve("skip"), "skip optional service")
				if not check(c.leave(), "left optional room"): break
			_: break
	report.ending = c.s.phase
	report.region = int(c.s.region) + 1
	report.deck = c.model.s.deck
	report.parts = c.equipped_parts()
	report.credits = c.s.credits
	return report

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/credit_reward_20261116/"):
		quit(2)
		return
	var rows := []
	var seeds := [Trial.DEMO_SEED, 29, 43]
	if not OS.get_environment("QA_SEED").is_empty(): seeds = [int(OS.get_environment("QA_SEED"))]
	for seed_value: int in seeds:
		for arm in ["existing", "bank", "ammo", "part"]:
			for mastery in ([false] if arm == "existing" else [true, false]):
				var row := compare(seed_value, arm, mastery)
				rows.append(row)
				var last: Dictionary = row.fights.back() if not row.fights.is_empty() else {}
				print(JSON.stringify({"seed": seed_value, "arm": arm, "mastery": mastery,
					"region": row.region, "last": last.get("room"), "ending": row.ending, "shots": last.get("shots"),
					"counts": last.get("counts"), "payout": last.get("payout")}))
	var output := FileAccess.open(OS.get_environment("QA_OUTPUT_DIR").path_join("routes.json"), FileAccess.WRITE)
	if not check(output != null, "comparison evidence is writable"):
		quit(1)
		return
	output.store_string(JSON.stringify(rows, "  "))
	print("CREDIT REWARD COMPARE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
