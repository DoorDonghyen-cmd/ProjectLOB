extends RefCounted
## Non-combat state and combat share one atomic save, including profile awards.
const Content = preload("res://redesign/campaign_content.gd")
const Ammo = preload("res://redesign/content.gd")
const Model = preload("res://redesign/model.gd")
const Gates = preload("res://redesign/gate_upgrades.gd")
const Encounters = preload("res://redesign/encounter_scenes.gd")
const Economy = preload("res://redesign/run_economy.gd")
const Lore = preload("res://redesign/city_story.gd")
const Foundry = preload("res://redesign/foundry_workers.gd")
const GardenRoster = preload("res://redesign/garden_roster.gd")
const CombatLog = preload("res://redesign/combat_log.gd")
const PatrolHealth = preload("res://redesign/patrol_health.gd")
const Ascension = preload("res://redesign/ascension.gd")
const FieldTools = preload("res://redesign/field_tools.gd")
const Equipment = preload("res://redesign/equipment_unlocks.gd")
const SCATTER_GATE_DRIVE := "volley_drive"
const SAVE := "user://city_campaign_v1.json"
const MIN_DECK := 8
const MAX_COMPRESSOR_CHARGES := 2
const COMPRESSOR_PRICE := 18
const MAX_EQUIPPED_PARTS := 5
var model = Model.new()
var s: Dictionary = {}
var profile: Dictionary = defaults()

static func defaults() -> Dictionary:
	return {"cores": 0, "lore": [], "runs": 0, "wins": 0, "ascension": 0, "best_region": 0, "unlocks": ["balanced"]}

func start(gun: String, seed_value: int, difficulty: int = 0, loadout: String = "balanced", map_version: int = Content.RouteMap.VERSION, outfit: String = "work", magazine_mode: bool = false) -> void:
	Equipment.initialize(profile)
	if gun in Model.WeaponRoles.KINDS:
		magazine_mode=true
		map_version=maxi(4,map_version)
	if not profile.unlocks.has(loadout): loadout = "balanced"
	if not Ammo.OUTFITS.has(outfit): outfit = "work"
	s = {"version": 4, "seed": str(seed_value), "gun": gun, "difficulty": clampi(difficulty, 0, int(profile.ascension)), "loadout": loadout, "region": 0, "floor": 0, "node": 0, "phase": "map", "credits": Content.START_CREDITS, "pressure": 0, "slots": 0, "parts": [], "equipped_parts": [], "shop_seen_parts": [], "shop_seen_ammo": [], "visited": [], "clears": 0, "compressor_charges": 1, "shop_revision": 0, "shop_part_bought": false, "shop_compressor_bought": false, "shop_refined": false, "shop_tuned": false, "offers": [], "resolved": false, "settled": false, "log": [], "message": "다음 목적지를 선택하세요."}
	s.build_version = 1
	s.combat_revision = Ammo.COMBAT_REVISION
	s.sustained_version = Ammo.Sustained.VERSION
	s.growth_version = Model.Engines.Growth.VERSION
	s.inventory_version = Model.Reserve.INVENTORY_VERSION
	s.emergency_version = Model.Reserve.EMERGENCY_VERSION
	s.gate_version = Gates.VERSION
	s.boss_loot_paid = false
	s.discovery_version = Content.Discovery.VERSION
	s.opening_reward_step = 0
	s.roster_version = Content.Residential.VERSION
	s.outfit = outfit
	s.bag_version = Ammo.BAG_VERSION
	s.bag_upgrades = 0
	model.start(gun, seed_value, false, outfit)
	model.s.combat_revision = int(s.combat_revision)
	model.s.sustained_version = int(s.sustained_version)
	model.s.growth_version = int(s.growth_version)
	model.s.gate_mods = {}
	s.map_version = map_version
	s.place_version = 1 if map_version >= 3 else 0
	s.encounter = {}
	s.supply_offers = []
	s.departure_step = 0
	s.restoration_done = false
	s.message = Lore.OBJECTIVE
	model.s.equipped_parts = []
	model.s.reserve_version = Model.Reserve.VERSION
	model.s.inventory_version = s.inventory_version
	model.s.emergency_version = s.emergency_version
	model.s.deck = Model.Reserve.start_deck()
	# The production new-run entry opts in; historical fixtures and loaded saves
	# retain their original rules. No migration of a partly loaded magazine.
	if magazine_mode:
		s.magazine_campaign_version = 1
		model.s.magazine_trial_version = Model.MagazineTrial.VERSION
		model.s.weapon_magazine_version = Model.MagazineTrial.WEAPON_VERSION
		# Deck-building revision (2026-11-01): leaner start deck and magazine-composition parts.
		s.magazine_build_version = Model.MagazineBuild.VERSION
		model.s.magazine_build_version = Model.MagazineBuild.VERSION
		# 정비 도구 (field_tools.gd, 2026-11-17): two slots, one 비상 탄창 to start.
		s.tools_version = FieldTools.VERSION
		s.tools = FieldTools.START.duplicate()
		s.tool_offer = ""
		model.s.deck = Model.MagazineBuild.start_deck(gun)
		s.fire_control_version = Model.FireHeatTrial.CAMPAIGN_VERSION
		Model.FireHeatTrial.activate_campaign(model.s)
		s.focus_build_version = Model.FocusBuild.VERSION
		model.s.focus_build_version = Model.FocusBuild.VERSION
		# Build engine trial (2026-11-08): 연타 공명기·타격 기록기 for new runs.
		model.s.build_engine_version = Model.BuildEngine.VERSION
		# Growth structure v2 (2026-11-10): special-first magazine, no forced first core, mastery.
		model.s.growth_structure_version = Model.GrowthV2.VERSION
		# Overheat cost (2026-11-11): forced cooling costs more enemy actions (overheat_cost.gd).
		model.s.overheat_version = Model.Overheat.VERSION
		# Normal-fight reward row "remove one round" (2026-11-11, reward_trim.gd).
		model.s.reward_trim_version = Model.RewardTrim.VERSION
		# Mixed round rewards (2026-11-11, reward_mix.gd): main / another attack / support.
		model.s.reward_mix_version = Model.RewardMix.VERSION
		# 교차 사격 (2026-11-11, mix_combo.gd): switching attack families grows per-hit damage.
		model.s.mix_combo_version = Model.MixCombo.VERSION
		# Salvaged rounds (2026-11-11, salvage.gd): the last enemy killed drops its answer round.
		model.s.salvage_version = Model.Salvage.VERSION
		# 연계탄·예약탄 rework (2026-11-12, ammo_revision.gd).
		model.s.ammo_revision_version = Model.AmmoRevision.VERSION
		# Launch balance (2026-11-12, launch_balance.gd): 리와인더 되감기 사격.
		model.s.launch_balance_version = Model.LaunchBalance.VERSION
		model.s.ember_pursuit_version = Model.ConditionalParts.VERSION
		# 파츠 등급 v3 (2026-11-19, part_grades_v3.gd): 일반·희귀·에픽 by role, one 에픽, ★ growth.
		model.s.parts_version = Ammo.PartsV3.VERSION
	if magazine_mode and map_version>=4:
		s.combat_roles_version=Model.Roles.VERSION;model.s.combat_roles_version=Model.Roles.VERSION
		s.specialist_core_version=Model.Roles.SPECIALIST_VERSION;model.s.specialist_core_version=Model.Roles.SPECIALIST_VERSION
		s.economy_version=Economy.VERSION;s.intro_part_bought=false;s.gate_bag_used=false;s.gate_ammo_used=false
		s.opening_parts_version = 1
		s.gate_part_bought = false
		s.shopless_wins = 0
		s.balance_version=Model.Balance.VERSION;model.s.balance_version=Model.Balance.VERSION
		s.enemy_pattern_version=Model.Patterns.VERSION;model.s.enemy_pattern_version=Model.Patterns.VERSION
		s.boss_skills_version=Model.BossSkills.VERSION;model.s.boss_skills_version=Model.BossSkills.VERSION
	model.begin_encounter(int(s.compressor_charges))

func magazine_enabled() -> bool:
	return int(s.get("magazine_campaign_version",0)) == 1

func current_nodes() -> Array:
	var nodes := Content.nodes(int(s.region), int(s.seed), int(s.get("map_version", 1)))
	if int(s.region)==0 and int(s.get("roster_version",1)) >= Content.Rhythm.VERSION: nodes = Content.Rhythm.decorate(nodes)
	if int(s.region)==2 and int(s.get("roster_version",1))>=9:
		nodes=nodes.duplicate(true)
		for room in nodes:
			if room.kind=="boss": room.name="수로의 어미"
			elif room.get("elite",false): room.name="긴발 숨접이"
	if int(s.region)==3 and int(s.get("roster_version",1))>=10:
		nodes=nodes.duplicate(true)
		for room in nodes:
			if room.kind=="boss": room.name="백동 후작"
			elif room.get("elite",false): room.name="수석 시종"
	if int(s.region)==4 and int(s.get("roster_version",1))>=11:
		nodes=nodes.duplicate(true)
		for room in nodes:
			if room.kind=="boss": room.name="탑의 지배자"
			elif room.get("elite",false): room.name="친위대장"
	if int(s.get("map_version",1)) >= Content.World.VERSION:
		for room in nodes:
			if room.kind == "boss" and int(s.region) in [0,5]: room.name = "철판 대장" if int(s.region)==0 else "폐쇄 당직"
	# 탄환 v3 (version 3): no 탄약고 — its rooms are 조우 (ammo_v3.gd no_depot). The 공방 stays.
	if model != null and Ammo.AmmoV3.no_depot(model.s):
		nodes = nodes.duplicate(true)
		for room in nodes:
			if str(room.kind) == "supply" and not room.get("workshop", false):
				room.kind = "event"
				room.event = str(Ammo.AmmoV3.DEPOT_EVENTS[posmod(int(s.seed) + int(room.id), Ammo.AmmoV3.DEPOT_EVENTS.size())])
				room.name = "조우"
	# 탄환 v3 (version 5): every 조우 of the region draws from the seven scenes without repeats.
	if model != null and Ammo.AmmoV3.more_encounters(model.s):
		var events: Array = nodes.filter(func(room): return str(room.kind) == "event")
		events.sort_custom(func(a, b): return int(a.id) < int(b.id))
		for i in range(events.size()): events[i].event = Ammo.AmmoV3.encounter_kind(int(s.seed), int(s.region), i)
	return nodes

func region_info(region: int = -1) -> Dictionary:
	return Content.info(int(s.region) if region < 0 else region, int(s.get("map_version", 1)))

func region_number() -> int:
	return Content.World.ordinal(int(s.region), int(s.get("map_version",1))) + 1

func region_tier() -> int:
	return Content.World.tier(int(s.region))

func next_region_id() -> int:
	return Content.World.next(int(s.region), int(s.get("map_version",1)))

func total_floors() -> int:
	var total := 0
	for region in Content.World.order(int(s.get("map_version",1))): total += int(region_info(region).floors)
	return total

func route_outlook(id: int) -> String:
	var pending: Array = [id]
	var seen: Array = []
	var facilities: Dictionary = {}
	var rooms := current_nodes()
	while not pending.is_empty():
		var next_id: int = int(pending.pop_front())
		if seen.has(next_id): continue
		seen.append(next_id)
		for room in rooms:
			if int(room.id) != next_id: continue
			if next_id != id and Content.room_kind(room) in ["shop", "workshop", "elite"]:
				var label := Content.kind_name(Content.room_kind(room))
				facilities[label] = true
			pending.append_array(room.next)
	var lines: PackedStringArray = []
	for label in facilities: lines.append(label)
	return "이후 도달 가능 · " + " / ".join(lines) if not lines.is_empty() else "이후 경로 · 관문으로 연결"

func departure_pending() -> bool:
	return s.get("phase", "") == "map" and int(s.get("region", -1)) == 0 and int(s.get("floor", -1)) == 0 and int(s.get("departure_step", 3)) < 3

func advance_departure(skip: bool = false) -> bool:
	if not departure_pending(): return false
	s.departure_step = 3 if skip else int(s.departure_step) + 1
	return true

func restoration_pending() -> bool:
	return s.get("phase", "") == "won" and not bool(s.get("restoration_done", true))

func can_resume() -> bool:
	# Keep the last victory available for homecoming and results until a new run replaces it.
	return not bool(s.get("settled", true)) or s.get("phase", "") == "won"

func restore_supply() -> bool:
	if not restoration_pending(): return false
	s.restoration_done = true
	_grant_equipment("rewinder")
	_log("restore_supply", {})
	return true

func node() -> Dictionary:
	for item in current_nodes():
		if int(item.id) == int(s.node): return item
	return {}

func modern_places() -> bool:
	return int(s.get("place_version", 0)) == 1

## Place roles (map version 5, docs/direction/place-roles.md): 공방 grows what the run owns —
## the free work also offers 파츠 개조 and 구동 성장, which leave the shop's keys.
func place_roles() -> bool:
	return int(s.get("map_version", 1)) >= 5

## Equipped parts the 공방 can modify (the shop-upgrade table, once each).
func workshop_part_options() -> Array:
	if not place_roles(): return []
	if workshop_part_used(): return []
	# 파츠 등급 v3: every equipped part with a ★ left, drives included (their own tab is gone).
	if Ammo.PartsV3.enabled(model.s): return equipped_parts().filter(func(id): return Ammo.PartsV3.can_star(model.s, str(id)))
	return equipped_parts().filter(func(id): return Model.PartTuning.SHOP_UPGRADES.has(str(id)) and not Model.PartTuning.shop_upgraded(model.s, str(id)))

## Paid extra works (2026-11-19, place-roles.md §4): after the free work a map-version-5 공방
## takes credits for one more work, then one more, at rising prices (승천 3 prices apply).
const EXTRA_WORK_PRICES := [20, 35]
const WORKSHOP_WORKS := 3
const PART_STAR_PRICE := 15
const EPIC_STAR_PRICES := [30, 45]

## One part job per visit; use the persisted command log so old mid-visit saves
## keep their already-earned stars and cannot reset the allowance by reloading.
func workshop_part_used() -> bool:
	if not Ammo.Growth.enabled(model.s): return false
	return s.get("log", []).any(func(entry):
		return entry.get("action", "") == "resolve" and int(entry.get("region", -1)) == int(s.region) \
			and int(entry.get("floor", -1)) == int(s.floor) and entry.get("detail", {}).get("choice", "") == "part_tune")

func workshop_part_price(id: String) -> int:
	var price := workshop_work_price()
	if not Ammo.Growth.enabled(model.s) or not Ammo.PARTS.has(id): return price
	var base := PART_STAR_PRICE
	if Ammo.PartsV3.is_epic(model.s, id):
		base = EPIC_STAR_PRICES[mini(Ammo.PartsV3.stars(model.s, id), EPIC_STAR_PRICES.size() - 1)]
	return price + charge(base)

func workshop_works() -> int:
	return int(s.get("workshop_works", 0))

## True when this 공방 visit already did its free work and can sell another.
func workshop_extra_open() -> bool:
	return place_roles() and s.phase == "supply" and node().get("workshop", false) and s.resolved \
		and workshop_works() >= 1 and workshop_works() < WORKSHOP_WORKS

