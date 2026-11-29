extends "res://tests/growth_v2_climb.gd"
## Zone pressure measurement (2026-11-15, launch master M6): the growth_v2 climb with the careful
## play (largest volley that does not overheat, cool first, swap when empty, emergency when offered)
## for each of the seven guns, recording per battle the enemy actions, interceptions and the
## enemy actions spent on cooling / swapping / emergency. Real rewards, shops and gates; no
## injected state. The careful play is a fixed policy, not a human; it never ejects.

func command(c, item: Dictionary) -> bool:
	# Place roles (QA_PLACE_POLICY=grow, 2026-11-19): at a 공방 on map version 5, grow the drive when
	# possible, else modify a part, else the inherited refit.
	if OS.get_environment("QA_PLACE_POLICY") == "grow" and str(item.get("action", "")) == "resolve" and str(c.s.phase) == "supply" 			and c.node().get("workshop", false) and c.place_roles() and str(item.get("id", "")) in ["refit", "skip"] and not item.get("judged", false):
		if c.can_grow_drive(): item = {"action": "resolve", "id": "drive"}
		elif not c.workshop_part_options().is_empty(): item = {"action": "resolve", "id": "part_tune", "ammo": str(c.workshop_part_options()[0])}
	# QA_PLACE_POLICY=judge (2026-11-19, user: "판단 규칙으로 다시 재 줘"): try every free work the 공방
	# offers on a copy of the run, play the boss right after it ahead, and keep the cheapest.
	if OS.get_environment("QA_PLACE_POLICY") == "judge" and str(item.get("action", "")) == "resolve" and str(c.s.phase) == "supply" 			and c.node().get("workshop", false) and c.place_roles() and str(item.get("id", "")) in ["refit", "skip"] and not item.get("judged", false):
		item = judged_workshop(c, item)
	# QA_WORKSHOP_EXTRA (2026-11-19, paid extra works): before leaving a 공방, buy more works while
	# credits allow. judge = only when the look-ahead beats leaving; always = whenever a work is valid.
	if str(item.get("action", "")) == "leave" and not OS.get_environment("QA_WORKSHOP_EXTRA").is_empty() and c.workshop_extra_open():
		if not buy_extra_works(c): return false
	# 다듬기 (2026-11-20): a round reward with room replaces the weakest 일반탄 on v3, as the reward
	# screen's main button does.
	if str(item.get("action", "")) == "reward" and str(item.get("replace", "")).is_empty() and c.has_method("basic_swap_target"):
		var swap: String = c.basic_swap_target(str(item.get("id", "")))
		if not swap.is_empty() and c.reward_options().has(str(item.get("id", ""))):
			item = item.duplicate(); item.replace = swap
	# 정비 도구 (QA_TOOLS=use): the careful path's tool step, applied to the real run.
	if str(item.get("action", "")) == "tool":
		var used: bool = c.model.use_tool(int(item.slot), item.get("picks", []))
		c.sync_combat()
		if not check(used and roundtrip(c), "tool used " + str(item.get("tool", ""))): return false
		var tool_key := "%s/%d/%s" % [run_gun, run_seed, str(c.s.node)]
		# A tool can be the fight's first action, before late_balance_climb makes the row.
		if not metrics.has(tool_key): metrics[tool_key] = {"turns": 0, "forced_turns": 0, "fire": 0, "reload": 0, "cool": 0, "emergency": 0, "eject": 0, "burn_damage": 0, "remaining": 0}
		var tool_row: Dictionary = metrics[tool_key]
		if not tool_row.has("tools"): tool_row.tools = []
		tool_row.tools.append(str(item.get("tool", "")))
		commands.append(item.duplicate(true))
		return true
	play_command_hook(c, item)
	# A drive offered at the first gate (스플린터, 2026-11-15) is bought before leaving, as a player
	# would. The inherited policy only buys the bag or a copy, so other offers stay as before.
	if str(item.get("action", "")) == "gate_depart":
		var offer: String = c.gate_part_offer()
		if not offer.is_empty() and Ammo.DRIVE_PARTS.has(offer) and c.can_buy_gate_part(offer):
			check(c.buy_gate_part(offer) and roundtrip(c), "gate drive bought " + offer)
	var combat: bool = c.s.phase == "combat"
	var node: String = str(c.s.node)
	var prior_turns: int = int(c.model.s.turns)
	var accepted: bool = super.command(c, item)
	if not (accepted and combat and item.action in ["fire", "cool", "reload", "emergency"]): return accepted
	var key: String = "%s/%d/%s" % [run_gun, run_seed, node]
	var row: Dictionary = metrics.get(key, {})
	if row.is_empty(): return accepted
	for k in ["intercepts", "cool_turns", "reload_turns", "emergency_turns", "attack_shots", "support_shots"]:
		if not row.has(k): row[k] = 0
	var elapsed: int = int(before_save.turns) - prior_turns
	var detail: Dictionary = before_save.history.back().get("detail", {})
	match str(item.action):
		"fire":
			for shot in detail.get("results", []):
				row.intercepts += int(bool(shot.get("intercept", false)))
				if c.model.Content.is_attack(str(shot.get("id", ""))): row.attack_shots += 1
				else: row.support_shots += 1
			row.cool_turns += int(detail.get("forced_cooling", {}).get("elapsed", 0))
			row.reload_turns += int(detail.get("forced_reload", {}).get("elapsed", 0))
		"cool": row.cool_turns += elapsed
		"reload": row.reload_turns += elapsed
		"emergency": row.emergency_turns += elapsed
	if str(before_save.get("phase", "")) == "lost":
		row.loss = str(before_save.get("loss_reason", before_save.get("message", "")))
		row.loss_enemies = before_save.get("enemies", []).filter(func(e): return int(e.hp) > 0).map(func(e): return [str(e.get("species", "")), int(e.hp), int(e.distance)])
		row.loss_projectiles = c.model.Ranged.active(before_save).map(func(p): return [int(p.hp), int(p.distance)])
		row.loss_deck = before_save.get("deck", []).duplicate()
		row.loss_parts = before_save.get("equipped_parts", []).duplicate()
	return accepted

