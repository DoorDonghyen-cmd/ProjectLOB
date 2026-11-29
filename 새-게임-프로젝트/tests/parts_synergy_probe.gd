extends SceneTree
## Probe (2026-11-27, 사용자: "현재 바뀐 구성과 파츠 효과 시너지들이 좋냐"). One real first fight (리벳,
## 순찰 구역), enemies made very sturdy so nothing dies: for each part (or none) and each pair of hand
## cards, every legal placement of the 2 cards into the first magazine, then the whole magazine fired
## (heat cleared before each volley so heat parts are not measured). Damage = enemy HP lost.
## Prints: R part a b auto best worst best_plan — aggregated by a script into the review.
## SHARD / SHARDS env split the parts list across processes.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const Content = preload("res://redesign/content.gd")
const ModelScript = preload("res://redesign/model.gd")
const CARDS := ["pierce", "precise", "bore", "arc", "charge", "push", "cool", "disrupt", "shatter", "chase", "bypass", "sequence", "detonate", "spread"]
const PARTS := ["none", "support_link", "magazine_tail", "lens", "coil", "capacitor", "rammer", "breaker", "executioner", "sequencer", "duplex", "compression_sink", "chain_sink", "ordinary_chain", "third_striker", "opening", "igniter", "afterburner", "supply", "overbore", "tally", "momentum", "tag_low_mult", "triad", "volley_drive", "siege_drive", "resonator", "inferno", "arc_splitter"]

var base: Dictionary = {}
var basics: Array = []

func fight():
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start("single", 731042, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(false)
	var nodes: Array = c.current_nodes()
	var pool: Array = nodes.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)) and str(n.name) == "순찰 구역")
	if pool.is_empty(): pool = nodes.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)))
	var target: Dictionary = pool[0]
	var before: Array = nodes.filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	return c if c.enter(int(target.id)) else null

func setup(part: String, a: String, b: String):
	var m = ModelScript.new()
	m.s = base.duplicate(true)
	var s: Dictionary = m.s
	s.equipped_parts = [] if part == "none" else [part]
	var cap: int = m.capacity()
	var mag: Array = basics.slice(0, cap)
	s.magazine = mag
	s.special_draw = []; s.special_discard = []; s.special_hand = [a, b]
	var plan: Array = []; plan.resize(cap); plan.fill("")
	s.load_slots = plan; s.hand_dealt_for = int(s.reloads); s.hand_offered_for = -1
	return m

func run(m) -> int:
	var s: Dictionary = m.s
	SpecialHand.complete(s)
	var hp_before := 0
	for e in s.enemies: hp_before += int(e.hp)
	for step in range(12):
		if s.phase != "ready" or s.magazine.is_empty(): break
		s.heat = 0
		s.fire_heat_trial.rounds = 99
		if not m.fire(): break
	var hp_after := 0
	for e in s.enemies: hp_after += maxi(0, int(e.hp))
	return hp_before - hp_after

func _initialize() -> void:
	var c = fight()
	if c == null: print("NOFIGHT"); quit(1); return
	var s: Dictionary = c.model.s
	for e in s.enemies:
		e.hp = 99999
		for k in ["max_hp", "hp_max", "max"]:
			if e.has(k): e[k] = 99999
	s.hp = 9999
	for k in ["max_hp", "hp_max"]:
		if s.has(k): s[k] = 9999
	# A long run of the bag's basic rounds to fill any capacity.
	for id in s.magazine + s.draw + s.discard:
		if SpecialHand.is_basic(str(id)): basics.append(str(id))
	while basics.size() < 12: basics.append("basic")
	base = s.duplicate(true)
	print("BASE equipped=%s cap=%d basics=%s" % [str(Content.equipped_parts(s)), c.model.capacity(), str(basics.slice(0, 8))])
	var shard := int(OS.get_environment("SHARD")) if OS.get_environment("SHARD") != "" else 0
	var shards := int(OS.get_environment("SHARDS")) if OS.get_environment("SHARDS") != "" else 1
	for pi in range(PARTS.size()):
		if pi % shards != shard: continue
		var part: String = PARTS[pi]
		for ai in range(CARDS.size()):
			for bi in range(ai + 1, CARDS.size()):
				var a: String = CARDS[ai]; var b: String = CARDS[bi]
				var am = setup(part, a, b)
				SpecialHand.auto_place(am.s)
				var auto := run(am)
				var best := -1; var worst := 1 << 30; var best_plan := ""
				var cap: int = setup(part, a, b).capacity()
				for order in [[0, 1]]:
					for i in range(cap):
						for j in range(cap):
							if i == j: continue
							var m = setup(part, a, b)
							var first: String = [a, b][order[0]]
							var second: String = [a, b][order[1]]
							m.s.special_hand = [first, second]
							if not SpecialHand.place(m.s, 0, i): continue
							if not SpecialHand.place(m.s, 0, j): continue
							var d := run(m)
							if d > best: best = d; best_plan = "%s@%d,%s@%d" % [first, i + 1, second, j + 1]
							worst = mini(worst, d)
				print("R %s %s %s %d %d %d %s" % [part, a, b, auto, best, worst, best_plan])
	quit(0)