## The price of the next work of this visit (the free work under 승천 14 costs its fee).
func workshop_work_price() -> int:
	if workshop_works() <= 0 or not place_roles(): return workshop_charge()
	return charge(int(EXTRA_WORK_PRICES[mini(workshop_works(), WORKSHOP_WORKS - 1) - 1]))

## The 공방 can still take a work this visit (the free one, or a paid extra).
func workshop_open() -> bool:
	return s.phase == "supply" and node().get("workshop", false) and (not s.resolved or workshop_extra_open())

func workshop_cost_text() -> String:
	if Ammo.Growth.enabled(model.s): return "작업 %d/%d" % [mini(workshop_works() + 1, WORKSHOP_WORKS), WORKSHOP_WORKS]
	var price := workshop_work_price()
	if workshop_extra_open(): return "추가 작업 %d/%d · %d Cr" % [workshop_works() + 1, WORKSHOP_WORKS, price]
	return "작업 1회 · %d Cr" % price if price > 0 else "무료 작업 1회"

func can_grow_drive() -> bool:
	if Ammo.PartsV3.enabled(model.s): return false
	return place_roles() and Model.GrowthV2.enabled(model.s) and not Ammo.tunable_drive(model.s).is_empty() and model.s.has("engine") and drive_level() < Model.Engines.Growth.V2_LIMIT

func is_shortcut(id: int) -> bool:
	return node().get("shortcuts", []).has(id)

func shortcut_record_id() -> int:
	return 1 + int(s.region) * 4

func choices() -> Array:
	var result: Array = []
	if s.phase != "map": return result
	var current := node()
	for item in current_nodes():
		if current.is_empty() and int(item.floor) != 1: continue
		if not current.is_empty() and not current.next.has(item.id): continue
		result.append(item)
	return result

func enter(id: int) -> bool:
	var selected: Dictionary = {}
	for item in choices():
		if int(item.id) == id: selected = item
	if selected.is_empty(): return false
	if is_shortcut(id): collect_lore(shortcut_record_id())
	s.departure_step = 3
	s.floor = selected.floor
	s.node = id
	s.resolved = false
	if s.has("workshop_works"): s.erase("workshop_works")
	s.boss_loot_paid = false
	s.encounter = {}
	s.supply_offers = []
	if FieldTools.enabled(s):
		s.tool_offer = ""
		s.tool_stock = {}
	if selected.route == "duct": s.pressure = 2
	s.visited.append(id)
	_log("enter", {"id": id, "route": selected.route})
	match str(selected.kind):
		"combat", "boss":
			_begin_combat(selected)
		"shop":
			s.phase = "shop"
			if s.has("shopless_wins"): s.shopless_wins = 0
			s.shop_revision = 0
			s.shop_part_bought = false
			s.shop_compressor_bought = false
			s.shop_refined = false
			s.shop_tuned = false
			_stock_shop(selected)
			_stock_tool()
		"supply":
			s.phase = "supply"
			if modern_places() and not selected.get("workshop", false): s.supply_offers = _supply_options()
			collect_lore(3 + int(s.region) * 4)
		"event": s.phase = "event"
		"bypass":
			s.phase = "bypass"
			collect_lore(shortcut_record_id())
			s.resolved = true
			s.message = "전투를 피해 이동했습니다. 남겨진 기록을 회수했습니다."
	return true

func _encounter_draw_seed() -> String:
	return ""

func _uses_patrol_identity(_selected: Dictionary) -> bool:
	return false

func _build_formation(selected: Dictionary, pressure: int, difficulty: int) -> Dictionary:
	return Content.encounter_pack(selected, int(s.seed), str(s.gun), difficulty, pressure,
		int(s.get("roster_version", 1)), int(s.get("combat_revision", 0)))

func preview_encounter_formation(selected: Dictionary, pressure: int) -> Dictionary:
	var new_district := int(s.get("map_version",1))>=Content.World.VERSION and int(selected.region) in [0,5]
	var faction_encounter := int(selected.get("map_version",1)) >= Content.World.VERSION and magazine_enabled()
	if faction_encounter:
		# Reuse the complete entry pipeline on a copy: preview must include every
		# regional tune, ascension, defense and support link without consuming RNG.
		var copy = get_script().new()
		copy.s = s.duplicate(true)
		copy.model.s = model.s.duplicate(true)
		copy.profile = profile.duplicate(true)
		copy.s.region = selected.region
		copy.s.floor = selected.floor
		copy.s.node = selected.id
		copy.s.pressure = pressure
		copy._begin_combat(selected.duplicate(true))
		return {"active":copy.model.s.enemies.duplicate(true),"reserve":copy.model.s.reinforcements.duplicate(true),"total":copy.model.s.encounter_total}
	if not _uses_patrol_identity(selected) and not new_district: return _build_formation(selected, pressure, int(s.difficulty))
	var difficulty := 0 if Ascension.enabled(s) else int(s.difficulty)
	var pack := _build_formation(selected, pressure, difficulty)
	var state: Dictionary = model.s.duplicate()
	state.enemies = pack.active
	state.reinforcements = pack.reserve
	state.encounter_total = pack.total
	if new_district:
		state.erase("approach_trial_version")
		state.erase("approach_trial_role")
		state.phase = "plan"
		state.plan = []; state.magazine = []
		state.encounter_id = int(selected.id)
		var approach = preload("res://redesign/combat_approach_trial.gd")
		for role in approach.NODES:
			if int(selected.id)==int(approach.NODES[role]): approach.apply_opening(state,role)
	var rank := "boss" if selected.kind=="boss" else "elite" if selected.get("elite",false) else "normal"
	_prepare_formation_vitality(state, selected, rank, int(selected.region) == 1, pressure, difficulty)
	if Ascension.enabled(s): _scale_formation_for_ascension(state, ascension_level(), int(selected.region), rank)
	else: Model.LaunchBalance.harden(state, difficulty, Content.World.tier(int(selected.region)))
	if new_district:
		Model.Balance.approach(state,selected)
		Model.BossSkills.prepare(state,selected)
	return {"active": state.enemies, "reserve": state.reinforcements, "total": state.encounter_total}

func _prepare_formation_vitality(state: Dictionary, selected: Dictionary, rank: String, current_foundry: bool, pressure: int, difficulty: int) -> void:
	var foundry_elite := current_foundry and int(s.get("roster_version", 1)) >= Foundry.VERSION and rank == "elite"
	Model.MagazineBuild.strengthen(state, rank, not foundry_elite)
	if current_foundry and Model.MagazineBuild.vitality(state):
		Foundry.tune_normal_health(selected, state.enemies + state.reinforcements)
	if current_foundry: Foundry.tune_pressure(state.enemies + state.reinforcements)
	if _uses_patrol_identity(selected):
		PatrolHealth.reshape_early(state, selected, pressure + mini(4, difficulty / 2))

func _begin_combat(selected: Dictionary) -> void:
	_carry_tools()
	if magazine_enabled():
		model.s.erase("approach_trial_version")
		model.s.erase("approach_trial_role")
	_sync_equipped_parts()
	model.s.floor = mini(5, region_tier() + (1 if int(s.floor) >= 5 else 0))
	model.s.capacity_bonus = s.slots
	model.s.encounter_id = int(selected.id)
	# Keep node-based combat randomness separate from the opening draw seed.
	model.s.seed = str(int(s.seed) + int(selected.id) * 101)
	model.begin_encounter(int(s.compressor_charges), _encounter_draw_seed())
	if int(s.region) == 0 and int(s.floor) == 1 and not Model.Reserve.shuffles_all(model.s): Content.prepare_opening_hand(model)
	var pressure := int(s.pressure)
	var difficulty := 0 if Ascension.enabled(s) else int(s.difficulty)
	var formation := _build_formation(selected, pressure, difficulty)
	model.s.enemies = formation.active
	model.s.reinforcements = formation.reserve
	model.assign_opening_lanes()
	model.s.encounter_total = int(formation.total)
	model.s.deployed = model.s.enemies.size()
	model.s.wave = 1
	model.s.encounter_name = selected.name
	s.pressure = 0
	s.phase = "combat"
	if magazine_enabled():
		# Keep the already played first-region approach profiles. Later regions
		# retain their authored patterns and distances, rather than scaling blindly.
		var approach = preload("res://redesign/combat_approach_trial.gd")
		for role in approach.NODES:
			if int(selected.id) == int(approach.NODES[role]): approach.apply_opening(model.s,role)
		# Deck-building revision v2: tougher enemies so a fight spans several magazines.
		var current_combat := int(s.get("fire_control_version", 0)) == Model.FireHeatTrial.CAMPAIGN_VERSION
		var current_foundry := current_combat and int(selected.region) == 1
		var rank := "boss" if selected.kind == "boss" else "elite" if selected.get("elite", false) else "normal"
		_prepare_formation_vitality(model.s, selected, rank, current_foundry, pressure, difficulty)
		if current_combat and int(selected.region) == 2:
			GardenRoster.tune_patrol_pressure(selected, model.s.enemies + model.s.reinforcements)
		if current_combat and int(selected.region) == 3:
			var formation_enemies: Array = model.s.enemies + model.s.reinforcements
			Model.Noble.tune_shields(selected, formation_enemies, Ammo.Growth.enabled(model.s) and int(s.map_version)>=6)
			if Ammo.Growth.enabled(model.s) and int(s.map_version)>=6 and selected.get("elite",false):
				for enemy in formation_enemies:
					if enemy.get("species","") in [Model.Noble.NOBLE,Model.Noble.DOOR]: Model.Noble._set_escort_shield(enemy,true)
			if Model.MagazineBuild.vitality(model.s): Model.Noble.tune_normal_patrol(selected, formation_enemies)
		if current_combat and int(selected.region) == 4:
			if Ammo.Growth.enabled(model.s) and int(s.map_version)>=6: Model.Central.tune_response_shields(model.s.enemies + model.s.reinforcements)
			if selected.kind == "boss": Model.Central.tune_final_boss(model.s.enemies)
			else:
				var formation_enemies: Array = model.s.enemies + model.s.reinforcements
				Model.Central.tune_first_patrol(selected, formation_enemies)
				Model.Central.tune_captain_orders(selected, model.s.enemies)
				if Model.MagazineBuild.vitality(model.s): Model.Central.tune_elite_escorts(selected, formation_enemies)
		if current_combat and Model.MagazineBuild.vitality(model.s):
			PatrolHealth.apply(selected, model.s.enemies)
		if current_combat:
			preload("res://redesign/garden_hunters.gd").prepare_pressure(model.s,selected)
		# Launch balance (launch_balance.gd): 난도마다 적 체력 증가, 후반 구역일수록 크게. 난도 0은 그대로.
		if Ascension.enabled(s): _apply_ascension(selected)
		else: Model.LaunchBalance.harden(model.s, int(s.difficulty), region_tier())
		Model.Balance.approach(model.s,selected)
		if current_combat and int(selected.region) == 3:
			Model.Noble.arrange_elite(selected, model.s.enemies, model.s.reinforcements)
		Model.Patterns.prepare(model.s,selected)
		Model.BossSkills.prepare(model.s,selected)
		if Ascension.enabled(s): _apply_ascension_rearm()
		if current_foundry:
			Model.Wreckage.arm(model.s.enemies + model.s.reinforcements, Content.rng(int(s.seed), int(selected.id) + 12041))
		if current_combat: Model.Factions.prepare(model.s,selected)
	CombatLog.add_encounter_details(selected, model.s)
	if magazine_enabled(): _load_opening_magazine()

## 승천 rules on a new encounter: HP by kind and region, start and reserve distances. The combat
## model carries the 대 and region so its own rules (보급, 과열, 열 한계, 재발사) read them.
func _apply_ascension(selected: Dictionary) -> void:
	var level := ascension_level()
	var region := int(s.region)
	model.s.ascension_version = Ascension.VERSION
	model.s.ascension_level = level
	model.s.ascension_region = Content.World.tier(region)
	var kind := "boss" if str(selected.get("kind", "")) == "boss" else "elite" if selected.get("elite", false) else "normal"
	model.s.ascension_kind = kind
	_scale_formation_for_ascension(model.s, level, region, kind)

func _scale_formation_for_ascension(state: Dictionary, level: int, region: int, kind: String) -> void:
	Ascension.harden(state, level, Content.World.tier(region), kind, kind == "boss" and region == 4)
	for enemy in state.enemies:
		enemy.distance = maxi(6, int(enemy.distance) + Ascension.approach(level))
	for enemy in state.reinforcements:
		enemy.distance = maxi(6, int(enemy.distance) + Ascension.reserve_approach(level))

func _apply_ascension_rearm() -> void:
	var selected := node()
	var kind := "boss" if str(selected.get("kind", "")) == "boss" else "elite" if selected.get("elite", false) else "normal"
	Ascension.hasten(model.s, ascension_level(), kind)
	for enemy in model.s.enemies + model.s.reinforcements:
		if enemy.has("ranged_rearm"):
			enemy.ranged_rearm = Ascension.rearm(int(enemy.ranged_rearm), ascension_level(), region_tier())

func _load_opening_magazine() -> void:
	model.trial_load_magazine()

func sync_combat() -> void:
	if s.is_empty() or s.phase != "combat": return
	if FieldTools.enabled(s): s.tools = model.s.get("tools", []).duplicate()
	# The field press contributes a free encounter charge. Consume that temporary
	# charge before reducing the run-owned shop stock.
	s.compressor_charges = mini(int(s.compressor_charges), int(model.s.field_compression_left))
	if model.s.phase == "lost":
		s.phase = "lost"
		s.message = model.s.message
		settle(false)
	elif model.s.phase in ["reward", "won"]:
		if modern_places() and s.get("encounter", {}).get("stage", "") == "combat":
			var found := Encounters.outcome(str(node().event), str(s.encounter.choice), int(s.seed), int(s.node))
			s.credits += int(found.bonus)
			s.encounter.stage = "cleared"
			s.message = "현장 물자 확보 · +%dCr" % int(found.bonus)
		s.clears += 1
		if int(s.get("map_version",1)) >= Content.World.VERSION and int(s.region)==5 and int(s.floor)==1:
			collect_lore(21)
		if s.has("shopless_wins") and (int(s.region) > 0 or Ammo.AmmoV3.shop_parts(model.s)):
			s.shopless_wins = mini(terminal_wins(), int(s.shopless_wins) + 1)
		# v2: the first win skips the growth-core pick and offers the main-round package.
		if Model.GrowthV2.enabled(model.s) and int(s.clears) == 1 and int(s.get("opening_reward_step", 2)) == 0: s.opening_reward_step = 1
		s.phase = "reward"
		_log("clear", {"node": s.node, "shots": model.s.shots, "turns": model.s.turns})
		if FieldTools.enabled(s) and (node().kind == "boss" or node().get("elite", false)): _grant_tool(FieldTools.reward_for(int(s.seed), int(s.node), s.tools))
		if node().kind == "boss":
			if int(s.region) == 0: _grant_equipment("amplifier")
			elif int(s.region) == 1 and _hit_open_overseer(): _grant_equipment("heavy")
			collect_lore(4 + int(s.region) * 4)
			if modern_gates():
				s.credits += boss_credits()
				s.boss_loot_paid = true
				_log("boss_loot", {"credits":boss_credits()})

## 정비 도구 into the combat: the run owns the list, the combat uses and spends it.
func _carry_tools() -> void:
	if FieldTools.enabled(s):
		model.s.tools_version = FieldTools.VERSION
		model.s.tools = s.tools.duplicate()
	else:
		model.s.erase("tools_version")
		model.s.erase("tools")

