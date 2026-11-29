extends SceneTree
## Probe (2026-11-27, roguelike review): how much a run can vary — counts of what a new live run draws
## from, and the distinct line-ups over 40 seeds per region (normal / elite / gate).
const Content = preload("res://redesign/content.gd")
const Map = preload("res://redesign/campaign_content.gd")

func _initialize() -> void:
	print("GUNS ", Content.GUNS.keys())
	var ammo_sources := {}
	for id in Content.AMMO: ammo_sources[Content.source_id(str(id))] = true
	print("AMMO ids=%d sources=%d" % [Content.AMMO.size(), ammo_sources.size()])
	print("PARTS ids=%d" % Content.PARTS.size())
	for region in range(6):
		var lineups := {}
		var species := {}
		var bosses := {}
		var elites := {}
		var kinds := {}
		for seed_value in range(1, 41):
			var r = load("res://redesign/live_campaign.gd").new()
			r.start("single", seed_value, 0, "balanced", Map.RouteMap.VERSION, "work", true)
			while r.departure_pending(): r.advance_departure(false)
			r.s.region = region
			var nodes: Array = r.current_nodes()
			for n in nodes:
				var k := "elite" if bool(n.get("elite", false)) else ("workshop" if bool(n.get("workshop", false)) else str(n.kind))
				kinds[k] = int(kinds.get(k, 0)) + 1
			for kind in ["combat", "boss", "elite"]:
				var pool: Array = nodes.filter(func(n): return (bool(n.get("elite", false)) if kind == "elite" else (n.kind == kind and not bool(n.get("elite", false)))))
				if pool.is_empty(): continue
				var t: Dictionary = pool[posmod(seed_value, pool.size())]
				var before: Array = nodes.filter(func(n): return n.next.has(t.id))
				if before.is_empty(): continue
				r.s.floor = int(before[0].floor); r.s.node = int(before[0].id); r.s.phase = "map"
				if not r.enter(int(t.id)): continue
				var names: Array = r.model.s.enemies.map(func(e): return str(e.name))
				names.sort()
				if kind == "combat":
					lineups[",".join(names)] = true
					for n in names: species[n] = true
				elif kind == "boss":
					bosses[str(r.model.s.enemies.filter(func(e): return str(e.get("rank", "")) == "boss").map(func(e): return e.name))] = true
				else:
					elites[str(r.model.s.enemies.filter(func(e): return str(e.get("rank", "")) == "elite").map(func(e): return e.name))] = true
		var per_run := {}
		for k in kinds: per_run[k] = snappedf(float(kinds[k]) / 40.0, 0.1)
		print("REGION %d order=%d places_per_map=%s normal_lineups=%d species=%d bosses=%s elites=%s" % [region, Map.World.ordinal(region, Map.RouteMap.VERSION) + 1, per_run, lineups.size(), species.size(), bosses.keys(), elites.keys()])
	quit(0)
