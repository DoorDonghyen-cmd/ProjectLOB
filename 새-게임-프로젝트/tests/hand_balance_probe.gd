extends SceneTree
## Probe (2026-11-27, 손패 빌드 v2, docs/direction/hand-build-v2.md): the same real fights under the
## first hand-loading rules (v1) and v2, every magazine loaded by 자동 배치, then the careful policy
## (cool when the full volley would overheat, else fire it, swap when empty). Bags: the starting bag
## and one with ten more specials; part sets: none and three that v2 redesigned; v2 also at the 2구역
## and 4구역 insert counts. Prints one row per case: won, enemy turns, shots, closest distance.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const ModelScript = preload("res://redesign/model.gd")
const FIGHTS := ["순찰 구역", "사수 매복", "교대 방패 진지", "elite"]
const LATER := ["pierce_p1", "bore_starter", "arc_starter", "charge", "cool", "shatter", "chase", "sequence", "disrupt", "push"]
const PART_SETS := {"none": [], "link": ["support_link", "magazine_tail"], "position": ["third_striker", "opening"], "stack": ["triad", "lens", "compression_sink"]}

func fight(gun: String, name: String, version: int, extra: Array, parts: Array, region: int):
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, 731042, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	c.model.s.special_hand_version = version
	for id in extra: c.model.s.deck.append(id)
	# QA_GROW=1 (2026-11-28, 확장 = 성장): every special in the bag at its first growth.
	if OS.get_environment("QA_GROW") == "1":
		var Content = load("res://redesign/content.gd")
		var grown: Array = []
		for id in c.model.s.deck:
			var next: String = Content.Growth.next_id(str(id), Content.AMMO) if not SpecialHand.is_basic(str(id)) else ""
			grown.append(next if not next.is_empty() else str(id))
		c.model.s.deck = grown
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
	var s: Dictionary = c.model.s
	s.equipped_parts = parts.duplicate()
	s.hand_region = region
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
		if probe.fire() and not probe.s.history.back().detail.get("forced_cooling", {}).is_empty() and m.cool_magazine(): return
	if not m.fire(): m.reload_magazine()

func play(c) -> Dictionary:
	var m = c.model
	var s: Dictionary = m.s
	var margin := closest(s)
	var specials := 0
	var magazines := 0
	for step in range(300):
		if s.phase != "ready": break
		if SpecialHand.pending(s):
			SpecialHand.deal(s, m.capacity())
			# QA_V1_SPACED=1: v1 runs placed by the v2 placement (spaced cards, position slots) — what a
			# player who reads the neighbour effects does — so v1 and v2 compare on the same placing.
			if OS.get_environment("QA_V1_SPACED") == "1" and not SpecialHand.v2(s): SpecialHand._auto_place_v2(s)
			else: SpecialHand.auto_place(s)
			SpecialHand.complete(s)
			specials += s.magazine.filter(func(id): return not SpecialHand.is_basic(str(id))).size()
			magazines += 1
			continue
		act(m)
		margin = mini(margin, closest(s))
	return {"won": s.phase in ["reward", "won"], "turns": int(s.turns), "shots": int(s.shots), "margin": margin, "density": float(specials) / maxf(1.0, magazines)}

func _initialize() -> void:
	# QA_NEIGHBOR=precise_power: v2 with 연타탄's v1 neighbour (뒤 1발 +2) instead of 뒤 1발 연타탄.
	if OS.get_environment("QA_NEIGHBOR") == "precise_power": SpecialHand.neighbor_override = {"precise": [{"side": 1, "power": 2}]}
	var cases := [[1, 0], [2, 0], [2, 2]] if OS.get_environment("QA_CASES") != "r0" else [[2, 0]]
	for gun in ["single", "amplifier", "burst"]:
		for fight_name in FIGHTS:
			for bag in ["start", "later"]:
				for set_name in PART_SETS:
					for case in cases:
						var c = fight(gun, fight_name, int(case[0]), [] if bag == "start" else LATER, PART_SETS[set_name], int(case[1]))
						if c == null: continue
						var r := play(c)
						print("BAL %s|%s|%s|%s|v%d|r%d|%s|%d|%d|%d|%.2f" % [gun, fight_name, bag, set_name, int(case[0]), int(case[1]), "W" if r.won else "L", r.turns, r.shots, r.margin, r.density])
	quit(0)