## A won tool goes into a free slot. With both slots full it waits as `tool_offer` (never blocking
## progress) until the player swaps it in or the next place clears it.
func _grant_tool(id: String) -> void:
	if not FieldTools.TOOLS.has(id): return
	if s.tools.size() < FieldTools.SLOTS:
		s.tools.append(id)
		s.tool_offer = ""
	else:
		s.tool_offer = id
	_log("tool", {"id": id, "kept": s.tool_offer.is_empty(), "node": int(s.node)})

## 정비 도구 shelf of a map shop: one tool per visit, drawn like a reward (kinds already held are
## skipped), at FieldTools.PRICES with the ascension price rules. Not a field terminal.
func _stock_tool() -> void:
	if not FieldTools.enabled(s): return
	var id := FieldTools.reward_for(int(s.seed), int(s.node) * 7 + 3, s.tools)
	s.tool_stock = {"id": id, "price": charge(int(FieldTools.PRICES[id])), "sold": false}

func tool_shelf() -> Dictionary:
	if not FieldTools.enabled(s) or str(s.phase) != "shop" or field_shop_active(): return {}
	return s.get("tool_stock", {})

## Why the shelf's tool cannot be bought now, or "" when it can.
func tool_purchase_block() -> String:
	var stock := tool_shelf()
	if stock.is_empty(): return "도구 선반이 없습니다"
	if bool(stock.sold): return "구매 완료"
	if s.tools.size() >= FieldTools.SLOTS: return "도구 칸이 가득 찼습니다"
	if int(s.credits) < int(stock.price): return "크레딧이 부족합니다"
	return ""

func buy_tool() -> bool:
	if not tool_purchase_block().is_empty(): return false
	var stock: Dictionary = s.tool_stock
	s.credits -= int(stock.price)
	s.tools.append(str(stock.id))
	stock.sold = true
	s.message = "%s 구매 · 도구 %d / %d" % [FieldTools.name_of(str(stock.id)), s.tools.size(), FieldTools.SLOTS]
	_log("tool_purchase", {"id": stock.id, "price": stock.price, "node": int(s.node)})
	return true

## Swap the waiting tool for the one in `slot`.
func take_tool_offer(slot: int) -> bool:
	if not FieldTools.enabled(s) or str(s.get("tool_offer", "")).is_empty() or slot < 0 or slot >= s.tools.size(): return false
	s.tools[slot] = s.tool_offer
	s.tool_offer = ""
	return true

func discard_tool_offer() -> bool:
	if not FieldTools.enabled(s) or str(s.get("tool_offer", "")).is_empty(): return false
	s.tool_offer = ""
	return true

func modern_gates() -> bool:
	return int(s.get("gate_version",0)) == Gates.VERSION

func boss_credits() -> int:
	return 30 + 5 * region_tier()

func boss_loot() -> bool:
	return modern_gates() and node().get("kind","")=="boss" and s.phase=="reward"

func gate_options() -> Array:
	var late_growth: bool = int(s.region)>=1 and (s.parts.any(func(id): return Model.Engines.IDS.has(id)) or not Ammo.innate_engine(model.s).is_empty())
	return Gates.options(model.s,late_growth) if modern_gates() and s.phase=="gate" and not s.resolved else []

func gate_ready() -> bool:
	return modern_gates() and s.phase == "gate" and s.resolved and next_region_id() >= 0

func boss_ammo_options() -> Array:
	var result := Content.rewards(node(),int(s.seed),model.s.deck,s.equipped_parts,int(s.discovery_version))
	if Model.FocusBuild.enabled(s): result = Model.FocusBuild.rewards(model.s, node(), result).slice(0, 2)
	var pool := Content.shuffle(Content.ammo_pool(node(),int(s.discovery_version)),Content.rng(int(s.seed),int(s.node)+9713))
	var fitting := Content.Discovery.fitting(pool,s.equipped_parts,int(s.discovery_version))
	for id in fitting + pool:
		if not Ammo.COMPRESSIONS.has(id): continue
		var advanced := Ammo.compressed_id(id)
		if not result.has(advanced):
			result.append(advanced)
			break
	return result

func credit_reward() -> int:
	if node().get("elite", false): return 22 + region_tier()
	var used := 0
	var elapsed := 0
	for i in range(model.s.history.size() - 1, -1, -1):
		var event: Dictionary = model.s.history[i]
		if event.action == "encounter": break
		if event.action == "fire":
			used += event.detail.results.size()
			elapsed += 1
		if event.action == "reload": elapsed += int(event.detail.cost)
	var base := 10 if int(s.get("map_version", 1)) >= 2 else 12
	return maxi(8, base + region_tier() - maxi(0, used - 6) - maxi(0, elapsed - 6) - (Ascension.reward_cut(ascension_level()) if Ascension.enabled(s) else int(s.difficulty))) + (Content.ROUTE_REWARD_BONUS if str(node().get("route", "stairs")) == "duct" else 0)

func combat_credit_receipt() -> Dictionary:
	return {}

func opening_supply_ready() -> bool:
	return false

func opening_supply_active() -> bool:
	return false

func shop_bundle_sources(_offer: Dictionary) -> Array:
	return []

func encounter_report_state() -> Dictionary:
	var state: Dictionary = model.s.duplicate(true)
	for i in range(state.history.size() - 1, -1, -1):
		if state.history[i].action == "encounter":
			state.history = state.history.slice(i)
			break
	return state

func reward(choice: String, remove_id: String = "") -> bool:
	if s.phase != "reward" or s.resolved: return false
	if boss_loot() and choice=="credits": return false
	var opening_core := engine_reward() and int(s.get("discovery_version",0)) >= 3
	var opening_ammo := first_ammo_reward()
	var field_part := not choice.is_empty() and choice == opening_part_offer()
	if not remove_id.is_empty() and choice != "trim" and not reward_options().has(choice) and not reward_part_exchange_options(choice).has(remove_id): return false
	if choice == "credits": s.credits += credit_reward()
	elif choice == "trim":
		if not can_trim_reward() or not model.s.deck.has(remove_id): return false
		model.s.deck.erase(remove_id)
		s.message = Ammo.AMMO[remove_id].name + " 1장을 덱에서 뺐습니다."
	elif choice == "skip": pass
	elif part_rewards().has(choice):
		var kit := _epic_kit_targets(choice)
		_acquire_part(choice)
		if not remove_id.is_empty():
			# 보상 교체 (2026-12-02): mount it in place of the chosen part; that one goes to storage.
			var proposed: Array = equipped_parts()
			proposed[proposed.find(remove_id)] = choice
			s.equipped_parts = proposed
			_sync_equipped_parts()
			s.message = "%s 획득 · %s 대신 장착" % [Ammo.PARTS[choice].name, Ammo.PARTS[remove_id].name]
		for owned in kit: model.s.deck[model.s.deck.find(owned)] = _epic_kit_round(choice)
		if not kit.is_empty(): s.message = "%s 획득 · %s %d장 → %s" % [Ammo.PARTS[choice].name, "보유 특수탄" if special_capacity() > 0 else "일반탄", kit.size(), Ammo.AMMO[_epic_kit_round(choice)].name]
	elif reward_options().has(choice) and can_acquire_ammo(choice, remove_id):
		if opening_ammo and Model.FocusBuild.enabled(s):
			if not remove_id.is_empty(): return false
			var replacement := deck_with_opening_package(choice)
			if replacement.is_empty(): return false
			model.s.deck = replacement
			s.message = opening_ammo_package_text(choice) + " · " + package_trade_text(opening_ammo_package(choice).size())
		else: _acquire_ammo(choice, remove_id)
	else: return false
	if opening_core:
		s.opening_reward_step = 1
		s.message = "첫 특수탄을 선택하세요. 한 장을 추가하거나 보유 탄과 교체할 수 있습니다."
		_log("opening_core", {"choice":choice})
		return true
	if opening_ammo: s.opening_reward_step = 2
	s.resolved = true
	_log("reward", {"choice": choice, "removed": remove_id, "field_part": true} if field_part else {"choice": choice, "removed": remove_id})
	if node().kind == "boss":
		if int(s.region) == 4:
			s.phase = "won"
			settle(true)
		else:
			s.phase = "gate"
			s.resolved = false
	else: s.phase = "map"
	return true

## 탄환 v3 (ammo_v3.gd, 2026-11-28 정식): a v3 run sees every offered round as its v3 card.
func v3_ammo() -> bool:
	return model != null and Ammo.AmmoV3.enabled(model.s)

func _v3_offers(ids: Array, salt: int = 0) -> Array:
	return Ammo.AmmoV3.translate_offers(ids, Ammo.AMMO, int(s.seed) + salt) if v3_ammo() else ids

func _v3_round(id: String) -> String:
	return Ammo.AmmoV3.translate(id, Ammo.AMMO) if v3_ammo() else id

## Parts whose effect only touches a family v3 removed (연타탄 → 연타 장약): kept out of v3 offers.
func _v3_dead_parts() -> Array:
	return Ammo.AmmoV3.DEAD_PARTS if v3_ammo() else []

func reward_options() -> Array:
	return _v3_rare(_v3_offers(_reward_options(), int(s.get("node", 0))))

## 탄환 v3 희귀 카드 (ammo_v3.gd RARE, `ammo_v3` 4): a boss reward's last card gives way to a rare card
## shown first among the rounds (the boss strip opens with its parts; a 1280px screen shows four
## cards), an elite adds one beside its salvage round. The rare the pile holds fewest of, turned by
## seed and room.
func _v3_rare(options: Array) -> Array:
	if not v3_ammo() or not Ammo.AmmoV3.rare_enabled(model.s) or s.phase != "reward" or engine_reward() or first_ammo_reward(): return options
	var boss := boss_loot()
	if not boss and not bool(node().get("elite", false)): return options
	var rare := Ammo.AmmoV3.rare_pick(model.s.deck, Ammo.AMMO, int(s.seed) + int(s.get("node", 0)))
	if rare.is_empty() or options.has(rare): return options
	var result := options.duplicate()
	if boss and result.size() >= 3: result = [rare] + result.slice(0, result.size() - 1)
	else: result.append(rare)
	return result

func _reward_options() -> Array:
	if modern_places() and s.phase == "event": return s.get("encounter", {}).get("offers", []).duplicate()
	if modern_places() and s.phase == "supply" and not node().get("workshop", false):
		return s.supply_offers.duplicate() if not s.get("supply_offers", []).is_empty() else _supply_options()
	if engine_reward(): return []
	if first_ammo_reward(): return Model.FocusBuild.opening_options(model.s) if Model.FocusBuild.enabled(s) else Content.Acquisition.first_options(int(s.seed), str(s.gun), s.parts, str(s.loadout))
	if boss_loot(): return boss_ammo_options()
	if node().get("elite", false):
		# Elites: the upgraded salvage round next to the part choices (salvage.gd).
		var elite_card := salvage_card()
		return [elite_card.id] if not elite_card.is_empty() else []
	var options := Content.rewards(node(), int(s.seed), model.s.deck, s.equipped_parts if int(s.get("roster_version",1))>=3 else [], int(s.get("discovery_version",0)))
	if Model.FocusBuild.enabled(s): return _with_salvage(_mixed_rewards(Model.FocusBuild.rewards(model.s, node(), options)))
	return Content.Rhythm.rewards(node(), model.s.deck, options) if int(s.get("roster_version",1)) >= Content.Rhythm.VERSION else options

## Mixed round rewards (reward_mix.gd, new runs): one main card (upgrade if offered, else a copy),
## another attack round (the family held least), one support round; the old cards fill gaps.
func _mixed_rewards(options: Array) -> Array:
	if not Model.RewardMix.enabled(model.s): return options
	var main := Model.FocusBuild.supply_round(model.s)
	if main.is_empty(): return options
	var family := Ammo.source_id(main)
	var improved := Model.FocusBuild.upgrade(main)
	var result: Array = [improved if options.has(improved) else main]
	var pool := Content.ammo_pool(node(), int(s.get("discovery_version", 0)))
	var other := Model.TagBuild.fire_combo_partner(model.s, pool, family)
	if other.is_empty(): other = Model.RewardMix.other_attack(pool, model.s.deck, family, int(s.seed) + int(node().id))
	if not other.is_empty() and int(s.get("discovery_version", 0)) >= 2:
		other = Ammo.Variants.offer(other, Ammo.AMMO, Content.rng(int(s.seed), int(node().id) + 5300), node())
	if not other.is_empty() and not result.has(other): result.append(other)
	for id in options:
		if Model.FocusBuild.supports_for(model.s, family).has(Ammo.source_id(str(id))) and not result.has(id):
			result.append(id)
			break
	for id in options:
		if result.size() >= 3: break
		if not result.has(id): result.append(id)
	return result.slice(0, 3)

## The salvage card of the fight just won (salvage.gd): {id, kind, name}, or {}.
func salvage_card() -> Dictionary:
	if s.phase != "reward" or s.resolved or engine_reward() or first_ammo_reward(): return {}
	var card: Dictionary = Model.Salvage.card(model.s, bool(node().get("elite", false)), str(node().get("kind", "")) == "boss")
	if v3_ammo() and card.has("id") and Ammo.AMMO.has(_v3_round(str(card.id))):
		card = card.duplicate()
		card.id = _v3_round(str(card.id))
		if card.has("name"): card.name = Ammo.AMMO[card.id].name
	return card

## Normal fights: keep the main card and a missing fire partner when adding salvage.
func _with_salvage(options: Array) -> Array:
	var salvage := salvage_card()
	if salvage.is_empty() or options.has(salvage.id): return options
	var result := options.duplicate()
	var slot := 1
	if result.size() > slot:
		var family := Ammo.source_id(str(result[0]))
		var partner := Model.TagBuild.fire_combo_partner(model.s, [result[slot]], family)
		if not partner.is_empty(): slot = 2
	if result.size() <= slot: result.append(salvage.id)
	else: result[slot] = salvage.id
	return result

func _supply_options() -> Array:
	var found := Content.rewards(node(), int(s.seed), model.s.deck, s.equipped_parts, int(s.discovery_version))
	if Model.FocusBuild.enabled(s): return _mixed_rewards(Model.FocusBuild.rewards(model.s, node(), found))
	var eligible: Array = []
	for id in model.s.deck:
		if Ammo.COMPRESSIONS.has(id) and Ammo.grade(id) <= 0 and not eligible.has(id): eligible.append(id)
	var single: Array = eligible.filter(func(id): return model.s.deck.count(id) == 1)
	if not single.is_empty(): eligible = single
	var special: Array = eligible.filter(func(id): return Ammo.source_id(id) != "basic")
	if not special.is_empty(): eligible = special
	if not eligible.is_empty():
		var random := Content.rng(int(s.seed), int(s.node) + 7193)
		var matching: String = eligible[random.randi_range(0, eligible.size() - 1)]
		found.erase(matching)
		found.push_front(matching)
	return found.slice(0, 3)

func encounter_scene() -> Dictionary:
	return Encounters.scene(str(node().get("event", "siphon")))

