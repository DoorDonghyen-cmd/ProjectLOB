extends "res://tests/fire_heat_rules.gd"

const ShieldData = preload("res://redesign/samples/elite_shield_trial_data.gd")
const House = ShieldData.House

func fire_one(m) -> Dictionary:
	m.s.fire_heat_trial.rounds = 1
	return verify_fire(m).results[0]

func no_iron_victory() -> void:
	var m = ShieldData.make(House.PIERCE_ONLY, ["basic_p2", "basic_p2", "basic_p2", "basic_p2", "basic_p2", "basic_p2"]).model
	check(m.reload_magazine() and m.s.enemies[0].barrier == 0, "a normal two-action magazine swap opens strict shield with no iron")
	for action in range(14):
		if m.s.phase != "ready": break
		if m.s.magazine.is_empty() or (m.s.enemies[0].hp > 0 and m.s.enemies[0].barrier > 0):
			if m.s.heat > 0 and not m.s.magazine.is_empty():
				check(m.cool_magazine(), "basic deck waits with real cooling")
			else:
				check(m.reload_magazine(), "basic deck waits with real replacement")
		else:
			m.s.fire_heat_trial.rounds = 2
			verify_fire(m)
	check(m.s.phase == "reward" and not m.s.deck.any(func(id): return Content.source_id(id) == "pierce"), "strict trial is winnable with a legal deck of only basic rounds")

func check_campaign_elite() -> void:
	var campaign := ShieldData.enter_elite()
	check(campaign != null, "enter a real elite node")
	if campaign == null: return
	var model = campaign.model
	var elite: Dictionary = model.s.enemies[0]
	check(model.s.encounter_total == 6 and elite.species == House.ELITE and not elite.has("shield_trial"), "campaign enters the full elite formation without a trial marker")
	check(elite.barrier == 3 and elite.shield_open_left == 2, "live elite spawns with three shield stacks and two actions")
	check(House.exposure(elite) == 5, "live elite opens for longer")
	var other_enemies: Array = model.s.enemies.slice(1) + model.s.reinforcements
	check(other_enemies.all(func(e): return House.shield_rule(e).is_empty()), "other enemies retain their original shield rules")
	var legacy_path := output.path_join("live_elite_legacy.json")
	elite.noble_version = 1
	elite.erase("shield_open_left")
	check(campaign.save(legacy_path) == OK, "previous mid-encounter shape can be saved")
	var legacy := ShieldData.Campaign.new()
	check(legacy.restore(legacy_path) and House.strip(legacy.model.s.enemies[0], 1, "basic") == 1, "an already-started legacy battle resumes with its original shield")
	elite.noble_version = House.TUNED_VERSION
	elite.shield_open_left = House.SHIELD_OPEN_DELAY
	fire_one(model)
	check(elite.barrier == 3 and elite.shield_open_left == 1, "first live action advances the countdown")
	var path := output.path_join("live_elite_countdown.json")
	check(campaign.save(path) == OK, "live elite countdown saves through campaign")
	var resumed := ShieldData.Campaign.new()
	var restored := resumed.restore(path)
	check(restored, "live elite save resumes")
	if not restored: return
	var resumed_elite: Dictionary = resumed.model.s.enemies[0]
	check(resumed_elite.shield_open_left == 1 and resumed.model.cool_magazine(), "cooling after resuming spends the remaining guard action")
	check(resumed_elite.barrier == 0 and resumed_elite.exposure_left == 5, "resumed live elite opens on schedule")
	var old_open := resumed_elite.duplicate()
	old_open.noble_version = 1
	check(not House.valid(old_open), "old saved elites are still limited to their original exposure")
	old_open.exposure_left = 3
	check(House.valid(old_open), "an old saved open elite retains its original countdown")
	var preview := resumed_elite.duplicate()
	for action in range(4): House.movement(preview)
	check(preview.barrier == 0 and preview.exposure_left == 1, "the elite is still exposed after four actions")
	check(House.movement(preview).action == "rearm" and preview.barrier == 3 and preview.shield_open_left == 2, "the fifth action restores all stacks and the guard countdown")

