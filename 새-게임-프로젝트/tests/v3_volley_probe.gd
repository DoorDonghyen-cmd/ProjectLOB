extends SceneTree
## Probe (2026-11-29, 발수 2배 비교, 사용자 "세 가지 비교 측정 진행해 줘"): the same real fights for
## 리벳 · 해진 작업복 under three volley rules × 급탄 0 / 1 / 2:
##   now    — today: 2 → 3 → 4, heat as it is
##   heat   — doubled: 4 → 6 → 8, heat limit +3 per round beyond today's volley
##   volley — doubled: 4 → 6 → 8, heat per shot (first round its own heat, every next round 1)
## Region 1 with the v3 starters, region 3 with the starters plus one of every v3 card. Magazines by
## 자동 배치, fired by the careful policy of v3_trade_probe. QA_GUN picks another gun.
## Prints VOLLEY mode|level|region|W/L|turns|fire actions|rounds|overheats|cools|margin|pulse|heat limit.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const ModelScript = preload("res://redesign/model.gd")
const MagazineTrial = preload("res://redesign/magazine_trial.gd")
const Content = preload("res://redesign/content.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
var cools := 0
var fires := 0
var overheats := 0

func fights_of(c) -> Array:
	var nodes: Array = c.current_nodes()
	var plain: Array = nodes.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)))
	var elites: Array = nodes.filter(func(n): return bool(n.get("elite", false)))
	return plain.slice(0, 4) + elites.slice(0, 1)

func fight(gun: String, region: int, index: int, draw: String, run_seed: int, mode: String, level: int):
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return draw
	c.start(gun, run_seed, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	if region > 0:
		for id in AmmoV3.POOL: c.model.s.deck.append(id)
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
	if mode != "now": c.model.s.volley_trial = mode
	c.model.s.gate_mods["cadence"] = level
	if level == 0: c.model.s.gate_mods.erase("cadence")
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
	if m.fire():
		fires += 1
		if bool(s.history.back().detail.get("overheated", false)): overheats += 1
	else: m.reload_magazine()

func play(c) -> Dictionary:
	var m = c.model
	var s: Dictionary = m.s
	var margin := closest(s)
	cools = 0; fires = 0; overheats = 0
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
	for mode in ["now", "heat", "volley"]:
		for level in [0, 1, 2]:
			for region in [0, 2]:
				for index in range(5):
					for run_seed in [731042, 17]:
						for draw in ["731043", "5501"]:
							var c = fight(gun, region, index, draw, run_seed, mode, level)
							if c == null: continue
							var pulse := MagazineTrial.pulse(c.model.s)
							var limit := Content.heat_limit(c.model.s)
							var r := play(c)
							print("VOLLEY %s|%d|%d|%s|%d|%d|%d|%d|%d|%d|%d|%d" % [mode, level, region + 1, "W" if r.won else "L", r.turns, fires, r.rounds, overheats, cools, r.margin, pulse, limit])
	quit(0)