func _resolve_encounter(choice: String, value: String, replacement: String) -> bool:
	var stage: String = s.get("encounter", {}).get("stage", "")
	if choice == "skip" and stage in ["", "loot"]:
		s.encounter = {"choice":"skip", "stage":"finished", "offers":[]}
		s.resolved = true
		s.message = "흔적을 뒤로하고 길을 이어갑니다."
	elif choice == "encounter" and stage.is_empty():
		var option := Encounters.choice(str(node().event), value)
		if option.is_empty() or int(s.credits) < int(option.cost): return false
		var result := Encounters.outcome(str(node().event), value, int(s.seed), int(s.node))
		s.credits -= int(option.cost)
		s.encounter = {"choice":value, "stage":"finished", "offers":[]}
		s.message = result.text
		collect_lore(2 + int(s.region) * 4)
		match str(result.type):
			"combat": s.encounter.stage = "ambush"
			"ammo":
				s.encounter.stage = "loot"
				s.encounter.offers = Content.rewards(node(), int(s.seed), model.s.deck, s.equipped_parts, int(s.discovery_version))
				s.credits += int(result.amount)
			"credits": s.credits += int(result.amount)
			"grow":
				# 수리소 (encounter_scenes.gd): one owned special grows a step for free; with nothing to grow
				# the paid cost comes back with a little extra.
				var grown := _encounter_grow()
				if grown.is_empty():
					s.credits += int(option.cost) + 6
					s.message += "\n손볼 탄이 없어 주인이 값을 돌려주고 동전을 얹어 준다. · +%dCr" % (int(option.cost) + 6)
				else: s.message += "\n%s · %s" % [Ammo.AMMO[grown].name, Ammo.Growth.label(grown, Ammo.AMMO)]
		# 정비 도구 from a quiet choice (encounter_scenes.gd "tool"), drawn like a reward.
		if result.get("tool", false) and FieldTools.enabled(s):
			var tool_id := FieldTools.reward_for(int(s.seed), int(s.node) * 13 + 5, s.tools)
			_grant_tool(tool_id)
			s.message += "\n정비 도구 · %s%s" % [FieldTools.name_of(tool_id), " (도구 칸이 가득 참)" if not str(s.tool_offer).is_empty() else " 획득"]
		s.resolved = s.encounter.stage == "finished"
	elif choice == "fight" and stage == "ambush":
		var battle: Dictionary = node().duplicate(true)
		battle.kind = "combat"
		battle.name = str(encounter_scene().title)
		battle.route = "stairs"
		s.encounter.stage = "combat"
		_begin_combat(battle)
	elif choice == "ammo" and stage == "loot" and reward_options().has(value) and can_acquire_ammo(value, replacement):
		_acquire_ammo(value, replacement)
		s.encounter.stage = "finished"
		s.resolved = true
	else: return false
	_log("encounter", {"choice":choice,"value":value,"stage":s.encounter.stage})
	return true

## A free growth step for one owned special (조우 수리소): an ungrown one first, picked by seed and room.
## Returns the grown id, or "".
func _encounter_grow() -> String:
	var candidates: Array = growable_ammo_ids().filter(func(id): return not Model.SpecialHand.is_basic(str(id)))
	var fresh: Array = candidates.filter(func(id): return Ammo.Growth.level(str(id), Ammo.AMMO) == 0)
	if not fresh.is_empty(): candidates = fresh
	if candidates.is_empty(): return ""
	var id := str(candidates[posmod(int(s.seed) + int(s.node) * 7, candidates.size())])
	var target := Ammo.Growth.next_id(id, Ammo.AMMO)
	model.s.deck[model.s.deck.find(id)] = target
	return target

func engine_reward() -> bool:
	return s.get("phase", "") == "reward" and int(s.get("build_version",0))==1 and int(s.clears)==1 and (int(s.get("discovery_version",0)) < 3 or int(s.get("opening_reward_step",2)) == 0) and not Model.GrowthV2.enabled(model.s)

func first_ammo_reward() -> bool:
	return s.get("phase", "") == "reward" and int(s.get("discovery_version",0)) >= 3 and int(s.clears)==1 and int(s.get("opening_reward_step",2)) == 1

func reward_note(id: String) -> String:
	var kit := _epic_kit_targets(id)
	if not kit.is_empty(): return "고르면 %s %d장이 %s 바뀝니다" % ["보유 특수탄" if special_capacity() > 0 else "일반탄", kit.size(), Ammo.josa(str(Ammo.AMMO[_epic_kit_round(id)].name), "로", "으로")]
	if first_ammo_reward() and v3_ammo(): return Ammo.AmmoV3.note(id, Ammo.AMMO)
	return Model.FocusBuild.opening_note(id) if first_ammo_reward() and Model.FocusBuild.enabled(s) else ""

## The round an 에픽 kit brings (a v3 run: its v3 card).
func _epic_kit_round(id: String) -> String:
	return _v3_round(str(Ammo.PartsV3.EPIC_KIT[id]))

func opening_ammo_package(id: String) -> Array:
	return Model.FocusBuild.package(id)

func opening_ammo_package_text(id: String) -> String:
	return Model.FocusBuild.package_text(id, opening_ammo_package(id))

func deck_with_opening_package(id: String) -> Array:
	if special_capacity() > 0: return _pile_swap(model.s.deck, opening_ammo_package(id))
	return Model.FocusBuild.replace_opening(model.s.deck, id, opening_ammo_package(id))

## 탄띠: incoming specials take the place of owned specials, so the pile keeps its size. The family
## the run holds most of gives up a card first (the opening's duplicates thin out), then the weakest;
## a card of an incoming family stays. Returns the new deck, or [] when there is nothing to swap.
func _pile_swap(deck: Array, incoming: Array) -> Array:
	var result := deck.duplicate()
	var keep: Array = incoming.map(func(id): return Ammo.source_id(str(id)))
	for id in incoming:
		var counts := {}
		for owned in result:
			if Model.SpecialHand.is_basic(str(owned)) or incoming.has(owned): continue
			counts[Ammo.source_id(str(owned))] = int(counts.get(Ammo.source_id(str(owned)), 0)) + 1
		var pick := -1
		for i in range(result.size()):
			var owned := str(result[i])
			if Model.SpecialHand.is_basic(owned) or keep.has(Ammo.source_id(owned)) or Ammo.Growth.level(owned, Ammo.AMMO) > 0: continue
			if pick < 0: pick = i; continue
			var best := str(result[pick])
			var more := int(counts.get(Ammo.source_id(owned), 0)) - int(counts.get(Ammo.source_id(best), 0))
			if more > 0 or (more == 0 and Ammo.damage(owned, model.s) < Ammo.damage(best, model.s)): pick = i
		if pick < 0: return []
		result[pick] = id
	return result

## What the opening package / 에픽 kit trades away, for the reward text.
func package_trade_text(count: int) -> String:
	return "보유 특수탄 %d장 교체" % count if special_capacity() > 0 else "일반탄 %d장 교체" % count

func replaceable_basics() -> Array:
	return Content.Acquisition.replaceable(model.s.deck) if int(s.get("discovery_version",0)) >= 3 else []

func replaceable_ammo() -> Array:
	return Content.Acquisition.replaceable_owned(model.s.deck) if Model.Reserve.inventory_enabled(s) else replaceable_basics()

func workshop_ammo_options() -> Array:
	return _v3_offers(_workshop_ammo_options(), int(s.get("node", 0)) + 8711)

func _workshop_ammo_options() -> Array:
	if not Model.Reserve.inventory_enabled(s) or s.phase != "supply" or (s.resolved and not workshop_extra_open()) or not node().get("workshop", false): return []
	var offered := Content.rewards(node(), int(s.seed), model.s.deck, s.equipped_parts, int(s.discovery_version))
	if Model.FocusBuild.enabled(s): return Model.FocusBuild.rewards(model.s, node(), offered)
	var families: Array = offered.map(func(id): return Ammo.source_id(str(id)))
	var random := Content.rng(int(s.seed), int(s.node) + 8711)
	for id in Content.shuffle(Content.ammo_pool(node(), int(s.discovery_version)), random):
		if not families.has(Ammo.source_id(str(id))):
			offered.append(Ammo.Variants.offer(id, Ammo.AMMO, random, node()))
			break
	return offered

## 탄띠 (special_hand.gd pile_capacity): how many specials this run carries now; 0 = no limit.
func special_capacity() -> int:
	return Model.SpecialHand.pile_capacity(int(s.get("region", 0))) if Model.SpecialHand.v2(model.s) else 0

## Whether taking the special `id` needs another special to go (the 탄띠 is full).
func special_pile_full(id: String) -> bool:
	return special_capacity() > 0 and Ammo.AMMO.has(id) and not Model.SpecialHand.is_basic(id) and model.special_count() >= special_capacity()

func can_acquire_ammo(id: String, replace_id: String = "") -> bool:
	if not Ammo.AMMO.has(id) or Ammo.is_temporary(id): return false
	# 탄띠: a full special pile takes a new special only in place of a special (same count).
	if special_pile_full(id):
		if replace_id.is_empty() or Model.SpecialHand.is_basic(replace_id): return false
	# 특수탄 손패 장전: a special round rides on top of the carry limit (model.carried).
	if replace_id.is_empty(): return model.carried() < model.deck_limit() or (Model.SpecialHand.enabled(model.s) and not Model.SpecialHand.is_basic(id))
	return replaceable_ammo().has(replace_id) and replace_id != id

## 다듬기 (2026-11-20, history/design/growth-grades-v3-process-2026-11-19.md §15): on 파츠 등급 v3 a special round taken as a reward can
## replace the weakest 일반탄 — the deck refining the 공방's 탄종 교체 did before it left.
func basic_swap_target(id: String) -> String:
	if not Ammo.PartsV3.enabled(model.s) or not Ammo.AMMO.has(id) or Ammo.source_id(id) == "basic": return ""
	# The opening package replaces its own 일반탄 (reward() refuses a second swap there).
	if s.phase == "reward" and first_ammo_reward(): return ""
	var best := ""
	for owned in replaceable_ammo():
		if Ammo.source_id(str(owned)) != "basic" or not can_acquire_ammo(id, str(owned)): continue
		if best.is_empty() or Ammo.damage(str(owned), model.s) < Ammo.damage(best, model.s): best = str(owned)
	return best

## 에픽 보강 후보 epic_kit (part_grades_v3.gd): the weakest 일반탄 an 에픽 from the chest swaps for its rounds.
func _epic_kit_targets(id: String) -> Array:
	if not Ammo.PartsV3.epic_kit or not Ammo.PartsV3.EPIC_KIT.has(id) or not epic_offers().has(id): return []
	# Deck entries, not profiles: two copies of the same 일반탄 are two swaps.
	var allowed: Array = replaceable_ammo()
	# 탄띠: the kit's rounds take the place of specials (the pile keeps its size).
	if special_capacity() > 0:
		var incoming: Array = []
		for i in range(Ammo.PartsV3.EPIC_KIT_COUNT): incoming.append(_epic_kit_round(id))
		var swapped := _pile_swap(model.s.deck, incoming)
		if swapped.is_empty(): return []
		var gone: Array = []
		var left: Array = swapped.duplicate()
		for owned in model.s.deck:
			var at := left.find(owned)
			if at >= 0: left.remove_at(at)
			else: gone.append(owned)
		return gone
	var basics: Array = model.s.deck.filter(func(owned): return Ammo.source_id(str(owned)) == "basic" and allowed.has(owned))
	basics.sort_custom(func(a, b): return Ammo.damage(str(a), model.s) < Ammo.damage(str(b), model.s))
	return basics.slice(0, Ammo.PartsV3.EPIC_KIT_COUNT)

func _acquire_ammo(id: String, replace_id: String) -> void:
	id = _v3_round(id)
	if replace_id.is_empty(): model.s.deck.append(id)
	else: model.s.deck[model.s.deck.find(replace_id)] = id
	s.message = "%s 1장 %s" % [Ammo.AMMO[id].name, "획득 · %s 1장 교체" % Ammo.AMMO[replace_id].name if not replace_id.is_empty() else "추가"]

func _offer_owned() -> Array:
	return (s.parts + ["field_press", "reserve"] if magazine_enabled() else s.parts) + _v3_dead_parts()

func part_rewards() -> Array:
	if engine_reward(): return Ammo.PARTS.keys().filter(func(id): return Model.Engines.IDS.has(id) and not s.parts.has(id))
	if first_ammo_reward(): return []
	var epics := epic_offers()
	if not epics.is_empty(): return epics
	var rares := rare_offers()
	if not rares.is_empty(): return rares
	if Ammo.collectible_drives(model.s) and boss_loot() and int(s.region) == 0:
		if Economy.opening_parts(s): return []
		var choices := Content.shuffle(Ammo.DRIVE_PARTS.filter(func(id): return not s.parts.has(id)), Content.rng(int(s.seed), int(s.node) + 5701))
		var fit := Economy.Choices.first_boss_part(unowned_part_pool(), model.s)
		if not fit.is_empty(): choices.insert(mini(1, choices.size()), fit)
		return choices
	var opening := opening_part_offer()
	if not opening.is_empty(): return [opening]
	if not node().get("elite", false): return []
	var options: Array = []
	for offer in Content.offers(node(), int(s.seed), 0, str(s.gun), _offer_owned(), s.get("shop_seen_parts", []), [], [], int(s.get("discovery_version",0)), int(s.get("focus_build_version",0)),model.s):
		if offer.type == "part" and not s.parts.has(offer.id): options.append(offer.id)
	if Ammo.collectible_drives(model.s) and int(s.region) == 4 and int(s.floor) == 8:
		var fit := Economy.Choices.final_elite_part(unowned_part_pool(), model.s, s.parts)
		if not fit.is_empty() and not options.has(fit):
			var slot := options.find_custom(func(id): return Ammo.part_grade(id, model.s) == 1)
			if slot == -1 and options.size() == 2:
				var keep := options.find_custom(func(id): return Ammo.DRIVE_PARTS.has(id))
				if keep == -1: keep = options.find_custom(func(id): return Ammo.part_grade(id, model.s) == 2)
				slot = 0 if keep == 1 else 1
			if slot == -1: options.append(fit)
			else: options[slot] = fit
	return options.slice(0, 2)

## 파츠 등급 v3: the first boss offers three unowned 에픽 beside its rounds (one pick in all), so
## the run's engine is a choice at a fixed point instead of a shop roll (history/design/growth-grades-v3-process-2026-11-19.md §4).
func epic_offers() -> Array:
	var epic_region: int = Ammo.PartsV3.epic_region_override if Ammo.PartsV3.epic_region_override >= 0 else Ammo.PartsV3.EPIC_OFFER_REGION
	if not Ammo.PartsV3.enabled(model.s) or not boss_loot() or int(s.region) != epic_region: return []
	var pool := unowned_part_pool().filter(func(id): return Ammo.part_grade(str(id), model.s) == Ammo.PartsV3.EPIC)
	var offers: Array = Content.shuffle(pool, Content.rng(int(s.seed), int(s.node) + 7307))
	# 후반 고착 풀기 (2026-11-23): any drive may be the one in the chest, in the shuffled order.
	if Ammo.PartsV3.spread_offers(model.s) and Ammo.PartsV3.epic_spread and Ammo.PartsV3.epic_first_override.is_empty(): return Ammo.PartsV3.epic_chest(offers)
	# One of the three is the gun's own drive (its former built-in engine), so a gun that leans on a
	# drive — 스플린터's 연쇄 — is not left to the shuffle (2026-11-20).
	var own := Ammo.PartsV3.epic_first_override if not Ammo.PartsV3.epic_first_override.is_empty() else Ammo.gun_engine(str(s.gun), true)
	if offers.has(own):
		offers.erase(own)
		offers.push_front(own)
	return offers.slice(0, Ammo.PartsV3.EPIC_OFFERS)

