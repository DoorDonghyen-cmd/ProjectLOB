extends "res://tests/balance_review_rules.gd"
## 2구역 압력공 후속 발사 준비 (2026-11-15, launch master M6). The first shell keeps the
## 2-action preparation; after a shell is gone the worker prepares Workers.PRESSURE_REARM_ACTIONS.
## Old entries without the key keep the old 2-action re-preparation.
const Workers = preload("res://redesign/foundry_workers.gd")
const Ranged = preload("res://redesign/ranged.gd")
const Builder = preload("res://redesign/campaign_content.gd")

func pressure_setup(tuned: bool):
	var m = current(["basic_p2", "basic_p2", "basic_p2", "basic_p2"], [], "single")
	var shooter: Dictionary = Builder._enemy(Workers.worker(Workers.PRESSURE, 9, 46))
	var walker: Dictionary = Builder._enemy(Workers.worker("labor_effigy", 30, 40))
	m.s.enemies = [walker, shooter]
	if tuned: Workers.tune_pressure(m.s.enemies)
	m.s.reinforcements = []; m.s.encounter_total = 2; m.s.deployed = 2
	return m

## Advance one enemy action at a time until the shooter launches; returns the actions taken.
func until_launch(m, limit: int = 30) -> int:
	for step in range(1, limit + 1):
		var events: Array = m._advance(1, true)
		if events.any(func(v): return v.get("kind", "") == "projectile_launch"): return step
	return -1

func check_patrol_health() -> void:
	var formation := [
		Builder._enemy(Workers.worker("labor_effigy", 14, 32)),
		Builder._enemy(Workers.worker("mold_worker", 20, 36)),
		Builder._enemy(Workers.worker("ash_catcher", 8, 38)),
		Builder._enemy(Workers.worker(Workers.PRESSURE, 18, 30)),
		Builder._enemy(Workers.worker("mold_worker", 17, 39)),
	]
	formation[1].def = 3
	formation[4].def = 3
	var original := formation.duplicate(true)
	for floor in [1, 2, 3]:
		var patrol := original.duplicate(true)
		Workers.tune_normal_health({"kind": "combat", "floor": floor}, patrol)
		check(patrol.map(func(e): return e.hp) == [9, 12, 5, 15, 10], "opening patrol health on floor %d" % floor)
		check(patrol.all(func(e): return e.hp == e.max_hp) and int(patrol[1].def) == 2, "opening patrol caps armor and starts at full health")
		check(int(patrol[3].ranged_left) == int(original[3].ranged_left) and int(patrol[3].distance) == 30,
			"opening patrol keeps the pressure shot and its distance")
	for node in [{"kind": "combat", "floor": 3, "elite": true}, {"kind": "boss", "floor": 3}, {"kind": "event", "floor": 3}]:
		var other := original.duplicate(true)
		Workers.tune_normal_health(node, other)
		check(other == original, "opening patrol reduction excludes " + str(node))
	var middle := [
		Builder._enemy(Workers.worker("labor_effigy", 16, 32)),
		Builder._enemy(Workers.worker("mold_worker", 23, 36)),
		Builder._enemy(Workers.worker(Workers.PRESSURE, 20, 30)),
		Builder._enemy(Workers.worker("ash_catcher", 8, 42)),
		Builder._enemy(Workers.worker("mold_worker", 17, 39)),
	]
	middle[1].def = 3
	middle[4].def = 3
	for floor in [4, 5, 6]:
		var patrol := middle.duplicate(true)
		Workers.tune_normal_health({"kind": "combat", "floor": floor}, patrol)
		check(patrol.map(func(e): return e.hp) == [9, 14, 15, 5, 8], "middle patrol raises only the lead mold's health on floor %d" % floor)
		check(patrol.all(func(e): return e.hp == e.max_hp), "middle patrol starts at full health")
		check(int(patrol[1].def) == 2 and int(patrol[4].def) == 2, "middle patrol front and reserve mold armor")
		check(int(patrol[2].ranged_left) == Ranged.PREPARE_TURNS and int(patrol[2].distance) == 30, "middle patrol pressure timing and distance")

