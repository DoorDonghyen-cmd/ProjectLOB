extends "res://tests/recycle_economy_journey.gd"
## Same earned late save, public decisions, actual optional work/tool purchases.
## QA_SPEND: hold, workshop, owned_tools, buy_tools, both.
## No beam search, future draw lookup, injected loadout or credits.
var tool_uses: Array = []
var funding: Array = []
var active_campaign = null
var battle_start_turn := 0

func mode() -> String:
	return OS.get_environment("QA_SPEND")

func uses_tools() -> bool:
	return mode() in ["owned_tools", "buy_tools", "both"]

func status(c) -> Dictionary:
	var result := super.status(c)
	result.tools = c.s.get("tools", []).duplicate()
	result.workshop_works = c.workshop_works()
	return result

func sync_funding(c) -> void:
	while funding.size() < c.s.get("tools", []).size(): funding.append("reward")
	check(funding.size() == c.s.get("tools", []).size(), "tool funding follows physical carry slots")

func round_score(m: Model, id: String) -> int:
	if not Live.Ammo.is_attack(id): return -10
	var spec: Dictionary = Live.Ammo.AMMO[id]
	var armored: bool = m.s.enemies.any(func(e): return int(e.hp) > 0 and int(e.def) >= 2)
	return int(spec.dmg) + 2 * int(spec.get("pen", 0)) * int(armored) + 2 * int(spec.get("burn", 0))

func tool_action(m: Model, chosen: Dictionary) -> Dictionary:
	var tools: Array = m.s.get("tools", [])
	if tools.is_empty(): return {}
	var close: bool = m.s.enemies.any(func(e): return int(e.hp) > 0 and int(e.distance) <= 2 * maxi(1, int(e.speed)))
	var pressure: bool = Model.Ranged.active(m.s).any(func(p): return Model.Ranged.arrival(p) <= 1)
	var spray: int = tools.find("cooling_spray")
	var spray_now: bool = close or pressure
	if OS.get_environment("QA_TOOL_TIMING") != "urgent":
		spray_now = spray_now or active_campaign.node().kind == "boss" or active_campaign.node().get("elite", false)
	if chosen.kind == "cool" and spray >= 0 and spray_now:
		return {"kind": "tool", "slot": spray, "tool": "cooling_spray", "reason": "avoid a cooling action under visible pressure"}
	var anchor: int = tools.find("brake_anchor")
	if anchor >= 0 and (close or pressure):
		return {"kind": "tool", "slot": anchor, "tool": "brake_anchor", "reason": "visible contact or shell next action"}
	var magazine: int = tools.find("emergency_magazine")
	var capacity_use: bool = OS.get_environment("QA_TOOL_POLICY") == "capacity" and tools.size() == Model.FieldTools.SLOTS
	if magazine >= 0 and int(m.s.turns) == battle_start_turn and (capacity_use or active_campaign.node().kind == "boss" or active_campaign.node().get("elite", false)):
		var positions: Array = Model.FieldTools.special_positions(m.s, Live.Ammo)
		# The bag's selectable remaining card identities are public. Rank those
		# identities by present damage/armor response; never play future draws.
		positions.sort_custom(func(a, b):
			var left := round_score(m, str(m.s.draw[a]))
			var right := round_score(m, str(m.s.draw[b]))
			return str(m.s.draw[a]) < str(m.s.draw[b]) if left == right else left > right)
		if not positions.is_empty() and round_score(m, str(m.s.draw[positions[0]])) > 0:
			var picks: Array = positions.slice(0, 2)
			var fetched: int = 0
			for pick in picks: fetched += round_score(m, str(m.s.draw[pick]))
			var current: int = 0
			for id in m.s.magazine.slice(0, 2): current += round_score(m, str(id))
			if fetched > current + 2:
				return {"kind": "tool", "slot": magazine, "tool": "emergency_magazine", "picks": picks,
					"reason": "replace a weaker opening with selectable stronger special rounds"}
	return {}

func pick_action(m: Model) -> Dictionary:
	var chosen := super.pick_action(m)
	if uses_tools() and active_campaign != null:
		var tool := tool_action(m, chosen)
		if not tool.is_empty(): return tool
	return chosen

func act(m: Model, action: Dictionary) -> bool:
	if action.kind != "tool": return super.act(m, action)
	var before: int = m.s.turns
	var real: bool = active_campaign != null and m == active_campaign.model
	var origin := str(funding[int(action.slot)]) if real else "preview"
	if not m.use_tool(int(action.slot), action.get("picks", [])): return false
	if real:
		funding.remove_at(int(action.slot))
		check(int(m.s.turns) == before, "tool costs no enemy action")
		var row: Dictionary = m.s.history.back().detail.duplicate(true)
		row.merge({"origin": origin, "reason": action.reason, "region": int(active_campaign.s.region) + 1,
			"floor": int(active_campaign.s.floor), "node": active_campaign.s.node, "turn": before - battle_start_turn})
		tool_uses.append(row)
	return true

func fight_step(c) -> bool:
	sync_funding(c)
	active_campaign = c
	battle_start_turn = int(c.model.s.turns)
	var first: int = tool_uses.size()
	var ok := super.fight_step(c)
	active_campaign = null
	sync_funding(c)
	rows.back().tools_used = tool_uses.slice(first)
	rows.back().tools_left = c.s.tools.duplicate()
	if int(c.s.region) >= 4 and int(c.s.floor) == 6:
		milestones.target = {"passed": ok, "shots": rows.back().shots, "turns": rows.back().turns,
			"credits": c.s.credits, "recycles": rows.back().recycles, "tools": rows.back().tools_used}
	return ok

