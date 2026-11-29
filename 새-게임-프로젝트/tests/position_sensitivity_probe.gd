extends SceneTree
## Probe (2026-11-27, 사용자: "탄환 재설계가 진짜 없어도 되는지 확인해 줘"). Does the slot a special goes
## into change the fight? One card alone into slot 1..N of the first magazine (the rest basic rounds),
## then the same policy to the end: cool when the next full volley would overheat, else fire it, swap
## when empty; later magazines put the card back automatically. Two families on the same real fights:
##   current — today's special rounds in the main game's hand loading (special_hand.gd)
##   neighbor — the comparison build's neighbour-effect cards (coating_trial/model.gd)
## Prints per card: wins, spread of enemy actions/shots/closest distance across slots, per-slot result.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const Content = preload("res://redesign/content.gd")
const ModelScript = preload("res://redesign/model.gd")
const Preview = preload("res://redesign/samples/coating_trial/preview.gd")
const CURRENT := ["pierce", "precise", "bore", "arc", "push", "charge", "cool", "disrupt", "shatter", "chase", "bypass", "sequence", "detonate", "spread"]
const NEIGHBOR := ["nb_ignite", "nb_plate", "nb_chain", "nb_amp"]
## Name in the main route, index in the comparison build.
const FIGHTS := [["순찰 구역", 0], ["사수 매복", 2], ["교대 방패 진지", 3], ["elite", 4]]

func main_fight(gun: String, fight: String):
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, 731042, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(false)
	var nodes: Array = c.current_nodes()
	var pool: Array = nodes.filter(func(n): return bool(n.get("elite", false))) if fight == "elite" else nodes.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)) and str(n.name) == fight)
	if pool.is_empty(): return null
	var target: Dictionary = pool[0]
	var before: Array = nodes.filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	return c if c.enter(int(target.id)) else null

func closest(s: Dictionary) -> int:
	var d := 999
	for e in s.enemies:
		if int(e.hp) > 0: d = mini(d, int(e.get("distance", 999)))
	return d

## Cool when the full volley would end in a forced cooling (heat above 0), else fire it.
func act(m) -> void:
	var s: Dictionary = m.s
	s.fire_heat_trial.rounds = 99
	if int(s.get("heat", 0)) > 0:
		var probe = ModelScript.new()
		probe.s = ModelScript.simulation_state(s)
		probe.s.fire_heat_trial.rounds = 99
		if probe.fire() and not probe.s.history.back().detail.get("forced_cooling", {}).is_empty() and m.cool_magazine(): return
	if not m.fire(): m.reload_magazine()

func play_current(gun: String, fight: String, card: String, slot: int) -> Dictionary:
	var c = main_fight(gun, fight)
	if c == null: return {}
	var m = c.model
	var s: Dictionary = m.s
	s.special_draw = []; s.special_discard = []; s.special_hand = [card]
	var plan: Array = []; plan.resize(m.capacity()); plan.fill("")
	s.load_slots = plan; s.hand_dealt_for = int(s.reloads)
	if not SpecialHand.block_reason(s, card, slot).is_empty(): return {"blocked": true}
	SpecialHand.place(s, 0, slot)
	SpecialHand.complete(s)
	return _play(m, load_current.bind(m))

func play_neighbor(gun: String, fight_index: int, card: String, slot: int) -> Dictionary:
	var c = Preview.build_fight(gun, fight_index, Preview.MODES.size() - 1)
	if c == null: return {}
	var m = c.model
	var s: Dictionary = m.s
	# Only this card in the pile, dealt as this magazine's hand.
	s.special_draw = [card]; s.special_discard = []
	s.hand_dealt_for = -1
	m.deal_hand()
	if not m.place_card(0, slot): return {"blocked": true}
	m.complete_loading()
	return _play(m, load_neighbor.bind(m))

func load_current(m) -> bool:
	if not SpecialHand.pending(m.s): return false
	SpecialHand.deal(m.s, m.capacity()); SpecialHand.auto_place(m.s); SpecialHand.complete(m.s)
	return true

func load_neighbor(m) -> bool:
	if not m.hand_pending(): return false
	m.deal_hand(); m.auto_place(); m.complete_loading()
	return true

func _play(m, load_next: Callable) -> Dictionary:
	var s: Dictionary = m.s
	var margin := closest(s)
	for step in range(300):
		if s.phase != "ready": break
		if load_next.call(): continue
		act(m)
		margin = mini(margin, closest(s))
	return {"won": s.phase in ["reward", "won"], "turns": int(s.turns), "shots": int(s.shots), "margin": margin}

func report(family: String, gun: String, fight: String, card: String, results: Array) -> void:
	var row: PackedStringArray = []
	var turns: Array = []; var shots: Array = []; var margins: Array = []
	var wins := 0
	for r in results:
		if r.is_empty() or r.get("blocked", false): row.append("-"); continue
		if r.won: wins += 1
		turns.append(int(r.turns)); shots.append(int(r.shots)); margins.append(int(r.margin))
		row.append("%s%d/%d/%d" % ["W" if r.won else "L", int(r.turns), int(r.shots), int(r.margin)])
	var spread := func(a: Array): return 0 if a.is_empty() else int(a.max()) - int(a.min())
	print("SENS %s | %s | %s | %s | wins %d/%d | spread turns %d shots %d margin %d | %s" % [family, gun, fight, card, wins, turns.size(), spread.call(turns), spread.call(shots), spread.call(margins), " ".join(row)])

func _initialize() -> void:
	var only_neighbor := OS.get_environment("ONLY_NEIGHBOR") == "1"
	for gun in ["single", "amplifier"]:
		for fight in FIGHTS:
			var five := OS.get_environment("ONLY_FIVE") == "1"
			for card in ([] if only_neighbor else (["pierce", "precise", "bore", "arc", "charge"] if five else CURRENT)):
				var results: Array = []
				for slot in range(7): results.append(play_current(gun, str(fight[0]), card, slot))
				report("current", gun, str(fight[0]), card, results)
			for card in ([] if OS.get_environment("ONLY_FIVE") == "1" else NEIGHBOR):
				var results: Array = []
				for slot in range(7): results.append(play_neighbor(gun, int(fight[1]), card, slot))
				report("neighbor", gun, str(fight[0]), card, results)
	quit(0)