func check_upper_patrol_health() -> void:
	var formation := [
		Builder._enemy(Workers.worker("labor_effigy", 18, 32)),
		Builder._enemy(Workers.worker("mold_worker", 26, 36)),
		Builder._enemy(Workers.worker(Workers.PRESSURE, 22, 30)),
		Builder._enemy(Workers.worker("ash_catcher", 8, 42)),
		Builder._enemy(Workers.worker("mold_worker", 17, 39)),
		Builder._enemy(Workers.worker("labor_effigy", 16, 42)),
	]
	formation[1].def = 3
	formation[4].def = 3
	var elite := formation.duplicate(true)
	Workers.tune_normal_health({"kind": "combat", "floor": 7, "elite": true}, elite)
	check(elite == formation, "seventh patrol reduction excludes elites")
	for floor in [7, 8]:
		var patrol := formation.duplicate(true)
		Workers.tune_normal_health({"kind": "combat", "floor": floor}, patrol)
		check(patrol.map(func(e): return e.hp) == [9, 14, 16, 5, 8, 8], "upper patrol raises only the lead mold's health on floor %d" % floor)
		check(patrol.all(func(e): return e.hp == e.max_hp) and int(patrol[1].def) == 2 and int(patrol[4].def) == 2,
			"upper patrol starts at full health and caps both molds' armor")
		check(int(patrol[2].ranged_left) == Ranged.PREPARE_TURNS and int(patrol[2].distance) == 30,
			"upper patrol keeps pressure timing and distance")

func check_patrol_entries() -> void:
	var c := Campaign.new()
	c.start("single", 17, 0, "balanced", 4, "work", true)
	c.s.region = 1
	c.advance_departure(true)
	for node in c.current_nodes():
		if node.kind != "combat" or node.get("elite", false): continue
		var floor := int(node.floor)
		c.s.node = int(node.id)
		c.s.floor = floor
		c._begin_combat(node)
		var enemies: Array = c.model.s.enemies + c.model.s.reinforcements
		var molds := enemies.filter(func(e): return e.species == "mold_worker")
		var expected: Array = [12] if floor <= 3 else [14, 8]
		check(molds.map(func(e): return e.hp) == expected, "real patrol entry uses the stage's mold HP on floor %d" % floor)
		check(molds.all(func(e): return e.hp == e.max_hp and int(e.def) == 2), "real patrol mold HP and armor on floor %d" % floor)
		restore_check(c.model)