## 파츠 등급 v3: the first boss offers three unowned 희귀 beside its rounds (one fitting the deck first).
func rare_offers() -> Array:
	if not Ammo.PartsV3.enabled(model.s) or not boss_loot() or int(s.region) != Ammo.PartsV3.RARE_OFFER_REGION: return []
	var pool := unowned_part_pool().filter(func(id): return Ammo.part_grade(str(id), model.s) == 1)
	var offers: Array = Content.shuffle(pool, Content.rng(int(s.seed), int(s.node) + 7309))
	# Spread first card (2026-11-23): one of the main round's own three fits, picked by the shuffle.
	var fit := Ammo.PartsV3.rare_fit(offers, Economy.Choices.family(model.s))
	if fit.is_empty(): fit = Economy.Choices.first_boss_part(pool, model.s)
	if not fit.is_empty() and offers.has(fit):
		offers.erase(fit)
		offers.push_front(fit)
	return offers.slice(0, Ammo.PartsV3.EPIC_OFFERS)

func unowned_part_pool() -> Array:
	var owned := _offer_owned()
	return Content.obtainable_parts(str(s.gun), int(s.discovery_version), int(s.get("focus_build_version", 0)), model.s).filter(func(id): return not owned.has(id))

func field_shop_active() -> bool:
	return s.phase == "shop" and s.get("field_shop", false)

func field_shop_ready() -> bool:
	return s.phase == "map" and (int(s.region) > 0 or Ammo.AmmoV3.shop_parts(model.s)) and int(s.get("shopless_wins", 0)) == terminal_wins() and not field_shop_pool().is_empty()

## Wins without a shop that open the 보급 단말기: 2 from 탄환 v3 11 (every region), otherwise 3 (2구역부터).
func terminal_wins() -> int:
	return Ammo.AmmoV3.terminal_wins(model.s, Economy.FIELD_SHOP_WINS) if model != null else Economy.FIELD_SHOP_WINS

func first_supply_terminal() -> bool:
	return false

func field_shop_pool() -> Array:
	return unowned_part_pool().filter(func(id): return not Ammo.DRIVE_PARTS.has(id) and Ammo.part_grade(id, model.s) in [0, 1])

func field_part_price(id: String) -> int:
	return Economy.FIELD_COMMON_PRICE if Ammo.part_grade(id, model.s) == 0 else 30

func open_field_shop() -> bool:
	if not field_shop_ready(): return false
	var pool := field_shop_pool()
	var preferred := Economy.Choices.first_boss_part(pool, model.s, true)
	var commons := pool.filter(func(id): return Ammo.part_grade(id, model.s) == 0)
	var common := Economy.Choices.field_common_part(commons, model.s)
	if common.is_empty() and not commons.is_empty(): common = str(commons[0])
	var offers := []
	for id in [preferred, common] + pool:
		if id.is_empty() or offers.any(func(offer): return offer.id == id): continue
		offers.append({"id":id, "type":"part", "price":field_part_price(id), "sold":false})
		if offers.size() == 2: break
	s.offers = offers
	_charge_offers()
	s.phase = "shop"
	s.field_shop = true
	s.shopless_wins = 0
	_log("field_shop", {})
	return true

func field_shop_purchased() -> bool:
	return field_shop_active() and s.offers.any(func(offer): return offer.sold)

func opening_part_offer() -> String:
	if s.phase != "reward" or s.resolved or first_ammo_reward(): return ""
	return opening_part_at(node())

func opening_part_at(room: Dictionary) -> String:
	if model != null and Ammo.AmmoV3.field_parts(model.s): return field_part_at(room)
	if not Economy.opening_parts(s) or not s.parts.is_empty(): return ""
	if int(room.get("region", -1)) != 0 or int(room.get("floor", 0)) < 3 or room.get("kind", "") != "combat": return ""
	return Economy.Choices.opening_part(unowned_part_pool(), model.s)

## 일반 전투 파츠 (ammo_v3 10, 2026-12-01): a normal fight of a region, from its FIELD_PART_FLOOR,
## shows one part beside its cards until the region's first is taken from such a reward. Parts bought
## or won elsewhere do not cancel it. 1구역 keeps the opening choice (the main family's part or a
## support/reload/magazine part); later regions draw a seeded part that fits the main round. Never an
## 에픽 or a drive (those stay with bosses and elites).
func field_part_at(room: Dictionary) -> String:
	if str(room.get("kind", "")) != "combat" or bool(room.get("elite", false)): return ""
	var region := int(room.get("region", -1))
	if region < 0 or int(room.get("floor", 0)) < Ammo.AmmoV3.field_part_floor(region): return ""
	if field_part_taken(region): return ""
	var dead := _v3_dead_parts()
	var pool := unowned_part_pool().filter(func(id): return not dead.has(id) and not Ammo.DRIVE_PARTS.has(id) and Ammo.part_grade(str(id), model.s) != Ammo.PartsV3.EPIC)
	if pool.is_empty(): return ""
	if region == 0:
		var opening := Economy.Choices.opening_part(pool, model.s)
		if not opening.is_empty(): return opening
	# Later regions: a seeded part that fits the main round (build_choices.gd modules), then the opening
	# choice, then any — a blind pick from the whole pool handed out downside parts.
	var fits: Array = Economy.Choices.modules(pool, model.s)
	if not fits.is_empty(): return str(Content.shuffle(fits, Content.rng(int(s.seed), region * 977 + 4409))[0])
	var common := Economy.Choices.opening_part(pool, model.s)
	if not common.is_empty(): return common
	return str(Content.shuffle(pool, Content.rng(int(s.seed), region * 977 + 4409))[0])

func field_parts_on() -> bool:
	return model != null and Ammo.AmmoV3.field_parts(model.s)

func field_part_taken(region: int) -> bool:
	return s.log.any(func(entry): return str(entry.get("action", "")) == "reward" and int(entry.get("region", -1)) == region and bool(entry.get("detail", {}).get("field_part", false)))

## Normal-fight reward row "remove one round" (reward_trim.gd): new runs, normal fights only,
## never below the deck minimum.
func can_trim_reward() -> bool:
	if not Model.RewardTrim.enabled(model.s) or s.phase != "reward" or s.resolved: return false
	if engine_reward() or first_ammo_reward() or boss_loot() or node().get("elite", false) or node().kind == "boss": return false
	return model.s.deck.size() > minimum_deck()

func trim_reward_options() -> Array:
	return Model.RewardTrim.options(model.s.deck) if can_trim_reward() else []

func can_equip_reward(id: String) -> bool:
	var proposed: Array = equipped_parts()
	proposed.append(id)
	return Ammo.valid_part_set(str(s.gun), proposed, model.s)

## 보상 교체 (2026-12-02, after the shop and terminal 교체 구매): the mounted parts an elite or boss
## part reward can take the place of, when it would otherwise go to storage.
func reward_part_exchange_options(id: String) -> Array:
	if s.phase != "reward" or s.resolved or not part_rewards().has(id) or s.parts.has(id) or can_equip_reward(id): return []
	var options: Array = []
	for outgoing in equipped_parts():
		var proposed: Array = equipped_parts()
		proposed[proposed.find(outgoing)] = id
		if Ammo.valid_part_set(str(s.gun), proposed, model.s): options.append(outgoing)
	return options

func compressible_ids() -> Array:
	var result: Array = []
	if model.s.deck.size() <= minimum_deck(): return result
	for source in Ammo.COMPRESSIONS:
		if model.s.deck.count(source) >= 2: result.append(source)
	return result

func growable_ammo_ids() -> Array:
	var result: Array = []
	if not Ammo.Growth.enabled(model.s): return result
	for id in model.s.deck:
		var target := Ammo.Growth.next_id(id, Ammo.AMMO)
		if target.is_empty() or result.has(id): continue
		if Ammo.growth_stat(id, model.s) != Ammo.growth_stat(target, model.s): result.append(id)
	return result

func ammo_growth_price(id: String) -> int:
	return workshop_work_price() + charge(Ammo.Growth.price(id, Ammo.AMMO))

func minimum_deck() -> int:
	return Model.Roles.minimum(model.s)

func bag_growth_limit() -> int:
	if Model.Roles.enabled(model.s):return mini(Model.Roles.BAG_STEPS,1+region_tier()+(1 if s.phase=="gate" else 0))
	# Gates invest toward the next region; workbenches use the current region's cap.
	return mini(Ammo.MAX_BAG_CAPACITY, 6 + region_tier() + (1 if s.phase == "gate" else 0))

func can_grow_bag() -> bool:
	if Ammo.PartsV3.enabled(model.s): return false  # 파츠 등급 v3: the carry limit is the outfit's
	if Model.Roles.enabled(model.s):return int(s.bag_upgrades)<bag_growth_limit()
	return int(s.get("bag_version", 0)) == Ammo.BAG_VERSION and Ammo.hand_capacity(model.s) < bag_growth_limit()

func bag_growth_hint() -> String:
	if Model.Roles.enabled(model.s):
		if int(s.bag_upgrades)>=Model.Roles.BAG_STEPS:return "가방 확장 완료 · 탄약 상한 %d발"%model.deck_limit()
		return "탄약 상한 %d → %d발"%[model.deck_limit(),model.deck_limit()+2] if can_grow_bag() else "현재 구역 한도 · 다음 구역에서 확장"
	if int(s.get("bag_version", 0)) != Ammo.BAG_VERSION: return "새 원정에서 가방 성장 가능"
	if Ammo.hand_capacity(model.s) >= Ammo.MAX_BAG_CAPACITY: return "최대 10장 도달"
	if not can_grow_bag(): return "현재 구역 한도 · 다음 구역에서 확장"
	if magazine_enabled(): return "탄약 상한 %d → %d발" % [model.deck_limit(), mini(40, model.deck_limit()+2)]
	if Model.Reserve.inventory_enabled(s): return "손패 +1 · 휴대 상한 %d → %d장 · 탄약 지급 없음" % [model.deck_limit(), mini(40, model.deck_limit()+2)]
	return "구역 한도 %d장 · 최종 10장" % bag_growth_limit()

func _grow_bag() -> void:
	s.bag_upgrades += 1
	model.s.bag_upgrades = s.bag_upgrades
	s.message = "가방 확장 · 다음 교전부터 손패 %d장" % Ammo.hand_capacity(model.s)
	if magazine_enabled():
		s.message = "가방 확장 · 탄약 상한 %d발" % model.deck_limit()
		return
	if Model.Reserve.inventory_enabled(s): s.message += " · 휴대 상한 %d장 · 탄약 지급 없음" % model.deck_limit()

func gate(choice: String, ammo_id: String = "", sources: Array = []) -> bool:
	if s.phase != "gate" or s.resolved: return false
	if modern_gates():
		if choice=="skip": pass
		elif not gate_options().has(choice): return false
		elif Ammo.AmmoV3.is_mastery_option(choice):
			if not Ammo.AmmoV3.add_mastery(model.s, choice, Ammo.AMMO): return false
		elif choice=="mastery":
			if not Model.GrowthV2.add_mastery(model.s): return false
		elif choice == "mastery_basic":
			if not Model.GrowthV2.add_basic_mastery(model.s): return false
		elif choice=="drive":
			if not Gates.grow_drive(model.s): return false
		elif choice=="mastery_support":
			if not Model.GrowthV2.add_mastery(model.s, true): return false
		elif choice=="production":
			if not Gates.can_produce(model.s,ammo_id,sources): return false
			for id in sources: model.s.deck.erase(id)
			for i in range(3): model.s.deck.append(ammo_id)
		else:
			model.s.gate_mods[choice] = Gates.level(model.s,choice)+1
		_log("gate_upgrade", {"choice":choice,"ammo":ammo_id,"sources":sources.duplicate()})
	elif choice == "slot" and int(s.slots) < 2: s.slots += 1
	elif choice == "bag" and can_grow_bag(): _grow_bag()
	elif choice == "credits": s.credits += 24
	elif choice == "compress" and compressible_ids().has(ammo_id):
		model.s.deck.erase(ammo_id)
		model.s.deck.erase(ammo_id)
		model.s.deck.append(Ammo.compressed_id(ammo_id))
	else: return false
	_log("gate", {"choice": choice, "ammo": ammo_id})
	s.resolved = true
	if modern_gates():
		s.message = "개조를 건너뛰었습니다. 재정비를 마치면 출발하세요." if choice == "skip" else "관문 개조를 적용했습니다. 재정비를 마치면 출발하세요."
		if choice == "growth": s.message = Gates.summary(choice,model.s)+" · 다음 전투부터 조건 달성 후 추가 성장"
		if Ammo.AmmoV3.is_mastery_option(choice): s.message = "%s 숙련 Lv%d · 재정비를 마치면 출발하세요." % [Gates.name_of(choice, model.s), Ammo.AmmoV3.mastery_now(model.s, choice)]
		return true
	_advance_region()
	return true

## Drive tune (2026-11-10, growth structure v2): the shop's former compressor slot raises the
## gun's built-in drive by 2 levels for credits (12, 18, 24 ... Cr), up to 12. With the gate's
## 구동 강화 (+4) it replaces the automatic per-win growth. Credits were left unspent (110+)
## in every v2 climb, so this is also their main late use.
func drive_level() -> int:
	return int(model.s.get("engine", {}).get("levels", {}).get(Ammo.tunable_drive(model.s), 0))

func drive_tune_price() -> int:
	return charge(12 + 6 * (drive_level() / 2))

func can_tune_drive() -> bool:
	return s.phase == "shop" and not place_roles() and not Ammo.PartsV3.enabled(model.s) and not field_shop_active() and Model.GrowthV2.enabled(model.s) and not Ammo.tunable_drive(model.s).is_empty() and model.s.has("engine") and drive_level() < Model.Engines.Growth.V2_LIMIT and int(s.credits) >= drive_tune_price()

func tune_drive() -> bool:
	if not can_tune_drive(): return false
	var drive := Ammo.tunable_drive(model.s)
	var level := mini(Model.Engines.Growth.V2_LIMIT, drive_level() + 2)
	var price := drive_tune_price()
	s.credits -= price
	model.s.engine.levels[drive] = level
	_log("drive_tune", {"price": price, "level": level, "id": drive})
	return true

func can_buy_gate_bag() -> bool:
	if Ammo.PartsV3.enabled(model.s): return false  # 파츠 등급 v3: the bag grows at the 공방
	return Economy.enabled(s) and gate_ready() and not Economy.gate_service_used(s) and can_grow_bag() and int(s.credits)>=gate_charge(Economy.BAG_PRICE)

func buy_gate_bag() -> bool:
	if not can_buy_gate_bag():return false
	var price:=gate_charge(Economy.BAG_PRICE)
	s.credits-=price
	_grow_bag()
	s.gate_bag_used=true
	s.message="가방 확장 · 탄약 상한 +2발 · %dCr 사용"%price
	_log("gate_bag",{"price":price,"limit":model.deck_limit()})
	return true