## The judged 공방 choice: each candidate work on a copied run, then the next fight (the boss on map
## version 5) played ahead by the careful policy; the fewest enemy actions wins (a loss counts high).
## Knows the fight's future draws, so it is an upper bound of a player reading the screen.
var judged_choices: Array = []

func judged_workshop(c, inherited: Dictionary, skip_first: bool = false, extra: bool = false) -> Dictionary:
	# Ties keep the earlier candidate. Skip goes last (a careful player does not leave a free work
	# unused when the look-ahead sees no difference); QA_JUDGE_SKIP=first puts it first (11-19 first run).
	var candidates: Array = []
	if str(inherited.id) == "refit": candidates.append(inherited)
	if c.can_grow_drive(): candidates.append({"action": "resolve", "id": "drive"})
	for part in c.workshop_part_options(): candidates.append({"action": "resolve", "id": "part_tune", "ammo": str(part)})
	# 탄환 강화 (2026-11-20): special rounds first, then basics; at most four to keep the look-ahead short.
	var twins: Array = c.compressible_ids()
	twins.sort_custom(func(a, b): return int(str(a).begins_with("basic")) < int(str(b).begins_with("basic")))
	for source in twins.slice(0, 4): candidates.append({"action": "resolve", "id": "compress", "ammo": str(source)})
	if skip_first or OS.get_environment("QA_JUDGE_SKIP") == "first": candidates.push_front({"action": "resolve", "id": "skip"})
	else: candidates.append({"action": "resolve", "id": "skip"})
	var best: Dictionary = inherited if not extra else {"action": "resolve", "id": "skip"}
	if Ammo.PartsV3.enabled(c.model.s): best = {"action": "resolve", "id": "skip"}
	var best_cost := 1 << 30
	var costs: Array = []
	for candidate in candidates:
		var trial = Campaign.new()
		trial.s = c.s.duplicate(true); trial.model.s = c.model.s.duplicate(true); trial.profile = c.profile.duplicate(true)
		# Skipping an extra work is just leaving (the free work is already done).
		var leave_only: bool = extra and str(candidate.id) == "skip"
		if not leave_only and not trial.resolve(str(candidate.id), str(candidate.get("ammo", "")), str(candidate.get("replace", ""))): continue
		if not trial.leave(): continue
		var next_fight: Array = trial.choices().filter(func(n): return str(n.kind) in ["combat", "boss"])
		if next_fight.is_empty() or not trial.enter(int(next_fight[0].id)) or str(trial.s.phase) != "combat": continue
		var cost: int = fight_cost(trial, trial.model)
		costs.append([str(candidate.id), str(candidate.get("ammo", "")), cost])
		if cost < best_cost:
			best_cost = cost
			best = candidate
	judged_choices.append({"node": int(c.s.node), "region": int(c.s.region) + 1, "costs": costs, "chosen": str(best.id), "extra": extra, "price": c.workshop_work_price() if extra else 0})
	return best

