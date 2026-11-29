extends SceneTree
## Probe (2026-11-27, parts review): special rounds per magazine — automatic loading (before) vs hand
## loading (2 cards + neighbour changes), for the starting bag and a special-heavy later bag.
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")

func run_bag(extra: Array, hand: bool) -> float:
	var total := 0.0
	var count := 0
	for seed_value in range(1, 31):
		var c = load("res://redesign/live_campaign.gd").new()
		c.draw_seed_for_replay = func(): return str(seed_value * 7919)
		c.start("single", seed_value, 0, "balanced", Map.RouteMap.VERSION, "work", true)
		if hand: c.enable_special_hand()
		for id in extra: c.model.s.deck.append(id)
		while c.departure_pending(): c.advance_departure(false)
		var fights: Array = c.choices().filter(func(n): return n.kind == "combat")
		if fights.is_empty() or not c.enter(int(fights[0].id)): continue
		var s: Dictionary = c.model.s
		for magazine in range(3):
			if s.phase != "ready": break
			if hand and SpecialHand.pending(s):
				SpecialHand.deal(s, c.model.capacity()); SpecialHand.auto_place(s); SpecialHand.complete(s)
			total += s.magazine.filter(func(id): return not str(id).begins_with("basic")).size()
			count += 1
			# Next magazine: swap.
			if not c.model.reload_magazine(): break
	return total / maxf(1.0, count)

func _initialize() -> void:
	var later := ["pierce_p1", "bore_starter", "arc_starter", "charge", "cool", "shatter", "chase", "sequence", "disrupt", "push"]
	print("DENSITY start bag   auto=%.2f hand=%.2f" % [run_bag([], false), run_bag([], true)])
	print("DENSITY +10 specials auto=%.2f hand=%.2f" % [run_bag(later, false), run_bag(later, true)])
	quit(0)
