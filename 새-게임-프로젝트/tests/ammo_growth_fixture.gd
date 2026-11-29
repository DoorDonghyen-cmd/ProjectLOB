extends RefCounted
const Live = preload("res://redesign/live_campaign.gd")
## Controlled workshop fixture for transaction/UI tests, not an earned balance run.
static func make(gun: String = "burst"):
	var c = Live.new()
	c.draw_seed_for_replay = func(): return "171122"
	c.start(gun, 17, 0, "balanced", Live.Content.RouteMap.VERSION, "work", true)
	c.advance_departure(true)
	var rooms: Array = c.current_nodes()
	var target: Dictionary = rooms.filter(func(n): return n.get("workshop", false))[0]
	var walk: Dictionary = rooms.filter(func(n): return n.next.has(target.id))[0]
	var path: Array = [walk.id]
	while int(walk.floor) > 1:
		walk = rooms.filter(func(n): return n.next.has(walk.id))[0]
		path.push_front(walk.id)
	c.s.node = path.back()
	c.s.floor = int(target.floor) - 1
	c.s.visited = path
	c.enter(int(target.id))
	# Controlled singleton (one spent/traded copy), to exercise the old pair restriction.
	c.model.s.deck.erase("pierce_p1")
	c.s.credits = 120
	c.normalize_for_save()
	return c