var extra_spent := 0
var extra_works := {}

## Paid extra works at this 공방 visit, chosen like the free one (judged_workshop).
func buy_extra_works(c) -> bool:
	var always := OS.get_environment("QA_WORKSHOP_EXTRA") == "always"
	while c.workshop_extra_open() and int(c.s.credits) >= c.workshop_work_price():
		var inherited := {"action": "resolve", "id": "skip"}
		var candidate := choose_ammo(c, c.workshop_ammo_options())
		var sources: Array = c.replaceable_basics()
		if not candidate.is_empty() and not sources.is_empty() and c.can_acquire_ammo(candidate, str(sources[0])):
			inherited = {"action": "resolve", "id": "refit", "ammo": candidate, "replace": str(sources[0])}
		var pick: Dictionary = judged_workshop(c, inherited, not always, true)
		if str(pick.id) == "skip": break
		var price: int = c.workshop_work_price()
		pick = pick.duplicate(); pick.judged = true
		if not command(c, pick): return false
		extra_spent += price
		extra_works[str(pick.id)] = int(extra_works.get(str(pick.id), 0)) + 1
	return true

## Free workshop work done in this run, by kind (from the campaign log).
func workshop_tally(c) -> Dictionary:
	var tally := {}
	for entry in c.s.get("log", []):
		if str(entry.get("action", "")) != "resolve": continue
		var choice := str(entry.get("detail", {}).get("choice", ""))
		if choice in ["refit", "compress", "remove", "bag", "part_tune", "drive"]: tally[choice] = int(tally.get(choice, 0)) + 1
	return tally

## QA_GRANT_DRIVE=gate: the drive arrives at the first gate (as a gate purchase would), not at the start.
var gate_granted := false

## QA_EPIC_FEED=1 (2026-11-23): holding an 에픽 that needs its own rounds, the policy takes those rounds
## first (up to 7), as a player building around it would. Without it 공명기·열폭주·분기 were measured on a
## deck gathered for another build (part_concentration report 6-1).
const EPIC_FEED := {"resonator": ["precise"], "inferno": ["bore", "spread"], "arc_splitter": ["arc"]}

func choose_ammo(c, options: Array) -> String:
	if OS.get_environment("QA_EPIC_FEED") == "1":
		for epic in EPIC_FEED:
			if not c.s.parts.has(epic): continue
			for family in EPIC_FEED[epic]:
				var held: int = c.model.s.deck.filter(func(id): return Ammo.source_id(str(id)) == family).size()
				if held >= 7: continue
				for id in options:
					if Ammo.source_id(str(id)) == family: return str(id)
	return super.choose_ammo(c, options)

func play_command_hook(c, item: Dictionary) -> void:
	if gate_granted or OS.get_environment("QA_GRANT_DRIVE") != "gate": return
	if str(item.get("action", "")) == "gate_depart" and int(c.s.region) == 0 and not c.s.parts.has(preferred_core):
		gate_granted = true
		c.s.parts.append(preferred_core)
		super.command(c, {"action": "equip", "id": preferred_core})