func check_campaign_elite_approach() -> void:
	var campaign := ShieldData.enter_elite("amplifier")
	check(campaign != null, "enter a real Spike elite battle")
	if campaign == null: return
	var m = campaign.model
	var chief: Dictionary = m.s.enemies[0]
	var attendant: Dictionary = m.s.enemies[1]
	var noble: Dictionary = m.s.enemies[2]
	var guard: Dictionary = m.s.enemies[3]
	check(attendant.distance < chief.distance and chief.distance < noble.distance and chief.distance < guard.distance,
		"the front attendant screens the opening, with the chief ahead of the shields and gunner")
	check(noble.barrier == 1 and m.s.reinforcements[1].barrier == 1 and chief.barrier == 3,
		"shield escorts start and rearm with one stack; the chief starts with three")
	for enemy in m.s.enemies + m.s.reinforcements:
		check(House.valid(enemy), "repositioned noble is a valid saved combatant")
	var save_path := output.path_join("elite_new_formation.json")
	var saved := ShieldData.Campaign.new()
	check(campaign.save(save_path) == OK and saved.restore(save_path), "new elite formation survives a campaign save")
	check(canonical(saved.model.s.enemies) == canonical(m.s.enemies)
		and canonical(saved.model.s.reinforcements) == canonical(m.s.reinforcements), "save restores exact opening and reserve placement")

	ShieldData.Setup.load_magazine(m, ["pierce_p2_power", "basic_p2", "pierce_p2_power_c", "basic_p2", "basic_p2"])
	attendant.hp = 1
	check(fire_one(m).target == 1 and attendant.hp == 0, "the opening shot clears the front attendant")
	check(m.cool_magazine(), "cool while the chief's shield finishes opening")
	check(chief.barrier == 0 and chief.exposure_left == 5, "the first five-action window opens on schedule")
	var incoming := Model.Ranged.active(m.s)
	check(incoming.size() == 1 and int(incoming[0].source) == 3, "the guard launches during the first exposure")
	var shot := fire_one(m)
	check(int(shot.target) == 0 and int(shot.damage) > 0 and int(chief.hp) < int(chief.max_hp), "Spike's next shot actually hits the exposed chief")
	for swap in range(5):
		if m.s.phase != "ready": break
		check(m.reload_magazine(), "reloading spends time while the pressure round is in flight")
	check(m.s.phase == "lost" and m.s.loss_reason == "projectile", "ignoring the guard's active projectile can still end a run")

func check_guard_followup() -> void:
	var campaign := ShieldData.enter_elite("amplifier")
	check(campaign != null, "enter the elite guard cadence fixture")
	if campaign == null: return
	var state: Dictionary = canonical(campaign.model.s)
	var guard: Dictionary = state.enemies[3]
	check(guard.ranged_left == Model.Ranged.PREPARE_TURNS and guard.ranged_rearm == House.PRESSURE_REARM_ACTIONS,
		"the opening and follow-up countdowns are independent")
	var old_state := state.duplicate(true)
	old_state.enemies[3].erase("ranged_rearm")
	var invalid := state.duplicate(true)
	invalid.enemies[3].ranged_left = House.PRESSURE_REARM_ACTIONS
	check(not Model.new().restore_state(invalid), "first launch cannot load with the longer countdown")
	invalid = state.duplicate(true)
	invalid.enemies[3].ranged_rearm = "15"
	check(not Model.new().restore_state(invalid), "non-numeric follow-up countdown is rejected")

	for opening in [state, old_state]:
		var expected := int(opening.enemies[3].get("ranged_rearm", Model.Ranged.PREPARE_TURNS))
		check(Model.Ranged.advance(opening, 0).any(func(event): return event.kind == "ranged_prepare" and event.left == 1),
			"first launch is still one action away after the first action")
		check(Model.Ranged.advance(opening, 0).any(func(event): return event.kind == "projectile_launch"),
			"first shot launches on the second action")
		Model.Ranged.advance(opening, 0)
		check(opening.enemies[3].ranged_phase == "waiting", "the guard waits while the shot is flying")
		opening.projectiles[0].hp = 0
		var events := Model.Ranged.advance(opening, 0)
		check(events.any(func(event): return event.kind == "ranged_recover" and event.left == expected),
			"interception starts the actual countdown shown by the HUD")
		check(Model.Ranged.intent(opening.enemies[3]) == "발사까지 %d행동" % expected, "intent uses the new countdown")
		var restored := Model.new()
		check(restored.restore_state(canonical(opening)), "both old and new follow-up countdowns resume")
		if restored.s.is_empty(): continue
		for action in range(expected - 1):
			Model.Ranged.advance(restored.s, 0)
			check(Model.Ranged.active(restored.s).is_empty(), "no follow-up while preparation is in progress")
		check(Model.Ranged.advance(restored.s, 0).any(func(event): return event.kind == "projectile_launch"),
			"the next shot launches exactly when the saved countdown ends")

