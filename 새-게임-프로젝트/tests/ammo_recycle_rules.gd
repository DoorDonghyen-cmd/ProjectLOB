extends "res://tests/reward_flow_production.gd"
const Forecast = preload("res://redesign/forecast.gd")

func rig(gun: String = "single", deck: Array = []) -> Live:
	var c := Live.new()
	c.draw_seed_for_replay = func() -> String: return ""
	c.start(gun, 17, 0, "balanced", 4, "work", true)
	if not deck.is_empty(): c.model.s.deck = deck.duplicate()
	c.advance_departure(true)
	check(c.enter(int(c.choices()[0].id)), "enter the real production combat")
	c.model.s.enemies = [{"kind": "runner", "name": "QA target", "hp": 2000, "max_hp": 2000,
		"def": 0, "speed": 0, "distance": 100, "burn": 0, "lane": 0}]
	c.model.s.reinforcements = []
	c.model.s.encounter_total = 1
	c.model.s.deployed = 1
	c.model.s.wave = 1
	return c

func exhaust(c: Live) -> bool:
	for _step in 300:
		if c.model.can_recycle(): return true
		if c.model.s.phase != "ready": break
		if not check(act(c.model, pick_action(c.model)), "spend the current cycle through legal commands"): return false
	return check(false, "reach a manual recycle after spending the attack rounds")

func ownership(m: Model) -> Array:
	var cards: Array = m.s.magazine + m.s.hand + m.s.draw + m.s.discard + m.s.get("held_front", [])
	cards.sort()
	return cards

func check_repeated_cycles() -> void:
	for gun in Model.Content.GUNS:
		var c := rig(gun)
		var original: Array = c.model.s.deck.duplicate()
		original.sort()
		for cycle in range(1, 4):
			if not exhaust(c): break
			var m: Model = c.model
			check(not m.can_emergency_resupply() and not m.emergency_resupply(), "recycle run cannot generate emergency basics")
			check(ownership(m) == original, "spent cycle conserves owned ammunition " + gun)
			var spent_before := Model.Reserve.spent(m.s)
			var heat_before: int = m.s.heat
			var turns_before: int = m.s.turns
			var snapshot := m.serialized_state()
			var preview := Forecast.reload_now(m.s)
			check(m.serialized_state() == snapshot, "forecast leaves live RNG and ammunition intact")
			var resumed = reopen(c, "before_recycle_%s_%d" % [gun, cycle])
			if resumed == null: break
			if not check(m.reload_magazine() and resumed.model.reload_magazine(), "manual recycle completes before and after resume"): break
			check(m.s.magazine == resumed.model.s.magazine and m.s.draw == resumed.model.s.draw and m.s.rng_state == resumed.model.s.rng_state,
				"resume reproduces the next shuffle " + gun)
			check(int(m.s.recycles) == cycle and int(m.s.emergency_uses) == 0, "cycle count records a completed shuffle")
			check(int(m.s.turns) - turns_before == m.reload_cost() and int(m.s.heat) == heat_before, "recycle pays ordinary reload time and retains heat")
			check(int(preview.turns) == int(m.s.turns) - turns_before and preview.phase == m.s.phase and int(preview.temperature_after) == int(m.s.heat),
				"reload forecast matches recycle resolution")
			check(Model.Reserve.spent(m.s) == spent_before and ownership(m) == original, "shuffle keeps cumulative expenditure and every physical card")
			check(not m.s.magazine.is_empty() and (m.s.magazine + m.s.draw).any(func(id): return Model.Content.source_id(id) != "basic"),
				"the next cycle can use the owned special rounds")
			var receipt := c.ammunition_credit()
			check(int(receipt.used) == spent_before and not receipt.emergency and int(receipt.deduction) == 0, "settlement measures all cycles without an emergency deduction")
			check(reopen(c, "after_recycle_%s_%d" % [gun, cycle]) != null, "completed recycle survives campaign restore")

