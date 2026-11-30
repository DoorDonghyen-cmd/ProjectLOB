extends SceneTree
## Probe (2026-11-30, 데드볼트 약세 점검): one real 1구역 fight per gun with the careful policy of
## v3_trade_probe, every action traced — magazine, seal mark, heat, what fired, reload refusals and
## the nearest enemy. QA_GUN (default deadbolt) · QA_FIGHT (index, default 0).
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const ModelScript = preload("res://redesign/model.gd")
const Roles = preload("res://redesign/weapon_role_trial.gd")
const Content = preload("res://redesign/content.gd")

func fights_of(c) -> Array:
	var nodes: Array = c.current_nodes()
	var plain: Array = nodes.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)))
	var elites: Array = nodes.filter(func(n): return bool(n.get("elite", false)))
	return plain.slice(0, 4) + elites.slice(0, 1)

func closest(s: Dictionary) -> int:
	var d := 999
	for e in s.enemies:
		if int(e.hp) > 0: d = mini(d, int(e.get("distance", 999)))
	return d

func _initialize() -> void:
	var gun := OS.get_environment("QA_GUN") if not OS.get_environment("QA_GUN").is_empty() else "deadbolt"
	var index := int(OS.get_environment("QA_FIGHT")) if not OS.get_environment("QA_FIGHT").is_empty() else 0
	var c = load("res://redesign/live_campaign.gd").new()
	c.draw_seed_for_replay = func(): return "731043"
	c.start(gun, 731042, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(false)
	var target: Dictionary = fights_of(c)[index]
	var nodes: Array = c.current_nodes()
	var before: Array = nodes.filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	c.enter(int(target.id))
	var m = c.model
	var s: Dictionary = m.s
	print("FIGHT %s %s heat_limit=%d slots=%d reload=%d" % [gun, target.name, Content.heat_limit(s), m.capacity(), m.reload_cost()])
	for step in range(120):
		if s.phase != "ready": break
		if SpecialHand.pending(s):
			SpecialHand.deal(s, m.capacity()); SpecialHand.auto_place(s); SpecialHand.complete(s)
			print("  LOAD mag=%s mark=%d" % [str(s.magazine), Roles.mark(s)])
			continue
		s.fire_heat_trial.rounds = 64
		var line := "  t%d heat=%d mag=%d mark=%d near=%d hp=%s" % [int(s.turns), int(s.heat), s.magazine.size(), Roles.mark(s), closest(s), str(s.enemies.filter(func(e): return int(e.hp) > 0).map(func(e): return int(e.hp)))]
		var cooled := false
		if int(s.get("heat", 0)) > 0:
			var probe = ModelScript.new()
			probe.s = ModelScript.simulation_state(s)
			probe.s.fire_heat_trial.rounds = 64
			if probe.fire() and not probe.s.history.back().detail.get("forced_cooling", {}).is_empty() and m.cool_magazine():
				print(line + " → COOL")
				cooled = true
		if cooled: continue
		if m.fire():
			var d: Dictionary = s.history.back().detail
			print(line + " → FIRE %s%s" % [str(d.get("results", []).map(func(r): return "%s:%d" % [str(r.get("id", "")), int(r.get("damage", 0))])), " OVERHEAT" if bool(d.get("overheated", false)) else ""])
		else:
			var ok: bool = m.reload_magazine()
			print(line + " → RELOAD %s" % ("ok" if ok else "REFUSED"))
			if not ok:
				print("  STUCK phase=%s" % s.phase); break
	print("END %s turns=%d" % [s.phase, int(s.turns)])
	quit(0)