func gate_copy_options() -> Array:
	if Ammo.PartsV3.enabled(model.s): return []  # 파츠 등급 v3: copies overlap the shop and depot
	if not Economy.enabled(s) or not gate_ready():return []
	var result: Array=[]
	for id in model.s.deck:
		if Ammo.source_id(id)!="basic" and not Ammo.is_temporary(id) and not result.has(id):result.append(id)
	return result

func gate_copy_price(id: String) -> int:
	return gate_charge(24 if Ammo.grade(id)==1 else 12)

func can_buy_gate_copy(id: String) -> bool:
	return gate_copy_options().has(id) and not Economy.gate_service_used(s) and int(s.credits)>=gate_copy_price(id) and can_acquire_ammo(id)

func buy_gate_copy(id: String) -> bool:
	if not can_buy_gate_copy(id):return false
	var price:=gate_copy_price(id)
	s.credits-=price
	_acquire_ammo(id,"")
	s.gate_ammo_used=true
	s.message="%s 1장 복제 · %dCr 사용"%[Ammo.AMMO[id].name,price]
	_log("gate_copy",{"id":id,"price":price})
	return true

func gate_part_offer() -> String:
	if Ammo.PartsV3.enabled(model.s): return ""  # 파츠 등급 v3: the first boss offers the 에픽 just before
	if not Economy.opening_parts(s) or not gate_ready() or int(s.region) != 0 or not s.boss_loot_paid or Economy.gate_service_used(s): return ""
	# 2026-11-15 (사용자 결정 "첫 관문 제시"): 스플린터's random spread leans on its former 연쇄 drive;
	# without it the gun stalled in region 2 (docs/qa/reports/ascension_ladder_2026-11-15.md). Drives
	# stay rare parts; the first gate offers this one for the usual paid service.
	if str(s.gun) == "scatter" and Ammo.collectible_drives(model.s) and not s.parts.has(SCATTER_GATE_DRIVE): return SCATTER_GATE_DRIVE
	return Economy.Choices.first_boss_part(unowned_part_pool(), model.s, true)

func can_buy_gate_part(id: String) -> bool:
	return not id.is_empty() and not Economy.gate_service_used(s) and int(s.credits) >= gate_charge(Economy.GATE_PART_PRICE) and id == gate_part_offer()

func buy_gate_part(id: String) -> bool:
	if not can_buy_gate_part(id): return false
	var price := gate_charge(Economy.GATE_PART_PRICE)
	s.credits -= price
	s.gate_part_bought = true
	_acquire_part(id)
	s.message = "%s 구매 · %s" % [Ammo.PARTS[id].name, "장착 완료" if is_equipped(id) else "보관함으로 이동"]
	_log("gate_part", {"id": id, "price": price})
	return true

func depart_gate() -> bool:
	if not gate_ready(): return false
	_log("gate_depart", {"region": next_region_id()})
	_advance_region()
	return true

func _advance_region() -> void:
	if Economy.enabled(s):s.gate_bag_used=false;s.gate_ammo_used=false
	if Economy.opening_parts(s): s.gate_part_bought = false
	s.region = next_region_id()
	s.floor = 0
	s.node = 0
	s.phase = "map"
	s.resolved = true
	profile.best_region = maxi(int(profile.best_region), region_number() - 1)
	s.message = "다음 목적지를 선택하세요."

func buy(index: int, replace_id: String = "") -> bool:
	if s.phase != "shop" or index < 0 or index >= s.offers.size(): return false
	if field_shop_purchased(): return false
	var offer: Dictionary = s.offers[index]
	if offer.sold or int(s.credits) < int(offer.price): return false
	if offer.type == "part":
		if not replace_id.is_empty(): return buy_part_and_replace(index,replace_id)
		if s.parts.has(offer.id): return false
		if not Ammo.PARTS.has(offer.id) or offer.id == "none": return false
	elif offer.type != "ammo" or offer.id == "basic" or not can_acquire_ammo(str(offer.id), replace_id): return false
	s.credits -= int(offer.price)
	offer.sold = true
	if Economy.enabled(s) and offer.get("intro_discount",false):s.intro_part_bought=true
	if offer.type == "part":
		_acquire_part(str(offer.id))
		if is_equipped(str(offer.id)):
			s.message = "%s 구매 · 빈 슬롯에 장착했습니다." % Ammo.PARTS[offer.id].name
		else:
			s.message = "%s 구매 · 장착 조건이 맞지 않아 보관함으로 이동했습니다." % Ammo.PARTS[offer.id].name
	else: _acquire_ammo(str(offer.id), replace_id)
	_log("purchase", {"id": offer.id, "price": offer.price, "removed":replace_id})
	return true

## 교체 구매 (2026-12-02, 사용자 "단말기에도 사면서 교체 넣어 줘"): the mounted parts this offer can take
## the place of (the set stays valid), for a part that would otherwise go to storage. Shop and terminal.
func part_exchange_options(index: int) -> Array:
	if s.phase != "shop" or index < 0 or index >= s.offers.size() or not can_manage_parts(): return []
	var offer: Dictionary = s.offers[index]
	if offer.type != "part" or offer.get("upgrade", false) or offer.sold or s.parts.has(offer.id) or can_equip_reward(str(offer.id)): return []
	var options: Array = []
	for outgoing in equipped_parts():
		var proposed: Array = equipped_parts()
		proposed[proposed.find(outgoing)] = offer.id
		if Ammo.valid_part_set(str(s.gun), proposed, model.s): options.append(outgoing)
	return options

## The shop's comparison can commit its selected slot in one transaction, even
## when buying the part would otherwise auto-fill an empty fifth slot.
func buy_part_and_replace(index: int, outgoing: String) -> bool:
	if s.phase!="shop" or index<0 or index>=s.offers.size() or not can_manage_parts(): return false
	var offer: Dictionary = s.offers[index]
	if offer.type!="part" or offer.get("upgrade",false) or offer.sold or s.parts.has(offer.id): return false
	var proposed: Array = equipped_parts().duplicate()
	var slot: int = proposed.find(outgoing)
	if slot<0: return false
	proposed[slot] = offer.id
	if not Ammo.valid_part_set(str(s.gun),proposed,model.s): return false
	if not buy(index): return false
	s.equipped_parts = proposed
	_sync_equipped_parts()
	s.message = "%s 구매 · %s 대신 장착" % [Ammo.PARTS[offer.id].name,Ammo.PARTS[outgoing].name]
	_log("replace_part",{"outgoing":outgoing,"incoming":offer.id,"equipped":proposed.duplicate()})
	return true

func buy_compressor_charge() -> bool:
	if magazine_enabled() or field_shop_active(): return false
	if s.phase != "shop" or bool(s.shop_compressor_bought) or int(s.compressor_charges) >= MAX_COMPRESSOR_CHARGES or int(s.credits) < COMPRESSOR_PRICE: return false
	s.credits -= COMPRESSOR_PRICE
	s.compressor_charges += 1
	s.shop_compressor_bought = true
	s.message = "압축 코어를 충전했습니다. 다음 전투에서도 남은 수량이 유지됩니다."
	_log("purchase_compressor", {"price": COMPRESSOR_PRICE, "charges": s.compressor_charges})
	return true

func reroll_cost() -> int:
	return charge(mini(9, 3 + int(s.get("shop_revision", 0)) * 2))

func reroll() -> bool:
	var cost := reroll_cost()
	if s.phase != "shop" or field_shop_active() or int(s.credits) < cost: return false
	s.credits -= cost
	s.shop_revision += 1
	_stock_shop(node())
	# Persistent visit-level lock deliberately survives offer replacement.
	_log("reroll", {"revision": s.shop_revision, "cost": cost})
	return true

func _stock_shop(shop_node: Dictionary) -> void:
	s.offers = Content.offers(shop_node, int(s.seed), int(s.shop_revision), str(s.gun), _offer_owned(), s.get("shop_seen_parts", []), s.get("shop_seen_ammo", []), s.equipped_parts if int(s.get("roster_version",1))>=3 else [], int(s.get("discovery_version",0)), int(s.get("focus_build_version",0)),model.s)
	if Model.FocusBuild.enabled(s):
		var main := Model.FocusBuild.supply_round(model.s)
		if Model.Roles.builds(model.s):main=preload("res://redesign/build_choices.gd").shop_ammo(model.s,shop_node,int(s.shop_revision))
		if not main.is_empty():
			s.offers[0].id = main
			s.offers[0].price = 24 if Ammo.grade(main) == 1 else 12
	Economy.stock(s,model.s,s.offers)
	_charge_offers()
	for offer in s.offers:
		if offer.type == "ammo" and not s.get("shop_seen_ammo", []).has(offer.id):
			if not s.has("shop_seen_ammo"): s.shop_seen_ammo = []
			s.shop_seen_ammo.append(offer.id)
		if offer.type == "part" and not s.shop_seen_parts.has(offer.id): s.shop_seen_parts.append(offer.id)

func shop_refine(id: String) -> bool:
	# Kept as a rejected legacy command so old automation cannot silently mutate
	# the new deck. Use the priced shop_compress or the gate decision instead.
	return false

const COMPRESSION_PRICE := 18
const TUNE_PRICE := 12

func tune(index: int, mode: String) -> bool:
	# Modern permanent growth is one exact pair -> one enhanced round.
	# Keep the old paid-shop command for legacy saves, and all already-owned IDs.
	if modern_places(): return false
	if s.phase != "shop" or int(s.get("discovery_version",0)) < 2 or bool(s.get("shop_tuned",false)) or int(s.credits) < TUNE_PRICE: return false
	if index < 0 or index >= model.s.deck.size(): return false
	var source := str(model.s.deck[index])
	var result := Ammo.Variants.tuned(source, Ammo.AMMO, mode)
	if result.is_empty(): return false
	model.s.deck[index] = result
	s.credits -= TUNE_PRICE
	s.shop_tuned = true
	s.message = "%s 1장 · %s. 같은 탄의 다른 사본은 유지됩니다." % [Ammo.AMMO[source].name, "화력 +1" if mode == "power" else "발열 −1"]
	_log("tune", {"source":source,"id":result,"price":TUNE_PRICE})
	return true


func shop_compress(id: String) -> bool:
	if modern_places(): return false
	if s.phase != "shop" or bool(s.get("shop_refined", false)) or int(s.credits) < COMPRESSION_PRICE or not compressible_ids().has(id): return false
	model.s.deck.erase(id)
	model.s.deck.erase(id)
	model.s.deck.append(Ammo.compressed_id(id))
	s.credits -= COMPRESSION_PRICE
	s.shop_refined = true
	s.message = "%s 일반 2장 → 고급 1장 · 덱에 영구 적용했습니다." % Ammo.AMMO[id].name
	_log("shop_compress", {"id": id, "price": COMPRESSION_PRICE})
	return true

func equipped_parts() -> Array:
	return s.get("equipped_parts", []).duplicate()

func _acquire_part(id: String) -> void:
	s.parts.append(id)
	if can_equip(id): s.equipped_parts.append(id)
	_sync_equipped_parts()

func is_equipped(id: String) -> bool:
	return s.get("equipped_parts", []).has(id)

func can_equip(id: String) -> bool:
	if not s.parts.has(id) or is_equipped(id): return false
	var proposed: Array = equipped_parts()
	proposed.append(id)
	return Ammo.valid_part_set(str(s.gun), proposed, model.s)

func can_manage_parts() -> bool:
	return not str(s.get("phase", "")) in ["combat", "won", "lost"]

func equip(id: String) -> bool:
	if not can_manage_parts(): return false
	if id == "none":
		if s.equipped_parts.is_empty(): return false
		s.equipped_parts = []
	elif not s.parts.has(id): return false
	elif is_equipped(id): s.equipped_parts.erase(id)
	elif can_equip(id): s.equipped_parts.append(id)
	else: return false
	_sync_equipped_parts()
	_log("equip", {"id": id, "equipped": s.equipped_parts.duplicate()})
	return true

func replace_part(outgoing: String, incoming: String) -> bool:
	if not can_manage_parts() or not s.parts.has(incoming) or is_equipped(incoming): return false
	var index: int = s.equipped_parts.find(outgoing)
	if index < 0: return false
	var proposed: Array = s.equipped_parts.duplicate()
	proposed[index] = incoming
	if not Ammo.valid_part_set(str(s.gun), proposed, model.s): return false
	s.equipped_parts = proposed
	_sync_equipped_parts()
	_log("replace_part", {"outgoing": outgoing, "incoming": incoming, "equipped": proposed.duplicate()})
	return true

func _sync_equipped_parts() -> void:
	model.s.equipped_parts = s.get("equipped_parts", []).duplicate()
	model.s.part = "none"
	model.s.push_left = Ammo.push_budget(model.s)
	model.s.supply = model.supply_capacity()
	model.s.exchange_left = mini(int(model.s.exchange_left), Ammo.exchange_capacity(model.s))

const PART_SALE_PRICE := 10

func can_dismantle(id: String) -> bool:
	return s.phase in ["shop", "supply"] and not field_shop_active() and s.parts.has(id) and not is_equipped(id)

func dismantle(id: String) -> bool:
	if not can_dismantle(id): return false
	_transfer_owned_part(id)
	_log("dismantle", {"id": id})
	return true

func can_sell_part(id: String) -> bool:
	return s.get("phase") == "shop" and not field_shop_active() and s.parts.has(id)

func sell_part(id: String) -> bool:
	if not can_sell_part(id): return false
	s.equipped_parts.erase(id)
	_transfer_owned_part(id)
	Model.PartTuning.forget_shop_upgrade(model.s, id)
	if model.s.has("engine") and Ammo.innate_engine(model.s) != id:
		model.s.engine.levels.erase(id)
		model.s.engine.gains.erase(id)
	_sync_equipped_parts()
	s.message = "%s 판매 · +%d Cr" % [Ammo.PARTS[id].name, PART_SALE_PRICE]
	_log("sell_part", {"id": id, "price": PART_SALE_PRICE})
	return true

func _transfer_owned_part(id: String) -> void:
	s.parts.erase(id)
	s.credits += PART_SALE_PRICE
	Model.BuildEngine.forget(model.s, id)
	if model.s.has("tag_growth"): model.s.tag_growth.erase(id)

