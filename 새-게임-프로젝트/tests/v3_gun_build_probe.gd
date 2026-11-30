extends SceneTree
## Probe (2026-11-30, 사용자 "탄환 성장 시 발열을 주는 옵션을 준다면?" → "진행해 줘"): does a 연사 build —
## gate 급탄 기구 (cadence) + 저발열 약실 (efficiency) — reach the late "empty the magazine in one action"
## shot, and how does it compare with spending the same gate picks on 계열 숙련? 리벳 · 해진 작업복 by
## default (QA_GUN), region 1 with the v3 starters, region 3 with the starters plus one of every v3
## card; magazines by 자동 배치, fired at full volleys with the careful cooling of v3_trade_probe.
## Prints BUILD name|picks|region|W/L|turns|fires|rounds|dumps|overheats|cools|margin.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const ModelScript = preload("res://redesign/model.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
const BUILDS := [
	{"name": "base", "picks": 0},
	{"name": "c1", "picks": 1, "mods": {"cadence": 1}},
	{"name": "e1", "picks": 1, "mods": {"efficiency": 1}},
	{"name": "c2", "picks": 2, "mods": {"cadence": 2}},
	{"name": "c1e1", "picks": 2, "mods": {"cadence": 1, "efficiency": 1}},
	{"name": "e2", "picks": 2, "mods": {"efficiency": 2}},
	{"name": "c2e1", "picks": 3, "mods": {"cadence": 2, "efficiency": 1}},
	{"name": "c1e2", "picks": 3, "mods": {"cadence": 1, "efficiency": 2}},
	{"name": "c2e2", "picks": 4, "mods": {"cadence": 2, "efficiency": 2}},
	{"name": "m2", "picks": 2, "mastery": {"pierce": {"branch": "b", "level": 2}}},
	{"name": "m4", "picks": 4, "mastery": {"pierce": {"branch": "b", "level": 3}, "charge": {"branch": "b", "level": 1}}},
]
## QA_SET=fair: 계열 숙련 builds that fit the 3구역 (떼 · 빠른 적) at the same gate picks as the gun
## builds, and mixes, so the gate's two sides are compared on equal footing (2026-11-30).
const FAIR_BUILDS := [
	{"name": "base", "picks": 0},
	{"name": "c1e1", "picks": 2, "mods": {"cadence": 1, "efficiency": 1}},
	{"name": "c2", "picks": 2, "mods": {"cadence": 2}},
	{"name": "chg_a2", "picks": 2, "mastery": {"charge": {"branch": "a", "level": 2}}},
	{"name": "chg_b2", "picks": 2, "mastery": {"charge": {"branch": "b", "level": 2}}},
	{"name": "arc_a2", "picks": 2, "mastery": {"arc": {"branch": "a", "level": 2}}},
	{"name": "arc_b2", "picks": 2, "mastery": {"arc": {"branch": "b", "level": 2}}},
	{"name": "prc_a2", "picks": 2, "mastery": {"pierce": {"branch": "a", "level": 2}}},
	{"name": "c2e1", "picks": 3, "mods": {"cadence": 2, "efficiency": 1}},
	{"name": "c2e2", "picks": 4, "mods": {"cadence": 2, "efficiency": 2}},
	{"name": "chg_a3arc_a1", "picks": 4, "mastery": {"charge": {"branch": "a", "level": 3}, "arc": {"branch": "a", "level": 1}}},
	{"name": "chg_b3prc_a1", "picks": 4, "mastery": {"charge": {"branch": "b", "level": 3}, "pierce": {"branch": "a", "level": 1}}},
	{"name": "c2chg_a2", "picks": 4, "mods": {"cadence": 2}, "mastery": {"charge": {"branch": "a", "level": 2}}},
	{"name": "c1e1chg_a2", "picks": 4, "mods": {"cadence": 1, "efficiency": 1}, "mastery": {"charge": {"branch": "a", "level": 2}}},
]
## QA_SET=double: the doubled volley (magazine_trial.gd volley_trial "plain": 4 → 6 → 8, heat as it is)
## with 저발열 약실 picks, to see whether the late shot empties the magazine.
const DOUBLE_BUILDS := [
	{"name": "D0", "picks": 0, "trial": "plain"},
	{"name": "D1", "picks": 1, "trial": "plain", "mods": {"cadence": 1}},
	{"name": "D2", "picks": 2, "trial": "plain", "mods": {"cadence": 2}},
	{"name": "D0e1", "picks": 1, "trial": "plain", "mods": {"efficiency": 1}},
	{"name": "D1e1", "picks": 2, "trial": "plain", "mods": {"cadence": 1, "efficiency": 1}},
	{"name": "D2e1", "picks": 3, "trial": "plain", "mods": {"cadence": 2, "efficiency": 1}},
	{"name": "D1e2", "picks": 3, "trial": "plain", "mods": {"cadence": 1, "efficiency": 2}},
	{"name": "D2e2", "picks": 4, "trial": "plain", "mods": {"cadence": 2, "efficiency": 2}},
]
var cools := 0
var fires := 0
var overheats := 0
var dumps := 0