func check_escort_exposure() -> void:
	var campaign := ShieldData.enter_elite("amplifier")
	check(campaign != null, "enter the extended escort exposure fixture")
	if campaign == null: return
	var state: Dictionary = canonical(campaign.model.s)
	for escort in [state.enemies[2], state.reinforcements[1]]:
		check(House.exposure(escort) == 8, "both the opening and reserve shield escorts expose for eight actions")
		var legacy: Dictionary = escort.duplicate(true)
		legacy.erase("escort_exposure")
		House.strip(legacy, int(legacy.barrier))
		check(legacy.exposure_left == 3 and House.valid(legacy), "previous escort saves still rearm after three actions")
		check(House.strip(escort, int(escort.barrier)) == 1 and escort.barrier == 0,
			"breaking the escort shield starts the longer counterattack")
		for action in range(3): House.movement(escort)
		check(escort.exposure_left == 5 and escort.barrier == 0, "the shot and a two-action reload leave five actions exposed")
		check(House.intent(escort, false).contains("5행동"), "the exposure countdown is visible")
		check(Model.new().restore_state(canonical(state)), "a long open shield restores in both the front and reserve")
		for action in range(4): House.movement(escort)
		check(escort.exposure_left == 1, "the escort is exposed through the seventh action")
		check(House.movement(escort).action == "rearm" and escort.barrier == 1, "the shield returns on the eighth action")
	var bad := state.duplicate(true)
	bad.enemies[0].escort_exposure = House.ESCORT_EXPOSURE_ACTIONS
	check(not Model.new().restore_state(bad), "the chief cannot load an escort exposure timer")