func resolve(choice: String, ammo_id: String = "", replace_id: String = "") -> bool:
	var extra := workshop_extra_open() and choice != "skip"
	if (s.resolved and not extra) or not s.phase in ["supply", "event"]: return false
	var current := node()
	if modern_places() and s.phase == "event": return _resolve_encounter(choice, ammo_id, replace_id)
	if not replace_id.is_empty() and not (choice == "refit" and current.get("workshop", false) or choice == "ammo" and not current.get("workshop", false)): return false
	if choice == "skip": s.message = "현재 구성을 유지했습니다."
	elif current.get("workshop", false):
		var work_price := workshop_work_price()
		if choice == "grow_ammo": work_price = ammo_growth_price(ammo_id)
		elif choice == "part_tune": work_price = workshop_part_price(ammo_id)
		if int(s.credits) < work_price: return false
		if Ammo.PartsV3.enabled(model.s) and not Ammo.PartsV3.WORKSHOP_WORKS.has(choice): return false
		if choice == "refit" and not replace_id.is_empty() and workshop_ammo_options().has(ammo_id) and can_acquire_ammo(ammo_id, replace_id):
			_acquire_ammo(ammo_id, replace_id)
			s.message += " · 이번 무료 정비 사용"
		elif choice == "bag" and can_grow_bag():
			_grow_bag()
		elif choice == "grow_ammo" and growable_ammo_ids().has(ammo_id):
			var target := Ammo.Growth.next_id(ammo_id, Ammo.AMMO)
			var position: int = model.s.deck.find(ammo_id)
			model.s.deck[position] = target
			s.message = "%s · %s" % [Ammo.AMMO[target].name, Ammo.Growth.label(target, Ammo.AMMO)]
		elif choice == "compress" and not Ammo.Growth.enabled(model.s) and compressible_ids().has(ammo_id):
			model.s.deck.erase(ammo_id)
			model.s.deck.erase(ammo_id)
			model.s.deck.append(Ammo.compressed_id(ammo_id))
			s.message = Ammo.AMMO[ammo_id].name + " 2발 → 강화 탄환 1발 · 이번 정비를 사용했습니다."
		elif choice == "remove" and model.s.deck.size() > minimum_deck() and model.s.deck.has(ammo_id):
			model.s.deck.erase(ammo_id)
			s.message = Ammo.AMMO[ammo_id].name + " 1장을 덱에서 제거했습니다. 이번 정비를 사용했습니다."
		elif choice == "part_tune" and workshop_part_options().has(ammo_id) and Ammo.PartsV3.enabled(model.s):
			var star_line := Ammo.PartsV3.star_text(model.s, ammo_id)
			Ammo.PartsV3.apply_star(model.s, ammo_id)
			s.message = "%s %s" % [Ammo.PARTS[ammo_id].name, star_line]
		elif choice == "part_tune" and workshop_part_options().has(ammo_id):
			Model.PartTuning.upgrade_in_shop(model.s, ammo_id)
			s.message = "%s 개조 · %s · 이번 정비를 사용했습니다." % [Ammo.PARTS[ammo_id].name, Model.PartTuning.SHOP_UPGRADES[ammo_id]]
		elif choice == "drive" and can_grow_drive():
			var drive := Ammo.tunable_drive(model.s)
			var from_level := drive_level()
			model.s.engine.levels[drive] = mini(Model.Engines.Growth.V2_LIMIT, from_level + 2)
			s.message = "%s 성장 · 단계 %d → %d · 이번 정비를 사용했습니다." % [Ammo.PARTS[drive].name, from_level, int(model.s.engine.levels[drive])]
		elif choice == "core" and not modern_places() and int(s.compressor_charges) < MAX_COMPRESSOR_CHARGES:
			s.compressor_charges += 1
			s.message = "압축 코어 +1. 이번 정비를 사용했습니다."
		else: return false
		# A version-5 공방 stays open after a work, so the message does not say the visit is spent.
		if place_roles():
			s.message = s.message.replace(" · 이번 무료 정비 사용", "").replace(" · 이번 정비를 사용했습니다.", "").replace(" 이번 정비를 사용했습니다.", "").trim_suffix(".")
			if extra: s.message += " · 추가 작업"
		if work_price > 0:
			s.credits -= work_price
			s.message += " · %dCr" % work_price
		if place_roles(): s.workshop_works = workshop_works() + 1
	elif s.phase == "supply":
		if choice == "ammo" and reward_options().has(ammo_id) and can_acquire_ammo(ammo_id, replace_id):
			_acquire_ammo(ammo_id, replace_id)
		else: return false
	else:
		match str(current.event):
			"siphon":
				if choice != "power": return false
				s.credits += 20
				s.pressure = 2
				s.message = "20Cr 회수 · 다음 전투 시작 거리 −2m."
			"archive":
				if choice == "lore":
					collect_lore(2 + int(s.region) * 4)
					s.message = "도시 기록을 회수했습니다."
				elif choice == "ammo" and can_acquire_ammo(str(reward_options()[0]), replace_id):
					var id: String = reward_options()[0]
					_acquire_ammo(id, replace_id)
				else: return false
			"salvage":
				if choice != "sell" or model.s.deck.size() <= minimum_deck() or not model.s.deck.has(ammo_id): return false
				model.s.deck.erase(ammo_id)
				s.credits += 16
				s.message = Ammo.AMMO[ammo_id].name + " 1장 분해 · +16Cr."
	s.resolved = true
	var entry := {"choice": choice, "ammo": ammo_id, "removed":replace_id}
	if extra: entry.paid = true
	_log("resolve", entry)
	return true

func leave() -> bool:
	if not s.phase in ["shop", "supply", "event", "bypass"]: return false
	if s.phase in ["supply", "event"] and not s.resolved: return false
	if s.has("workshop_works"): s.erase("workshop_works")
	if field_shop_active():
		s.erase("field_shop")
		s.offers = []
	s.phase = "map"
	return true

func has_lore(id: int) -> bool:
	return profile.lore.any(func(known): return int(known) == id)

func collect_lore(id: int) -> void:
	if not has_lore(id):
		profile.lore.append(id)
		profile.lore.sort()

## 승천 (ascension.gd). Puts this new run on the ladder at s.difficulty = the level.
## Called right after start(); runs without it keep the 난도 rules of launch_balance.gd.
func begin_ascension() -> void:
	s.ascension_version = Ascension.VERSION
	# Each gun climbs its own ladder (profile.ascension_open); the shared value only caps old saves.
	s.difficulty = clampi(int(s.difficulty), 0, Ascension.open_level(profile, str(s.gun)))
	if int(s.difficulty) > 0: s.message = Ascension.objective(int(s.difficulty), int(s.seed))
	s.credits = maxi(0, int(s.credits) + Ascension.start_credits(ascension_level()))

func ascension_level() -> int:
	return int(s.get("difficulty", 0)) if Ascension.enabled(s) else 0

## Prices under 승천 (3 prices, 8 gate fee, 14 paid workshop). The base price off the ladder.
func charge(base: int) -> int:
	return Ascension.price(base, ascension_level()) if Ascension.enabled(s) else base

func gate_charge(base: int) -> int:
	return Ascension.gate_price(base, ascension_level()) if Ascension.enabled(s) else base

## 파츠 값 75% (탄환 v3 12): a part offer is sold at the sale price and keeps its stocked price as
## `list_price`, which a save checks (`_list_prices`). Called after every stocking (live_campaign.gd).
func _part_sale() -> void:
	if model == null or not Ammo.AmmoV3.part_sale(model.s): return
	for offer in s.get("offers", []):
		if str(offer.get("type", "")) != "part" or offer.get("upgrade", false) or offer.get("sold", false) or offer.has("list_price"): continue
		offer.list_price = int(offer.price)
		offer.price = Ammo.AmmoV3.sale_price(int(offer.price))

## A saved sale price must be the sale of its list price, on a version-12 run; the state then carries
## the list price through the stock checks.
static func _list_prices(state: Dictionary, combat: Dictionary) -> bool:
	if not state.get("offers", []) is Array: return true
	for offer in state.offers:
		if not offer is Dictionary or not offer.has("list_price"): continue
		if not Ammo.AmmoV3.part_sale(combat) or not _whole(offer.list_price, 1, 999) or not _whole(offer.get("price", -1), 0, 999): return false
		if int(offer.price) != Ammo.AmmoV3.sale_price(int(offer.list_price)): return false
		offer.price = int(offer.list_price)
	return true

## Offers carry the price paid (승천 3 applied once when stocked).
func _charge_offers() -> void:
	if not Ascension.enabled(s): return
	for offer in s.offers: offer.price = charge(int(offer.price))

## The stocked price of a base price for a saved campaign state (validation).
static func _stock_price(state: Dictionary, base: int) -> int:
	return Ascension.price(base, int(state.get("difficulty", 0))) if Ascension.enabled(state) else base

func workshop_charge() -> int:
	return Ascension.workshop_price(ascension_level()) if Ascension.enabled(s) else 0

func settle(won: bool) -> void:
	if s.settled: return
	s.settled = true
	var earned := int(s.clears) * 2 + (20 if won else 0)
	profile.cores += earned
	profile.runs += 1
	if won:
		profile.wins += 1
		var outfit := Equipment.next_outfit(profile)
		if not outfit.is_empty(): _grant_equipment(outfit)
		if not Ascension.enabled(s) and int(s.difficulty) == int(profile.ascension): profile.ascension = mini(10, int(profile.ascension) + 1)
	if Ascension.enabled(s):
		s.ascension_result = Ascension.record(profile, str(s.gun), int(s.difficulty), won, region_number()-1, int(s.floor), Content.World.order(int(s.get("map_version",1))).size())
	s.message = "전술 데이터 +%d · 기록은 다음 원정에 남습니다." % earned
	_log("settle", {"won": won, "cores": earned})

func _hit_open_overseer() -> bool:
	var history: Array = model.s.history
	for i in range(history.size() - 1, -1, -1):
		var event: Dictionary = history[i]
		if event.action == "encounter": break
		if event.action != "fire": continue
		if event.get("detail", {}).get("results", []).any(func(shot): return shot.get("overseer_open_hit", false)):
			return true
	return false

func _grant_equipment(id: String) -> void:
	if not Equipment.grant(profile, id): return
	if not s.has("equipment_awards"): s.equipment_awards = []
	s.equipment_awards.append(id)

func unlock(id: String) -> bool:
	if not Content.LOADOUTS.has(id) or profile.unlocks.has(id) or int(profile.cores) < 30: return false
	profile.cores -= 30
	profile.unlocks.append(id)
	return true

func absolute_floor() -> int:
	var count := int(s.floor)
	for region in Content.World.order(int(s.get("map_version",1))):
		if int(region) == int(s.region): break
		count += int(region_info(region).floors)
	return count

func _log(action: String, detail: Dictionary) -> void:
	s.log.append({"action": action, "region": s.region, "floor": s.floor, "detail": detail})

func normalize_for_save() -> void:
	# Outside combat, the next room owns the deck anew. Reconcile its zones after
	# rewards/services so every serialized nested combat state conserves ownership.
	# Exhaustion is validated against empty usable zones. Preserve that terminal
	# snapshot instead of repopulating ammunition while saving the defeat.
	var preserve_loss: bool = s.phase == "lost" and (model.s.get("loss_reason", "") == "ammo" or Model.Reserve.emergency_enabled(model.s))
	if s.phase != "combat" and not preserve_loss:
		if Model.Reserve.emergency_enabled(model.s): model.s.emergency_uses = 0
		_sync_equipped_parts()
		model.s.capacity_bonus = s.slots
		model.s.hand = model.s.deck.slice(0, Ammo.hand_capacity(model.s))
		model.s.draw = model.s.deck.slice(Ammo.hand_capacity(model.s))
		model.s.discard = []
		model.s.magazine = []
		# 특수탄 손패 장전: the next fight rebuilds the special pile from the deck (special_hand.gd begin).
		Model.SpecialHand.clear_zones(model.s)
		if Model.MagazineBuild.enabled(model.s): model.s.magazine_loaded = []
		model.s.plan = []
		model.s.plan_load_order = []
		model.s.prepared = []
		if Model.AmmoRevision.enabled(model.s): model.s.held_front = []
		model.s.field_compression = {}
		model.s.field_compression_left = 0
		model.s.buff = {}
		# A newly equipped distance-control part changes this per-magazine limit.
		# Rebuild all encounter-scoped budgets together before serializing.
		model.s.push_left = Ammo.push_budget(model.s)
		model.s.supply = model.supply_capacity()
func save(path: String = SAVE) -> Error:
	normalize_for_save()
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_string("{\"campaign\":" + JSON.stringify(s) + ",\"combat\":" + model.serialized_state() + ",\"profile\":" + JSON.stringify(profile) + "}")
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path)

func restore(path: String = SAVE) -> bool:
	if not FileAccess.file_exists(path): return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary: return false
	return restore_state(json.data)

