extends SceneTree
## Probe (2026-11-28, 탄환 v3 강약점, docs/direction/ammo-v3-design.md): the same real fights under the
## first v3 numbers (ammo_v3 1) and the 강약점 numbers (ammo_v3 2: 탄두 heat +1, 관통 −1 on bare
## targets, 전격 direct −1 and no penetration). Every magazine is loaded by 자동 배치 and fired by the
## careful policy of hand_balance_probe (cool when the volley would overheat). Bags: the v3 starters,
## and the starters plus one of every v3 card. Prints one row per case.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const ModelScript = preload("res://redesign/model.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
const FIGHTS := ["순찰 구역", "흩어진 약탈단", "사수 매복", "교대 방패 진지", "elite"]
var cools := 0

func fight(gun: String, name: String, version: int, extra: Array):
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, 731042, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	c.model.s.ammo_v3 = version
	for id in extra: c.model.s.deck.append(id)
	while c.departure_pending(): c.advance_departure(false)
	var nodes: Array = c.current_nodes()
	var pool: Array = nodes.filter(func(n): return bool(n.get("elite", false))) if name == "elite" else nodes.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)) and str(n.name) == name)
	if pool.is_empty(): return null
	var target: Dictionary = pool[0]
	var before: Array = nodes.filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	if not c.enter(int(target.id)): return null
	c.model.s.ammo_v3 = version
	return c

func closest(s: Dictionary) -> int:
	var d := 999
	for e in s.enemies:
		if int(e.hp) > 0: d = mini(d, int(e.get("distance", 999)))
	return d

func act(m) -> void:
	var s: Dictionary = m.s
	s.fire_heat_trial.rounds = 99
	if int(s.get("heat", 0)) > 0:
		var probe = ModelScript.new()
		probe.s = ModelScript.simulation_state(s)
		probe.s.fire_heat_trial.rounds = 99
		if probe.fire() and not probe.s.history.back().detail.get("forced_cooling", {}).is_empty() and m.cool_magazine():
			cools += 1
			return
	if not m.fire(): m.reload_magazine()

func play(c) -> Dictionary:
	var m = c.model
	var s: Dictionary = m.s
	var margin := closest(s)
	cools = 0
	for step in range(300):
		if s.phase != "ready": break
		if SpecialHand.pending(s):
			SpecialHand.deal(s, m.capacity()); SpecialHand.auto_place(s); SpecialHand.complete(s)
			continue
		act(m)
		margin = mini(margin, closest(s))
	return {"won": s.phase in ["reward", "won"], "turns": int(s.turns), "shots": int(s.shots), "margin": margin, "cools": cools, "hp": int(s.get("hp", 0))}

func _initialize() -> void:
	for gun in ["single", "amplifier", "burst", "deadbolt"]:
		for fight_name in FIGHTS:
			for bag in ["start", "full"]:
				for version in [1, AmmoV3.VERSION]:
					var c = fight(gun, fight_name, version, [] if bag == "start" else AmmoV3.POOL)
					if c == null: continue
					var r := play(c)
					print("TRADE %s|%s|%s|v%d|%s|%d|%d|%d|%d|%d" % [gun, fight_name, bag, version, "W" if r.won else "L", r.turns, r.shots, r.margin, r.cools, r.hp])
	quit(0)