func check_leader_entries() -> void:
	var c := Campaign.new()
	c.start("single", 17, 0, "balanced", 4, "work", true)
	c.s.region = 1
	c.advance_departure(true)
	var nodes := c.current_nodes()
	for rank in ["elite", "boss"]:
		var index := nodes.find_custom(func(node): return Campaign.Content.room_kind(node) == rank)
		check(index >= 0, "foundry map has " + rank)
		if index < 0: continue
		var node: Dictionary = nodes[index]
		var formation := Builder.encounter_pack(node, 17, "single", 0, 0, c.s.roster_version, c.s.combat_revision)
		var base: Array = formation.active + formation.reserve
		c.s.node = int(node.id)
		c.s.floor = int(node.floor)
		c._begin_combat(node)
		var actual: Array = c.model.s.enemies + c.model.s.reinforcements
		check(actual.size() == base.size(), rank + " keeps the full formation")
		for i in range(actual.size()):
			var is_leader := i == 0
			var expected := int(base[i].hp)
			if is_leader and rank == "elite":
				expected = ceili(expected * Model.MagazineBuild.hp_scale(base[i], Model.MagazineBuild.HP_SCALE.elite))
			check(int(actual[i].hp) == expected and actual[i].hp == actual[i].max_hp,
				rank + " uses the leader multiplier only for the leader")
			if str(actual[i].species) != Workers.PRESSURE: continue
			check(int(actual[i].ranged_left) == 2 and int(actual[i].ranged_rearm) == Workers.PRESSURE_REARM_ACTIONS,
				rank + " keeps the pressure worker clocks")
		if rank == "boss":
			check(int(actual[0].distance) == int(base[0].distance), "overseer retains its opening distance")
		restore_check(c.model)

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\", "/").contains("/qa_runtime/foundry_pressure_20261115/"): quit(2); return
	check_patrol_health()
	check_upper_patrol_health()
	check_patrol_entries()
	check_leader_entries()
	var rearm: int = Workers.PRESSURE_REARM_ACTIONS
	check(rearm == 10 and Workers.rearm_actions() == rearm, "follow-up preparation is 10 actions")
	for tuned in [true, false]:
		var m = pressure_setup(tuned)
		var shooter: Dictionary = m.s.enemies[1]
		var walker: Dictionary = m.s.enemies[0]
		check(shooter.has("ranged_rearm") == tuned and (not tuned or int(shooter.ranged_rearm) == rearm), "tune marks only the pressure worker (tuned=%s)" % tuned)
		check(not walker.has("ranged_rearm"), "other workers carry no rearm")
		restore_check(m)
		check(until_launch(m) == 2, "first shell still launches after 2 actions (tuned=%s)" % tuned)
		check(Ranged.active(m.s).size() == 1, "one shell in flight")
		restore_check(m)
		# Real interception: the shell is the nearest target once it closes in.
		var intercepted := false
		for attempt in range(6):
			if Ranged.active(m.s).is_empty(): break
			if m.s.magazine.is_empty(): check(m.reload_magazine(), "reload during interception")
			m.s.fire_heat_trial.rounds = 1
			check(m.fire(), "fire at the shell")
			for result in m.s.history.back().detail.get("results", []):
				intercepted = intercepted or bool(result.get("intercept", false))
		check(intercepted and Ranged.active(m.s).is_empty(), "shell intercepted by a real shot (tuned=%s)" % tuned)
		restore_check(m)
		var next := until_launch(m)
		# The intercepting shot's enemy action already spent the 1-action recovery.
		var expected: int = rearm if tuned else Ranged.PREPARE_TURNS
		check(next == expected, "follow-up shell launches %d actions after interception (tuned=%s, got %d)" % [expected, tuned, next])
		restore_check(m)
	# A save with a different rearm than the rule is rejected; the key on another species too.
	var bad = pressure_setup(true)
	bad.s.enemies[1].ranged_rearm = 2
	var copy = Model.new()
	check(not copy.restore_state(canonical(bad.s)), "mismatched pressure-worker rearm is rejected")
	bad = pressure_setup(true)
	bad.s.enemies[0].ranged_rearm = rearm
	copy = Model.new()
	check(not copy.restore_state(canonical(bad.s)), "rearm on a non-shooter is rejected")
	# Public detail names the follow-up preparation.
	var described: Dictionary = pressure_setup(true).s.enemies[1]
	check(Content._enemy_rule(described).contains("다음 발사까지 %d행동 준비" % rearm), "enemy detail states the follow-up preparation")
	check(not Content._enemy_rule(pressure_setup(false).s.enemies[1]).contains("다음 발사까지"), "old entries keep the old detail")
	# 11-19 projectile naming removed the permanent 압력탄 label. Keep checking
	# both preparation time and the 행동 unit against the current player text.
	check(Content._enemy_rule(described).contains("2행동 준비 후 발사체 발사") and not Content._enemy_rule(described).contains("턴"), "detail uses the 행동 unit")
	FileAccess.open(output.path_join("foundry_pressure.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures}, "  "))
	print("FOUNDRY PRESSURE RULES COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