func restore_state(data: Dictionary) -> bool:
	if data.get("campaign") is Dictionary and not _whole(data.campaign.get("ammo_growth_version", 0), 0, Ammo.Growth.VERSION): return false
	if not data.get("campaign") is Dictionary or not data.get("combat") is Dictionary or not data.get("profile") is Dictionary: return false
	var state: Dictionary = data.campaign
	state = state.duplicate(true)
	# 파츠 값 75% (탄환 v3 12): the stock checks below read the stocked price; the sale is put back after.
	if not _list_prices(state, data.combat): return false
	Ammo.Merge.campaign(state)
	if not Economy.valid(state):return false
	if not Ammo.valid_bag_state(state): return false
	if state.has("outfit") and (not state.outfit is String or not Ammo.OUTFITS.has(state.outfit)): return false
	var legacy_v1: bool = int(state.get("version", -1)) == 1
	if legacy_v1:
		state.compressor_charges = 1
		state.shop_compressor_bought = false
	if int(state.get("version", -1)) in [1, 2]:
		state.shop_seen_parts = []
	if int(state.get("version", -1)) in [1, 2, 3]:
		var legacy_part := str(data.combat.get("part", "none"))
		state.equipped_parts = [legacy_part] if state.get("parts", []).has(legacy_part) else []
		state.version = 4
	if not state.has("shop_refined"): state.shop_refined = false
	if not state.has("shop_tuned"): state.shop_tuned = false
	if not _whole(state.get("gate_version",0),0,Gates.VERSION): return false
	if int(state.get("gate_version",0))==Gates.VERSION and not state.get("boss_loot_paid") is bool: return false
	if state.has("build_version") and not _whole(state.build_version,1,1): return false
	if not _whole(state.get("combat_revision",0),0,Ammo.COMBAT_REVISION): return false
	if not _whole(state.get("sustained_version",0),0,Ammo.Sustained.VERSION): return false
	if not _whole(state.get("growth_version",0),0,Model.Engines.Growth.VERSION): return false
	if not _whole(state.get("balance_version",0),0,Model.Balance.VERSION): return false
	if not _whole(state.get("enemy_pattern_version",0),0,Model.Patterns.VERSION): return false
	if not _whole(state.get("boss_skills_version",0),0,Model.BossSkills.VERSION): return false
	if Model.Patterns.enabled(state) and (int(state.get("map_version",0))<4 or int(state.get("magazine_campaign_version",0))!=1): return false
	if not _whole(state.get("magazine_campaign_version",0),0,1): return false
	if not _whole(state.get("fire_control_version",0),0,Model.FireHeatTrial.CAMPAIGN_VERSION): return false
	if not _whole(state.get("focus_build_version",0),0,Model.FocusBuild.VERSION): return false
	if Model.FocusBuild.enabled(state) and int(state.get("fire_control_version",0)) != Model.FireHeatTrial.CAMPAIGN_VERSION: return false
	if int(state.get("fire_control_version",0))>0 and int(state.get("magazine_campaign_version",0))!=1:return false
	if not _whole(state.get("magazine_build_version",0),0,Model.MagazineBuild.VERSION): return false
	if int(state.get("magazine_build_version",0))>0 and int(state.get("magazine_campaign_version",0))!=1: return false
	if not _whole(state.get("inventory_version",0),0,Model.Reserve.INVENTORY_VERSION): return false
	if not _whole(state.get("emergency_version",0),0,Model.Reserve.EMERGENCY_VERSION): return false
	if not state.has("discovery_version"): state.discovery_version = 0
	if not _whole(state.discovery_version, 0, Content.Discovery.VERSION): return false
	if not state.has("opening_reward_step"):
		if int(state.discovery_version) >= 3: return false
		state.opening_reward_step = 2
	if not _whole(state.opening_reward_step,0,2): return false
	if int(state.discovery_version) >= 3 and int(state.opening_reward_step) == 1 and (state.get("phase","") != "reward" or int(state.get("clears",0)) != 1 or state.get("resolved",true)): return false
	if not state.has("roster_version"): state.roster_version = 1
	if not _whole(state.roster_version, 1, Content.Residential.VERSION): return false
	if not state.has("map_version"): state.map_version = 1
	if not _whole(state.map_version, 1, Content.RouteMap.VERSION): return false
	if not state.has("place_version"): state.place_version = 0
	if not _whole(state.place_version, 0, 1) or (int(state.map_version) >= 3) != (int(state.place_version) == 1): return false
	if not state.has("encounter"): state.encounter = {}
	if not state.has("supply_offers"): state.supply_offers = []
	if not state.encounter is Dictionary or not state.supply_offers is Array: return false
	# Older wins without story state can revisit homecoming without restoring supply again.
	if not state.has("departure_step"): state.departure_step = 3
	if not state.has("restoration_done"): state.restoration_done = state.get("phase", "") == "won"
	if not _whole(state.departure_step, 0, 3) or not state.restoration_done is bool: return false
	if state.restoration_done and state.get("phase", "") != "won": return false
	if not state.has("shop_seen_ammo"): state.shop_seen_ammo = []
	if not state.shop_seen_ammo is Array: return false
	var ammo_seen: Array = []
	for id in state.shop_seen_ammo:
		if not id is String or not Ammo.AMMO.has(id) or Ammo.is_temporary(id) or id == "basic" or ammo_seen.has(id): return false
		ammo_seen.append(id)
	var progress: Dictionary = data.profile
	for key in ["version", "seed", "gun", "difficulty", "loadout", "region", "floor", "node", "phase", "credits", "pressure", "slots", "parts", "equipped_parts", "shop_seen_parts", "visited", "clears", "compressor_charges", "shop_revision", "shop_part_bought", "shop_compressor_bought", "offers", "resolved", "settled", "log", "message"]:
		if not state.has(key): return false
	if not _whole(state.version, 4, 4) or not state.seed is String or not state.seed.is_valid_int() or str(int(state.seed)) != state.seed: return false
	if not Ammo.GUNS.has(state.gun) or not Content.LOADOUTS.has(state.loadout): return false
	for key in ["region", "floor", "node", "difficulty", "credits", "pressure", "slots", "clears", "shop_revision"]:
		if not _whole(state[key], 0, 1000000): return false
	if not Content.World.order(int(state.map_version)).has(int(state.region)) or state.floor > int(Content.info(int(state.region), int(state.map_version)).floors) or state.difficulty > (Ascension.LIMIT if Ascension.enabled(state) else 10) or not int(state.pressure) in [0, 2] or state.slots > 2: return false
	if not _whole(state.compressor_charges, 0, MAX_COMPRESSOR_CHARGES): return false
	if not Ascension.valid(state): return false
	if not FieldTools.valid(state): return false
	if state.has("workshop_works") and (int(state.get("map_version", 1)) < 5 or state.phase != "supply" or not _whole(state.workshop_works, 1, WORKSHOP_WORKS) or not state.get("resolved", false)): return false
	if not state.phase in ["map", "combat", "reward", "gate", "shop", "supply", "event", "bypass", "won", "lost"]: return false
	for key in ["resolved", "settled", "shop_part_bought", "shop_compressor_bought", "shop_refined", "shop_tuned"]:
		if not state[key] is bool: return false
	for key in ["parts", "equipped_parts", "shop_seen_parts", "visited", "offers", "log"]:
		if not state[key] is Array: return false
	if not state.message is String: return false
	var unique := []
	for id in state.parts:
		if id == "none" or not Ammo.PARTS.has(id) or unique.has(id) or not Ammo.accepts_part(str(state.gun), str(id)): return false
		unique.append(id)
	if not Ammo.valid_part_set(str(state.gun), state.equipped_parts, data.get("combat", {})): return false
	for id in state.equipped_parts:
		if not state.parts.has(id): return false
	unique = []
	for id in state.shop_seen_parts:
		if id == "none" or not Ammo.PARTS.has(id) or unique.has(id) or not Ammo.accepts_part(str(state.gun), str(id)): return false
		unique.append(id)
	for offer_index in range(state.offers.size()):
		var offer: Variant=state.offers[offer_index]
		if not offer is Dictionary: return false
		for key in ["id", "type", "price", "sold"]:
			if not offer.has(key): return false
		if not offer.sold is bool or not _whole(offer.price, 1, 100): return false
		if offer.type == "ammo":
			if not _valid_saved_ammo_offer(state, offer): return false
		elif offer.type != "part" or not _valid_saved_part_offer(state, offer, offer_index): return false
	for key in defaults():
		if not progress.has(key): return false
	for key in ["cores", "runs", "wins", "ascension", "best_region"]:
		if not _whole(progress[key], 0, 1000000): return false
	if not Ascension.valid_profile(progress, Ammo.GUNS): return false
	if not Equipment.valid(progress, state): return false
	if progress.ascension > Ascension.LIMIT or progress.best_region > 5 or progress.wins > progress.runs or not progress.lore is Array or not progress.unlocks is Array: return false
	unique = []
	for id in progress.lore:
		if not _whole(id, 1, Lore.record_count()) or unique.has(id): return false
		unique.append(id)
	unique = []
	for id in progress.unlocks:
		if not Content.LOADOUTS.has(id) or unique.has(id): return false
		unique.append(id)
	if not progress.unlocks.has("balanced") or not progress.unlocks.has(state.loadout) or state.difficulty > progress.ascension: return false
	var combat = Model.new()
	var combat_restored: bool = combat.restore_state(data.combat)
	# Older settled saves refilled the owned deck while retaining stale reservations.
	if not combat_restored and state.phase not in ["combat", "lost"] and Model.AmmoRevision.valid(data.combat) and not data.combat.get("held_front", []).is_empty():
		var reconciled: Dictionary = data.combat.duplicate(true)
		reconciled.held_front = []
		combat_restored = combat.restore_state(reconciled)
	if not combat_restored: return false
	if state.get("ammo_growth_version", 0) != combat.s.get("ammo_growth_version", 0): return false
	if int(state.get("magazine_campaign_version",0))==1 and not Model.MagazineTrial.weapons_enabled(combat.s): return false
	if state.get("magazine_build_version",0) != combat.s.get("magazine_build_version",0): return false
	if state.get("fire_control_version",0) != combat.s.get("fire_control_version",0): return false
	if state.get("focus_build_version",0) != combat.s.get("focus_build_version",0): return false
	if state.get("combat_roles_version",0)!=combat.s.get("combat_roles_version",0):return false
	if state.get("balance_version",0)!=combat.s.get("balance_version",0):return false
	if state.get("enemy_pattern_version",0)!=combat.s.get("enemy_pattern_version",0):return false
	if state.get("boss_skills_version",0)!=combat.s.get("boss_skills_version",0):return false
	if not _whole(state.get("specialist_core_version",0),0,Model.Roles.SPECIALIST_VERSION) or state.get("specialist_core_version",0)!=combat.s.get("specialist_core_version",0):return false
	if Model.Roles.enabled(combat.s) and (int(state.map_version)<4 or combat.s.deck.size()<Model.Roles.minimum(combat.s)):return false
	if state.get("combat_revision",0) != combat.s.get("combat_revision",0): return false
	if state.get("sustained_version",0) != combat.s.get("sustained_version",0): return false
	if state.get("growth_version",0) != combat.s.get("growth_version",0): return false
	if Gates.level(combat.s,"growth") > mini(Model.Engines.Growth.MAX_UPGRADES,Content.World.ordinal(int(state.region),int(state.map_version))): return false
	if state.get("inventory_version",0) != combat.s.get("inventory_version",0): return false
	if state.get("emergency_version",0) != combat.s.get("emergency_version",0): return false
	if int(state.get("gate_version",0))==0 and not combat.s.get("gate_mods",{}).is_empty(): return false
	if int(state.get("gate_version",0))==Gates.VERSION and not combat.s.has("gate_mods"): return false
	if state.get("outfit", "") != combat.s.get("outfit", ""): return false
	for key in ["bag_version", "bag_upgrades"]:
		if state.get(key, 0) != combat.s.get(key, 0): return false
	if legacy_v1 and state.phase == "combat": state.compressor_charges = int(combat.s.field_compression_left)
	if combat.s.gun != state.gun or combat.s.get("capacity_bonus", 0) > state.slots: return false
	var combat_parts: Array = Ammo.equipped_parts(combat.s)
	var campaign_parts: Array = state.equipped_parts.duplicate()
	combat_parts.sort()
	campaign_parts.sort()
	if combat_parts != campaign_parts: return false
	var candidate = get_script().new()
	candidate.s = state
	var current: Dictionary = candidate.node()
	var place_state := state
	if _saved_map_terminal(state):
		if not _valid_saved_terminal(state, combat.s): return false
		place_state = state.duplicate()
		place_state.phase = "map"
	var seen_nodes: Array = []
	var previous: Dictionary = {}
	for id in state.visited:
		if not _whole(id, 101, 51004) or seen_nodes.has(int(id)): return false
		var region := int(id) / 10000
		if Content.World.ordinal(region,int(state.map_version)) < 0 or Content.World.ordinal(region,int(state.map_version)) > Content.World.ordinal(int(state.region),int(state.map_version)): return false
		var found: Dictionary = {}
		for item in Content.nodes(region, int(state.seed), int(state.map_version)):
			if int(item.id) == int(id): found = item
		if found.is_empty(): return false
		if previous.is_empty():
			if found.region != 0 or found.floor != 1: return false
		elif found.region == previous.region:
			if int(found.floor) <= int(previous.floor): return false
			if not previous.next.has(found.id): return false
		elif int(found.region) != Content.World.next(int(previous.region),int(state.map_version)) or found.floor != 1 or previous.kind != "boss": return false
		previous = found
		seen_nodes.append(int(id))
	if state.floor == 0:
		if state.node != 0 or place_state.phase != "map": return false
		if int(state.region) > 0 and (previous.is_empty() or Content.World.next(int(previous.region),int(state.map_version)) != int(state.region) or previous.kind != "boss"): return false
	elif current.is_empty() or current.floor != state.floor: return false
	elif previous.is_empty() or int(previous.id) != int(state.node): return false
	if not _valid_places(place_state, current): return false
	var event_combat: bool = int(state.place_version) == 1 and current.get("kind", "") == "event" and state.encounter.get("stage", "") in ["combat", "cleared"]
	if state.phase in ["combat", "reward", "gate", "won", "lost"] and not current.get("kind", "") in ["combat", "boss"] and not (event_combat and state.phase in ["combat", "reward", "lost"]): return false
	if place_state.phase in ["shop", "supply", "event", "bypass"] and current.get("kind", "") != place_state.phase: return false
	if state.phase == "gate" and (current.kind != "boss" or int(state.region) == 4): return false
	if state.phase == "gate" and state.resolved and int(state.get("gate_version",0)) != Gates.VERSION: return false
	if state.phase == "won" and (int(state.region) != 4 or int(state.floor) != int(Content.info(4, int(state.map_version)).floors)): return false
	if state.phase == "combat" and not combat.s.phase in ["plan", "ready"]: return false
	if state.phase == "combat":
		var compression_bonus := Ammo.field_compression_bonus(combat.s)
		if int(combat.s.field_compression_left) < int(state.compressor_charges) or int(combat.s.field_compression_left) > int(state.compressor_charges) + compression_bonus: return false
	if state.phase in ["reward", "gate", "won"] and not combat.s.phase in ["reward", "won"]: return false
	if state.phase == "lost" and combat.s.phase != "lost": return false
	if (state.phase in ["won", "lost"]) != state.settled: return false
	s = state.duplicate(true)
	for offer in s.offers:
		if offer.has("list_price"): offer.price = Ammo.AmmoV3.sale_price(int(offer.list_price))
	profile = progress.duplicate(true)
	Equipment.migrate_legacy(profile, state)
	model = combat
	return true

func _valid_saved_ammo_offer(state: Dictionary, offer: Dictionary) -> bool:
	if offer.has("intro_discount") or not Ammo.AMMO.has(offer.id) or offer.id == "basic" or Ammo.is_temporary(str(offer.id)): return false
	# Preserve already stocked legacy offers, including the old 12Cr high-output round.
	return int(offer.price) == _stock_price(state, 12) or (Ammo.grade(str(offer.id)) == 1 and int(offer.price) == _stock_price(state, 24))

func _valid_saved_part_offer(state: Dictionary, offer: Dictionary, index: int) -> bool:
	return offer.id != "none" and Ammo.PARTS.has(offer.id) and Economy.valid_price(state, offer, index) and Ammo.accepts_part(str(state.gun), str(offer.id))

func _saved_map_terminal(state: Dictionary) -> bool:
	return state.get("field_shop", false)

func _valid_saved_terminal(state: Dictionary, combat: Dictionary) -> bool:
	if (int(state.region) == 0 and not Ammo.AmmoV3.shop_parts(combat)) or state.offers.is_empty() or state.offers.size() > 2: return false
	var stock: Array = []
	var sold := 0
	for offer in state.offers:
		var grade := Ammo.part_grade(str(offer.id), combat)
		var price := Economy.FIELD_COMMON_PRICE if grade == 0 else 30
		if offer.type != "part" or offer.has("intro_discount") or Ammo.DRIVE_PARTS.has(offer.id) or grade not in [0, 1] or stock.has(offer.id) or int(offer.price) != _stock_price(state, price): return false
		if offer.sold:
			if not state.parts.has(offer.id): return false
			sold += 1
		stock.append(offer.id)
	return sold <= 1

static func _whole(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and value >= minimum and value <= maximum

static func _valid_places(state: Dictionary, current: Dictionary) -> bool:
	if state.supply_offers.size() > 3: return false
	for id in state.supply_offers:
		if not id is String or not Ammo.AMMO.has(id) or Ammo.is_temporary(id): return false
	if state.encounter.is_empty():
		return not (current.get("kind", "") == "event" and int(state.place_version) == 1 and state.phase in ["combat", "reward", "lost"])
	if int(state.place_version) != 1 or current.get("kind", "") != "event": return false
	var event: Dictionary = state.encounter
	if not event.get("choice") is String or not event.get("stage") is String or not event.get("offers") is Array: return false
	if event.offers.size() > 2: return false
	for id in event.offers:
		if not id is String or not Ammo.AMMO.has(id) or Ammo.is_temporary(id): return false
	if event.choice == "skip": return event.stage == "finished" and state.resolved and state.phase in ["event", "map"] and event.offers.is_empty()
	var result := Encounters.outcome(str(current.event), event.choice, int(state.seed), int(state.node))
	if result.is_empty(): return false
	if result.type == "combat":
		if not event.offers.is_empty(): return false
		match str(event.stage):
			"ambush": return state.phase == "event" and not state.resolved
			"combat": return state.phase in ["combat", "lost"] and not state.resolved
			"cleared": return (state.phase == "reward" and not state.resolved) or (state.phase == "map" and state.resolved)
		return false
	if event.stage == "loot": return result.type == "ammo" and not event.offers.is_empty() and state.phase == "event" and not state.resolved
	return event.stage == "finished" and state.resolved and state.phase in ["event", "map"]
