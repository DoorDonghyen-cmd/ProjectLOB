extends SceneTree
## Probe (2026-11-29, 복장별 탄창, ammo_v3 8): the same real fights per outfit — its magazine fixed for
## the run — and gun. Region 1 fights with the v3 starters; region 3 (index 2, three specials a
## magazine) fights with the starters plus one of every v3 card. Every magazine is loaded by 자동 배치
## and fired by the careful policy of v3_trade_probe (cool when the volley would overheat).
## Prints one row per fight: OUTFIT outfit|gun|region|fight|W/L|turns|shots|margin|reloads|cools|slots.
## QA_OUTFITS / QA_MAGAZINE (outfit=delta,…) override the table to try other sizes.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const ModelScript = preload("res://redesign/model.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
var cools := 0

func fights_of(c) -> Array:
	var nodes: Array = c.current_nodes()
	var plain: Array = nodes.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)))
	var elites: Array = nodes.filter(func(n): return bool(n.get("elite", false)))
	return plain.slice(0, 4) + elites.slice(0, 1)

func fight(gun: String, outfit: String, region: int, index: int, draw: String, run_seed: int = 731042):
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return draw
	c.start(gun, run_seed, 0, "balanced", Map.RouteMap.VERSION, outfit, true)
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
	return [c, str(target.name)]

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
	if not m.fire(): m.reload_magazine()

func play(c) -> Dictionary:
	var m = c.model
	var s: Dictionary = m.s
	var margin := closest(s)
	cools = 0
	var slots: int = m.capacity()
	for step in range(300):
		if s.phase != "ready": break
		if SpecialHand.pending(s):
			SpecialHand.deal(s, m.capacity()); SpecialHand.auto_place(s); SpecialHand.complete(s)
			continue
		act(m)
		margin = mini(margin, closest(s))
	return {"won": s.phase in ["reward", "won"], "turns": int(s.turns), "shots": int(s.shots), "margin": margin, "cools": cools, "reloads": int(s.get("reloads", 0)), "slots": slots}

func _initialize() -> void:
	var outfits := PackedStringArray(AmmoV3.OUTFIT_MAGAZINE.keys())
	if not OS.get_environment("QA_OUTFITS").is_empty(): outfits = OS.get_environment("QA_OUTFITS").split(",")
	var guns := PackedStringArray(["single", "burst", "amplifier", "deadbolt"])
	if not OS.get_environment("QA_GUNS").is_empty(): guns = OS.get_environment("QA_GUNS").split(",")
	for gun in guns:
		for outfit in outfits:
			for region in ([0, 2] if OS.get_environment("QA_REGIONS").is_empty() else Array(OS.get_environment("QA_REGIONS").split(",")).map(func(r): return int(r))):
				for index in range(5):
					for run_seed in ([731042] if OS.get_environment("QA_SEEDS").is_empty() else Array(OS.get_environment("QA_SEEDS").split(",")).map(func(v): return int(v))):
						for draw in ["731043", "5501"]:
							var made = fight(gun, outfit, region, index, draw, run_seed)
							if made == null: continue
							var r := play(made[0])
							print("OUTFIT %s|%s|%d|%s|%s|%d|%d|%d|%d|%d|%d" % [outfit, gun, region + 1, made[1], "W" if r.won else "L", r.turns, r.shots, r.margin, r.reloads, r.cools, r.slots])
	quit(0)