func check_supports() -> void:
	var deck := ["basic_p2", "basic_p2", "pierce_p1", "precise_p1", "bore_starter", "arc_starter", "charge", "charge", "cool", "cool", "prepare", "prepare", "vent", "sequence"]
	var c := rig("single", deck)
	var m: Model = c.model
	m.s.magazine = ["prepare", "basic_p2"]
	m.s.draw = deck.duplicate()
	m.s.draw.erase("prepare")
	m.s.draw.erase("basic_p2")
	m.s.magazine_loaded = m.s.magazine.duplicate()
	m.s.fire_heat_trial.rounds = 1
	check(m.fire() and m.s.held_front == ["basic_p2"], "reservation keeps an owned attack round for the next magazine")
	check(not m.can_recycle(), "held attack rounds must be used before recycling")
	check(reopen(c, "held_round") != null, "reserved ownership is save valid")
	if not exhaust(c): return
	var original := deck.duplicate()
	original.sort()
	check(m.reload_magazine() and ownership(m) == original, "recycle retains unfired support rounds and reservations")
	var supports := rig("single", ["cool", "cool", "cool", "cool", "charge", "charge", "charge", "charge"])
	supports.model.s.fire_heat_trial.rounds = 1
	check(supports.model.fire() and supports.model.can_recycle() and supports.model.reload_magazine(), "a support-only deck retains a legal reload action")
	var winner := rig("single", deck)
	var winning_model: Model = winner.model
	winning_model.s.magazine = ["prepare", "basic_p2", "basic_p2"]
	winning_model.s.draw = deck.duplicate()
	for id in winning_model.s.magazine: winning_model.s.draw.erase(id)
	winning_model.s.magazine_loaded = winning_model.s.magazine.duplicate()
	winning_model.s.fire_heat_trial.rounds = 1
	check(winning_model.fire() and not winning_model.s.held_front.is_empty(), "reserve an attack before the last enemy falls")
	winning_model.s.enemies[0].hp = 1
	check(winning_model.fire() and winning_model.s.phase == "reward", "win while a reserved round remains")
	winner.sync_combat()
	var settled = reopen(winner, "reserved_victory")
	check(settled != null and settled.model.s.held_front.is_empty(), "settlement reconciles reserved rounds with the full owned deck")
	var previous: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(audit_output.path_join("reserved_victory.json")))
	previous.combat.held_front = ["basic_p2"]
	var migrated := Live.new()
	check(migrated.restore_state(previous) and migrated.model.s.held_front.is_empty() and migrated.s.credits == winner.s.credits,
		"older settled reservations reconcile without changing rewards")

func check_partial_outcomes() -> void:
	for win in [true, false]:
		var c := rig()
		if not exhaust(c): continue
		var m: Model = c.model
		if win:
			m.s.enemies[0].hp = 1
			m.s.enemies[0].burn = 1
		else:
			m.s.enemies[0].distance = 1
			m.s.enemies[0].speed = 1
		var rng_before: String = m.s.rng_state
		check(m.reload_magazine(), "resolve a recycle interrupted by combat end")
		check(m.s.phase == ("reward" if win else "lost"), "burn victory or contact resolves before refilling")
		check(int(m.s.recycles) == 0 and m.s.rng_state == rng_before and int(m.last_reload_detail.recycled) == 0, "interrupted refill does not shuffle or create a cycle")
		if win:
			var used := Model.Reserve.spent(m.s)
			c.sync_combat()
			check(int(c.combat_credit_receipt().used) == used, "victory payout preserves expenditure")
			var resumed = reopen(c, "recycle_burn_victory")
			if resumed != null: check(Model.Reserve.spent(resumed.model.s) == used, "settled save retains expenditure after zone normalization")

func check_previous_rules() -> void:
	var c := rig()
	if not exhaust(c): return
	for key in ["recycle_version", "recycles", "spent_rounds"]: c.model.s.erase(key)
	check(c.model.can_emergency_resupply() and not c.model.can_recycle(), "previous active encounters keep emergency supply")
	check(c.model.emergency_resupply() and int(c.model.s.emergency_uses) == 1, "previous supply command grants its original ammunition")
	check(reopen(c, "legacy_emergency") != null, "previous emergency encounter restores")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/ammo_recycle_20261119/"): quit(2); return
	audit_output = OS.get_environment("QA_OUTPUT_DIR")
	check_repeated_cycles()
	check_supports()
	check_partial_outcomes()
	check_previous_rules()
	print("AMMO RECYCLE RULES checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
