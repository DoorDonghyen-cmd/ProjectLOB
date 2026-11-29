extends SceneTree
## Probe (2026-11-27, roguelike review): every ordinary fight of region 1 (foundry) and region 0 for
## three seeds — line-up, HP and starting distance per floor.
const Map = preload("res://redesign/campaign_content.gd")

func _initialize() -> void:
	for region in [0, 1]:
		for seed_value in [3, 17, 29]:
			var r = load("res://redesign/live_campaign.gd").new()
			r.start("single", seed_value, 0, "balanced", Map.RouteMap.VERSION, "work", true)
			while r.departure_pending(): r.advance_departure(false)
			r.s.region = region
			var nodes: Array = r.current_nodes()
			for t in nodes.filter(func(n): return n.kind == "combat" and not bool(n.get("elite", false))):
				var before: Array = nodes.filter(func(n): return n.next.has(t.id))
				if before.is_empty(): r.s.floor = 0; r.s.node = -1
				else: r.s.floor = int(before[0].floor); r.s.node = int(before[0].id)
				r.s.phase = "map"
				if not r.enter(int(t.id)): continue
				var parts: PackedStringArray = []
				for e in r.model.s.enemies: parts.append("%s %d@%dm" % [e.name, int(e.hp), int(e.get("distance", 0))])
				print("R%d seed %d floor %d %s | %s | reserve %d" % [region, seed_value, int(t.floor), str(t.name), ", ".join(parts), r.model.s.get("reinforcements", []).size()])
				r.s.phase = "map"
	quit(0)