func check_campaign_shield_formation() -> void:
	var campaign := ShieldData.Campaign.new()
	campaign.start("amplifier", 17, 0, "balanced", 4, "carrier", true)
	campaign.s.region = 3
	var normal: Array = campaign.choices().filter(func(room): return room.kind == "combat" and not room.get("elite", false))
	if normal.is_empty() or not campaign.enter(int(normal[0].id)):
		check(false, "enter a live ordinary noble patrol")
		return
	var model = campaign.model
	var shielded: Array = (model.s.enemies + model.s.reinforcements).filter(House.shielded)
	check(shielded.size() == 2 and shielded.all(func(enemy): return enemy.barrier == 1 and enemy.barrier_max == 1 and House.valid(enemy)), "regular front and reserve shields use one stack")
	check(Model.new().restore_state(canonical(model.s)), "normal shields serialize at one stack")
	check(shielded.all(func(enemy): return House.exposure(enemy) == 8), "regular noble patrols use the longer escort window")
	check((model.s.enemies + model.s.reinforcements).all(func(enemy): return not enemy.has("ranged_rearm")), "ordinary patrols keep their ranged cadence")
	var boss: Dictionary = campaign.current_nodes().filter(func(room): return room.kind == "boss")[0]
	campaign.s.node = int(boss.id)
	campaign.s.floor = int(boss.floor)
	campaign._begin_combat(boss)
	var marquis: Dictionary = model.s.enemies[0]
	var guard: Dictionary = model.s.enemies[3]
	check(marquis.barrier_max == 4 and House.shield_rule(marquis).is_empty(), "the marquis retains four stacks vulnerable to ordinary hits")
	check(marquis.shield_open_left == 3 and House.exposure(marquis) == 9, "the marquis starts a three-action shield with nine actions of exposure")
	check(House.exposure(model.s.enemies[2]) == 8 and model.s.enemies[2].barrier_max == 2, "the marquis escort keeps both shield stacks and gains the longer exposure")
	check(guard.ranged_left == 9 and guard.ranged_rearm == 15, "the marquis guard delays the first and follow-up launches")
	var legacy: Dictionary = canonical(model.s)
	legacy.enemies[0].erase("shield_open_left")
	legacy.enemies[3].erase("ranged_rearm")
	legacy.enemies[3].ranged_left = 2
	check(Model.new().restore_state(legacy) and House.exposure(legacy.enemies[0]) == 5, "an existing fight still loads with the old marquis timing")
	var ordinary_hit := marquis.duplicate()
	check(House.strip(ordinary_hit, 1, "basic") == 1, "an ordinary shot can still chip the marquis shield")
	check(Model.new().restore_state(canonical(model.s)), "the boss opening countdown and guard survive serialization")
	var simultaneous := Model.new()
	var copied := simultaneous.restore_state(canonical(model.s))
	check(copied, "the same-action scenario restores the live opening")
	if copied:
		var future_boss: Dictionary = simultaneous.s.enemies[0]
		House.strip(future_boss, 4)
		future_boss.exposure_left = 1
		simultaneous.s.enemies[3].ranged_left = 1
		var overlap: Array = simultaneous._advance(1)
		check(future_boss.barrier == 0 and overlap.any(func(event): return event.kind == "projectile_launch"), "a new launch also postpones a same-action shield rearm")
	model._advance(3)
	check(marquis.barrier == 0 and marquis.exposure_left == 9, "the first shield opens on the third enemy action")
	model._advance(5)
	check(Model.Ranged.active(model.s).is_empty(), "the guard holds its first pressure shot until action nine")
	model._advance(1)
	check(Model.Ranged.active(model.s).size() == 1, "the pressure shot launches while the marquis is exposed")
	model._advance(3)
	check(marquis.exposure_left == 1 and marquis.barrier == 0 and House.intent(marquis, false, true) == "요격 후 재차폐", "the last exposed action waits for the incoming shot")
	var path := output.path_join("marquis_pressure_hold.json")
	var m := Model.new()
	var loaded := model.save_run(path) == OK and m.restore_run(path)
	check(loaded, "saving mid-flight preserves the marquis delay and the pressure shot")
	if not loaded: return
	var waiting: Dictionary = m.s.enemies[0]
	check(m._advance(1).any(func(event): return event.get("action", "") == "pressure_hold"), "the shield stays open while the pressure shot advances")
	check(waiting.barrier == 0 and waiting.exposure_left == 1, "the delay does not spend the final exposed action")
	m.s.projectiles[0].distance = 1
	ShieldData.Setup.load_magazine(m, ["basic_p2"])
	var distance := int(waiting.distance)
	var shot := verify_fire(m)
	check(shot.results[0].get("intercept", false) and Model.Ranged.active(m.s).is_empty(), "the next public shot intercepts the pressure round")
	var events: Array = shot.advance_events
	check(waiting.barrier == 4 and waiting.shield_open_left == 4 and waiting.distance == distance - 4, "after interception the shield and forward surge return")
	check(events.any(func(event): return event.kind == "ranged_recover" and event.left == 15), "interception starts the guard's follow-up timer")
	m._advance(4)
	check(waiting.barrier == 0 and waiting.exposure_left == 9, "the rebuilt shield opens again on the fourth action")

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\", "/").contains("/qa_runtime/elite_shield_trial/"): quit(2); return
	var a := ShieldData.make(House.PIERCE_WEAK)
	var b := ShieldData.make(House.PIERCE_ONLY)
	if a == null or b == null: push_error("could not enter the elite trial room"); quit(2); return
	check(a.s.node == b.s.node and a.model.s.magazine == b.model.s.magazine and a.model.s.enemies[0].hp == b.model.s.enemies[0].hp, "A/B starts with identical room, magazine and HP")
	var a_round := fire_one(a.model)
	var b_round := fire_one(b.model)
	check(a_round.barrier_removed == 1 and a_round.damage == 0 and a.model.s.enemies[0].barrier == 2, "A ordinary hit chips one stack")
	check(b_round.barrier_removed == 0 and b_round.damage == 0 and b.model.s.enemies[0].barrier == 3 and b.model.s.enemies[0].shield_open_left == 1, "B ordinary hit leaves shield intact and only elapsed action advances its timer")
	var path := output.path_join("strict_mid_guard.json")
	check(b.save(path) == OK, "campaign saves strict guard countdown")
	var resumed = ShieldData.Campaign.new()
	check(resumed.restore(path) and int(resumed.model.s.enemies[0].shield_open_left) == 1, "campaign restores the exact countdown")
	check(b.model.cool_magazine() and int(b.model.s.enemies[0].exposure_left) == 3, "second enemy action opens strict shield for three actions")
	check(fire_one(b.model).damage > 0, "normal bullet damages the exposed body")
	var events: Array = b.model._advance(2)
	check(b.model.s.enemies[0].barrier == 3 and b.model.s.enemies[0].shield_open_left == 2 and events.any(func(event): return event.kind == "noble_state" and event.action == "rearm"), "rearm resets all stacks and starts a fresh countdown")
	for variant in [House.PIERCE_WEAK, House.PIERCE_ONLY]:
		for id in ["pierce", "pierce_p2", "pierce_c"]:
			var m = ShieldData.make(variant, [id, "basic_p2"]).model
			var shot := fire_one(m)
			check(shot.barrier_removed == 2 and shot.damage == 0, "%s strips two without carrying through in %s" % [id, variant])
	var m = ShieldData.make(House.PIERCE_WEAK, ["precise", "basic_p2"]).model
	m.s.enemies[0].barrier = 1
	var partial := fire_one(m)
	check(partial.barrier_removed == 1 and partial.blocked_hits == 1 and partial.damage > 0, "following hit of one multi-hit round damages the opened body")
	m = ShieldData.make(House.PIERCE_ONLY, ["arc", "basic_p2"]).model
	m.s.equipped_parts = ["breaker"]
	check(fire_one(m).barrier_removed == 0, "electric hit and breaker cannot strip a strict shield")
	var invalid: Dictionary = canonical(m.s)
	invalid.enemies[0].shield_open_left = 0
	check(not Model.new().restore_state(invalid), "a closed strict shield with zero countdown is invalid")
	no_iron_victory()
	check_campaign_elite()
	check_campaign_elite_approach()
	check_guard_followup()
	check_escort_exposure()
	check_campaign_shield_formation()
	print("ELITE SHIELD RULES COMPLETE checks=%d failures=%d" % [checks, failures.size()]); quit(0 if failures.is_empty() else 1)