func _run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\", "/").contains("/qa_runtime/zone_pressure_20261115/"): quit(2); return
	solver = preload("res://tests/fire_control_solver.gd").new(); route_policy = "safe"; acquisition_policy = "refit"; rule_version = 3
	run_gun = OS.get_environment("QA_GUN"); run_seed = int(OS.get_environment("QA_SEED")); outfit_id = OS.get_environment("QA_OUTFIT")
	if run_gun.is_empty(): run_gun = "burst"
	if outfit_id.is_empty(): outfit_id = "carrier"
	if run_seed == 0: run_seed = 17
	growth = true
	economy_version = 1
	build_kind = {"heavy": "fire", "burst": "control", "single": "direct", "scatter": "control", "amplifier": "direct", "rewinder": "direct", "deadbolt": "direct"}[run_gun]; role_build = build_kind == "fire"
	preferred_core = Ammo.gun_engine(run_gun, true)
	# QA_BUILD=direct|control|fire (2026-11-23): another first round for the same gun (철갑탄 / 정밀탄 /
	# 천공탄). The policy above fixes it per gun, so the 철갑탄 lean of 리벳·스파이크·리와인더·데드볼트 is its own.
	if OS.get_environment("QA_BUILD") in ["direct", "control", "fire"]:
		build_kind = OS.get_environment("QA_BUILD"); role_build = build_kind == "fire"
	# QA_FOUNDRY_REARM=n: compare the 2구역 압력공 follow-up preparation (2 = the old rule).
	if not OS.get_environment("QA_FOUNDRY_REARM").is_empty():
		preload("res://redesign/foundry_workers.gd").rearm_override = int(OS.get_environment("QA_FOUNDRY_REARM"))
	var difficulty := int(OS.get_environment("QA_DIFFICULTY"))
	# QA_ASCENSION=n (N대 주인의 탑, ascension.gd): the run is on the ladder at 대 n.
	var ascension := not OS.get_environment("QA_ASCENSION").is_empty()
	if ascension: difficulty = int(OS.get_environment("QA_ASCENSION"))
	var c = Campaign.new()
	if difficulty > 0: c.profile.ascension = difficulty
	# QA_MAP_VERSION (2026-11-19): 5 = place roles (one 공방 before every boss); default 4 as measured before.
	var map_version := int(OS.get_environment("QA_MAP_VERSION")) if not OS.get_environment("QA_MAP_VERSION").is_empty() else 4
	c.start(run_gun, run_seed, difficulty, "balanced", map_version, outfit_id, true)
	if ascension: c.begin_ascension()
	# QA_PARTS_V3=off (2026-11-19): the run keeps the grades and drive growth before 파츠 등급 v3.
	if OS.get_environment("QA_PARTS_V3") == "off": c.model.s.erase("parts_version")
	# QA_EPIC_REGION=n (2026-11-19): the 에픽 3택 1 comes at region n's boss (0 = the first).
	if not OS.get_environment("QA_EPIC_REGION").is_empty(): Ammo.PartsV3.epic_region_override = int(OS.get_environment("QA_EPIC_REGION"))
	# QA_EPIC_FIRST=<drive> / QA_SIEGE_SLOT_FREE=1 (2026-11-20): 스파이크 diagnosis switches.
	Ammo.PartsV3.epic_first_override = OS.get_environment("QA_EPIC_FIRST")
	Ammo.PartsV3.siege_slot_free = OS.get_environment("QA_SIEGE_SLOT_FREE") == "1"
	# QA_EPIC_TAKE=<에픽> (2026-11-23): the 2구역 boss chest leads with this 에픽 and the policy takes and
	# equips it in place of the gun's drive. The policy always took and equipped its own drive, so the
	# shuffled chest (QA_EPIC_SPREAD) left 26 of 36 other 에픽 unequipped; this asks whether they can carry the gun.
	# QA_EPIC_KIT=0 / QA_EPIC_RELIEF=0 (2026-11-23): without the 에픽 보강 (part_grades_v3.gd epic_kit / epic_relief).
	# The candidates were measured with =1 while off by default; they are on for new runs since.
	Ammo.PartsV3.epic_kit = OS.get_environment("QA_EPIC_KIT") != "0"
	Ammo.PartsV3.epic_relief = OS.get_environment("QA_EPIC_RELIEF") != "0"
	if not OS.get_environment("QA_EPIC_TAKE").is_empty():
		preferred_core = OS.get_environment("QA_EPIC_TAKE")
		Ammo.PartsV3.epic_first_override = preferred_core
	# QA_RARE_FIT_LEGACY=1 (2026-11-23): the earlier 1구역 보스 희귀 첫 장, for a same-code comparison.
	Ammo.PartsV3.rare_fit_legacy = OS.get_environment("QA_RARE_FIT_LEGACY") == "1"
	# QA_FUNNEL_LEGACY=1 (2026-11-23): the earlier 에픽 chest and shop/reward fit rules, for a same-code comparison.
	Ammo.PartsV3.funnel_legacy = OS.get_environment("QA_FUNNEL_LEGACY") == "1"
	Ammo.PartsV3.epic_spread = OS.get_environment("QA_EPIC_SPREAD") == "1"
	# QA_BOSS2_SHOOTER / QA_BOSS2_HP (2026-11-21): 2구역 boss balance candidates.
	var FoundryWorkers = preload("res://redesign/foundry_workers.gd")
	if not OS.get_environment("QA_BOSS2_SHOOTER").is_empty(): FoundryWorkers.boss_shooter_distance_override = int(OS.get_environment("QA_BOSS2_SHOOTER"))
	if not OS.get_environment("QA_BOSS2_HP").is_empty(): FoundryWorkers.boss_hp_override = int(OS.get_environment("QA_BOSS2_HP"))
	if not OS.get_environment("QA_ELITE2_SHOOTER").is_empty(): FoundryWorkers.elite_shooter_distance_override = int(OS.get_environment("QA_ELITE2_SHOOTER"))
	if not OS.get_environment("QA_ELITE2_HP").is_empty(): FoundryWorkers.elite_hp_override = int(OS.get_environment("QA_ELITE2_HP"))
	# QA_BAG_START=n (2026-11-20): start with n bag steps (+2 carry each), the upper bound of the bag's worth.
	if not OS.get_environment("QA_BAG_START").is_empty():
		c.s.bag_upgrades = int(OS.get_environment("QA_BAG_START")); c.model.s.bag_upgrades = c.s.bag_upgrades
	# QA_GRANT_DRIVE=1: start with the gun's former built-in drive equipped (what the gun lost when
	# drives became rare parts on 2026-11-13), to measure how much the gun leans on it.
	if OS.get_environment("QA_GRANT_DRIVE") == "1" and not c.s.parts.has(preferred_core):
		c.s.parts.append(preferred_core)
		check(command(c, {"action": "equip", "id": preferred_core}), "granted drive equipped")
	roundtrip(c)
	var won: bool = await play_run(c)
	endpoints.append({"gun": run_gun, "seed": run_seed, "outfit": outfit_id, "difficulty": difficulty, "ascension": ascension, "won": won, "region": int(c.s.region) + 1, "phase": c.s.phase, "deck": c.model.s.deck, "parts": c.s.equipped_parts, "gate_mods": c.model.s.get("gate_mods", {}), "credits": int(c.s.credits), "tools_left": c.s.get("tools", []).duplicate(), "tools_mode": OS.get_environment("QA_TOOLS"), "map_version": int(c.s.get("map_version", 0)), "workshop_work": workshop_tally(c), "workshop_judged": judged_choices.duplicate(true), "workshop_extra": OS.get_environment("QA_WORKSHOP_EXTRA"), "extra_works": extra_works.duplicate(), "extra_spent": extra_spent, "parts_version": int(c.model.s.get("parts_version", 0))})
	check(true, "zone pressure climb finished " + run_gun)
	write_report()
	print("ZONE PRESSURE CLIMB COMPLETE gun=%s seed=%d won=%s region=%d" % [run_gun, run_seed, won, int(c.s.region) + 1])
	quit(0)