func shop_step(c) -> bool:
	sync_funding(c)
	if mode() in ["buy_tools", "both"] and not c.tool_shelf().is_empty():
		var stock: Dictionary = c.tool_shelf().duplicate()
		if c.tool_purchase_block().is_empty():
			var before: int = c.s.credits
			check(c.buy_tool(), "pay actual tool shelf price")
			funding.append("purchase")
			check(before - int(c.s.credits) == int(stock.price), "tool debit matches displayed price")
			receipt(c, "paid_tool", before, stock)
		else:
			receipt(c, "tool_not_bought", int(c.s.credits), {"stock": stock, "reason": c.tool_purchase_block()})
	return super.shop_step(c)

func extra_choice(c) -> Dictionary:
	var parts: Array = c.workshop_part_options()
	if not parts.is_empty(): return {"choice": "part_tune", "id": str(parts[0]), "removed": ""}
	var offered: Array = c.workshop_ammo_options()
	var id := round_choice(c, offered)
	var starters: Array = c.model.s.deck.filter(func(value): return Live.Ammo.source_id(str(value)) in ["basic", "bore_starter", "arc_starter"] or str(value) in ["pierce_p1", "precise_p1"])
	starters.sort_custom(func(a, b): return int(Live.Ammo.AMMO[a].dmg) < int(Live.Ammo.AMMO[b].dmg))
	if not id.is_empty():
		for value in starters:
			if c.can_acquire_ammo(id, str(value)): return {"choice": "refit", "id": id, "removed": str(value)}
	if not c.compressible_ids().is_empty(): return {"choice": "compress", "id": str(c.compressible_ids()[0]), "removed": ""}
	return {}

func workshop_step(c) -> bool:
	# Preserve the exact free-work policy of the previous measurement, then
	# buy extras before its leave command. No later battle is previewed.
	var choice := "skip"
	var id := ""
	var removed := ""
	var parts: Array = c.workshop_part_options()
	if not parts.is_empty():
		choice = "part_tune"
		for candidate in ["lens", "magazine_tail", "third_striker", "support_link", "coil"] + parts:
			if parts.has(candidate): id = str(candidate); break
	elif not c.workshop_ammo_options().is_empty():
		id = round_choice(c, c.workshop_ammo_options())
		var starters: Array = c.model.s.deck.filter(func(value): return Live.Ammo.source_id(str(value)) in ["basic", "bore_starter", "arc_starter"] or str(value) in ["pierce_p1", "precise_p1"])
		starters.sort_custom(func(a, b): return int(Live.Ammo.AMMO[a].dmg) < int(Live.Ammo.AMMO[b].dmg))
		if not id.is_empty() and not starters.is_empty() and c.can_acquire_ammo(id, str(starters[0])):
			choice = "refit"
			removed = str(starters[0])
	if choice == "skip" and not c.compressible_ids().is_empty():
		choice = "compress"
		id = str(c.compressible_ids()[0])
	var before: int = c.s.credits
	if not check(c.resolve(choice, id, removed), "same free workshop work"): return false
	var detail := {"choice": choice, "id": id, "removed": removed, "paid": before - int(c.s.credits)}
	works.append({"region": int(c.s.region) + 1, "detail": detail})
	receipt(c, "workshop", before, detail)
	if mode() in ["workshop", "both"]:
		var limit := int(OS.get_environment("QA_EXTRA_LIMIT"))
		if limit <= 0: limit = 2
		for step in range(limit):
			if not c.workshop_extra_open() or int(c.s.credits) < c.workshop_work_price(): break
			var item := extra_choice(c)
			if item.is_empty(): break
			var price: int = c.workshop_work_price()
			before = int(c.s.credits)
			if not check(c.resolve(item.choice, item.id, item.removed), "legal extra workshop work"): return false
			check(before - int(c.s.credits) == price, "extra workshop debit matches price")
			item.paid = price
			works.append({"region": int(c.s.region) + 1, "detail": item.duplicate(true)})
			receipt(c, "extra_workshop", before, item.duplicate(true))
			if checkpoint(c, "paid_workshop_r%d_%d" % [int(c.s.region) + 1, step]) == null: return false
	return check(c.leave(), "leave workshop after chosen spending")

func journey(c, stop_region: int) -> Dictionary:
	assert(OS.get_environment("QA_ASSISTED") != "1", "spending comparison forbids hidden-state search")
	for id in c.s.get("tools", []): funding.append("held")
	var result: Dictionary = await super.journey(c, stop_region)
	result.spending = mode()
	result.tool_uses = tool_uses.duplicate(true)
	result.extra_limit = OS.get_environment("QA_EXTRA_LIMIT")
	result.tool_policy = OS.get_environment("QA_TOOL_POLICY")
	result.tool_timing = OS.get_environment("QA_TOOL_TIMING")
	result.optional_spent = transactions.filter(func(t): return t.action in ["paid_tool", "extra_workshop"]).reduce(func(total, t): return total + int(t.before) - int(t.after), 0)
	return result