func fights_of(c) -> Array:
	var nodes: Array = c.current_nodes()
	var plain: Array = nodes.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)))
	var elites: Array = nodes.filter(func(n): return bool(n.get("elite", false)))
	return plain.slice(0, 4) + elites.slice(0, 1)

func fight(gun: String, region: int, index: int, draw: String, run_seed: int, build: Dictionary):
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return draw
	c.start(gun, run_seed, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	if region > 0:
		for id in AmmoV3.POOL: c.model.s.deck.append(id)
		# QA_BAG=skew: two more 증폭 and 전격 — the families a run masters are the ones it holds most.
		if OS.get_environment("QA_BAG") == "skew":
			for id in ["charge", "charge", "arc", "arc"]: c.model.s.deck.append(id)
	while c.departure_pending(): c.advance_departure(false)
	c.s.region = region
	var pool := fights_of(c)
	if index >= pool.size(): return null
	var target: Dictionary = pool[index]
	var nodes: Array = c.current_nodes()
	var before: Array = nodes.filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	if not c.enter(int(target.id)): return null
	for id in build.get("mods", {}): c.model.s.gate_mods[id] = int(build.mods[id])
	if build.has("mastery"): c.model.s.v3_mastery = build.mastery.duplicate(true)
	if build.has("trial"): c.model.s.volley_trial = str(build.trial)
	return c

func closest(s: Dictionary) -> int:
	var d := 999
	for e in s.enemies:
		if int(e.hp) > 0: d = mini(d, int(e.get("distance", 999)))
	return d

func act(m) -> void:
	var s: Dictionary = m.s
	s.fire_heat_trial.rounds = 64
	if int(s.get("heat", 0)) > 0:
		var probe = ModelScript.new()
		probe.s = ModelScript.simulation_state(s)
		probe.s.fire_heat_trial.rounds = 64
		if probe.fire() and not probe.s.history.back().detail.get("forced_cooling", {}).is_empty() and m.cool_magazine():
			cools += 1
			return
	var loaded: int = s.magazine.size()
	if m.fire():
		fires += 1
		var detail: Dictionary = s.history.back().detail
		if bool(detail.get("overheated", false)): overheats += 1
		if loaded >= 4 and detail.get("results", []).size() >= loaded: dumps += 1
	else: m.reload_magazine()

func play(c) -> Dictionary:
	var m = c.model
	var s: Dictionary = m.s
	var margin := closest(s)
	cools = 0; fires = 0; overheats = 0; dumps = 0
	var shots_before := int(s.get("shots", 0))
	for step in range(300):
		if s.phase != "ready": break
		if SpecialHand.pending(s):
			SpecialHand.deal(s, m.capacity()); SpecialHand.auto_place(s); SpecialHand.complete(s)
			continue
		act(m)
		margin = mini(margin, closest(s))
	return {"won": s.phase in ["reward", "won"], "turns": int(s.turns), "rounds": int(s.shots) - shots_before, "margin": margin}

func _initialize() -> void:
	var gun := OS.get_environment("QA_GUN") if not OS.get_environment("QA_GUN").is_empty() else "single"
	var builds: Array = DOUBLE_BUILDS if OS.get_environment("QA_SET") == "double" else FAIR_BUILDS if OS.get_environment("QA_SET") == "fair" else BUILDS
	var regions: Array = [0, 2] if OS.get_environment("QA_REGIONS").is_empty() else Array(OS.get_environment("QA_REGIONS").split(",")).map(func(r): return int(r))
	for build in builds:
		for region in regions:
			for index in range(5):
				for run_seed in [731042, 17]:
					for draw in ["731043", "5501"]:
						var c = fight(gun, region, index, draw, run_seed, build)
						if c == null: continue
						var r := play(c)
						print("BUILD %s|%d|%d|%s|%d|%d|%d|%d|%d|%d|%d" % [build.name, int(build.picks), region + 1, "W" if r.won else "L", r.turns, fires, r.rounds, dumps, overheats, cools, r.margin])
	quit(0)
