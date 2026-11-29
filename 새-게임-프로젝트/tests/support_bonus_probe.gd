extends "res://tests/launch_tour.gd"
## Probe (2026-11-25, deckbuilding review §4): does carrying support rounds (차단·증폭·냉각) lower the
## ordinary-fight ammo efficiency bonus? Same seeds, same first fights of a new live run, won by the
## fire solver; the deck differs only in two basic rounds swapped for one support kind. Prints
## used / target / bonus per case and the averages. No rule is changed.
const Map = preload("res://redesign/campaign_content.gd")

func fight(seed_value: int, swap: String, fight_index: int) -> Dictionary:
	var c = load("res://redesign/live_campaign.gd").new()
	c.start("single", seed_value, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(false)
	if not swap.is_empty():
		var swapped := 0
		for i in range(c.model.s.deck.size()):
			if swapped < 2 and str(c.model.s.deck[i]).begins_with("basic"):
				c.model.s.deck[i] = swap; swapped += 1
		if swapped < 2: return {}
	# Walk to the fight_index-th ordinary fight by entering the first combat choice each floor.
	var fights := 0
	for step in range(12):
		var options: Array = c.choices().filter(func(n): return n.kind == "combat" and not bool(n.get("elite", false)))
		if options.is_empty(): return {}
		if not c.enter(int(options[0].id)): return {}
		if not solve_and_win(c) or c.s.phase != "reward": return {"lost": true}
		fights += 1
		if fights == fight_index:
			var credit: Dictionary = c.ammunition_credit()
			return {"used": int(credit.used), "target": int(credit.target), "bonus": int(credit.efficiency), "turns": int(c.model.s.turns), "enemies": int(c.model.s.encounter_total)}
		c.reward("skip")
		if c.s.phase != "map": return {}
	return {}

func run() -> void:
	var kinds := ["", "disrupt", "charge", "cool"]
	var totals := {}
	for kind in kinds: totals[kind] = {"n": 0, "used": 0, "bonus": 0, "turns": 0, "lost": 0}
	for seed_value in range(101, 113):
		for fight_index in [1, 3]:
			var row: PackedStringArray = ["seed %d fight %d" % [seed_value, fight_index]]
			for kind in kinds:
				var r := fight(seed_value, kind, fight_index)
				var label: String = "base" if kind.is_empty() else kind
				if r.is_empty(): row.append("%s -" % label); continue
				if r.get("lost", false): totals[kind].lost += 1; row.append("%s LOST" % label); continue
				totals[kind].n += 1; totals[kind].used += r.used; totals[kind].bonus += r.bonus; totals[kind].turns += r.turns
				row.append("%s used %d/%d bonus %d turns %d" % [label, r.used, r.target, r.bonus, r.turns])
			print(" | ".join(row))
	for kind in kinds:
		var t: Dictionary = totals[kind]
		var n: int = maxi(1, int(t.n))
		print("AVG %s n=%d used=%.2f bonus=%.2f turns=%.2f lost=%d" % ["base" if kind.is_empty() else kind, t.n, float(t.used) / n, float(t.bonus) / n, float(t.turns) / n, t.lost])
	quit(0)
