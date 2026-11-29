extends SceneTree
## 정비 도구 (field_tools.gd) rule checks, 2026-11-17 (user: "권장안대로 첫 3종부터 진행해 줘").
## New-run start tool, carry into combat and back, the three tools' effects, rejected uses,
## no enemy action, elite/boss rewards with full slots, save validation, older saves unchanged.
const Campaign = preload("res://redesign/campaign.gd")
const Content = preload("res://redesign/content.gd")
const FieldTools = preload("res://redesign/field_tools.gd")
var checks := 0
var failures: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)
	return ok

func new_run(gun: String = "single", seed_value: int = 17):
	var c = Campaign.new()
	c.start(gun, seed_value, 0, "balanced", 4, "carrier", true)
	return c

## Enters the first plain combat and syncs; returns the campaign in combat with a ready magazine.
func first_combat(c):
	for option in c.choices():
		if str(option.kind) == "combat" and not option.get("elite", false):
			c.enter(int(option.id)); c.sync_combat(); return c
	return c

func save_data(c) -> Dictionary:
	c.normalize_for_save()
	return JSON.parse_string("{\"campaign\":" + JSON.stringify(c.s) + ",\"combat\":" + c.model.serialized_state() + ",\"profile\":" + JSON.stringify(c.profile) + "}")

func roundtrip(c) -> bool:
	return Campaign.new().restore_state(save_data(c))

## The start deck is all 일반탄; earned decks hold special rounds. Turn bag 일반탄 into `ids`,
## keeping the deck's ownership in step (as if earned before this fight).
func seed_specials(c, ids: Array) -> void:
	var k := 0
	for i in range(c.model.s.draw.size()):
		if k >= ids.size(): break
		var id := str(c.model.s.draw[i])
		if Content.source_id(id) != "basic": continue
		c.model.s.draw[i] = ids[k]
		c.model.s.deck[c.model.s.deck.find(id)] = ids[k]
		k += 1

## Puts a new run just before `target` on its region map (as shop_live_runner does) and enters it.
func walk_to(c, target: Dictionary):
	var rooms: Array = c.current_nodes()
	var parent: Dictionary = rooms.filter(func(n): return n.next.has(target.id))[0]
	var path: Array = [parent.id]
	var walk: Dictionary = parent
	while int(walk.floor) > 1:
		walk = rooms.filter(func(n): return n.next.has(walk.id))[0]
		path.push_front(walk.id)
	c.s.node = parent.id; c.s.floor = parent.floor; c.s.visited = path
	c.enter(int(target.id))
	return c

func owned(model_s: Dictionary) -> Array:
	var all: Array = model_s.hand + model_s.draw + model_s.discard + model_s.magazine
	all.sort()
	return all

func run() -> void:
	# 1 · New runs carry one 비상 탄창; the first combat carries it in.
	var c = new_run()
	check(FieldTools.enabled(c.s) and c.s.tools == ["emergency_magazine"] and c.s.tool_offer == "", "a new run starts with one 비상 탄창")
	first_combat(c)
	check(str(c.s.phase) == "combat" and str(c.model.s.phase) == "ready", "first combat is ready to fire")
	check(c.model.s.get("tools", []) == ["emergency_magazine"] and FieldTools.enabled(c.model.s), "the combat carries the run's tools")
	check(roundtrip(c), "a combat with tools saves and loads")

	# 2 · 비상 탄창: two special rounds from the bag to the front, in the picked order.
	check(FieldTools.special_positions(c.model.s, Content).is_empty() and not FieldTools.usable(c.model.s, "emergency_magazine", Content), "the all-일반탄 start deck has nothing to fetch")
	seed_specials(c, ["precise", "pierce", "charge"])
	check(roundtrip(c), "the seeded deck is a valid state")
	var specials: Array = FieldTools.special_positions(c.model.s, Content)
	check(specials.size() >= 2, "the opening bag has special rounds to fetch (%d)" % specials.size())
	var turns := int(c.model.s.turns)
	var before_owned := owned(c.model.s)
	var first_id := str(c.model.s.draw[specials[1]])
	var second_id := str(c.model.s.draw[specials[0]])
	var distances: Array = c.model.s.enemies.map(func(e): return int(e.distance))
	check(not c.model.use_tool(0, [specials[0], specials[0]]), "the same bag round cannot be picked twice")
	check(not c.model.use_tool(0, [specials[0], specials[1], specials.back()]) or specials.size() < 3, "at most two rounds")
	var basic_at: int = c.model.s.draw.find("basic")
	if basic_at >= 0: check(not c.model.use_tool(0, [basic_at]), "일반탄 cannot be fetched")
	check(not c.model.use_tool(1, [specials[0]]), "an empty slot does nothing")
	check(c.model.s.tools == ["emergency_magazine"] and owned(c.model.s) == before_owned, "rejected uses change nothing")
	check(c.model.use_tool(0, [specials[1], specials[0]]), "비상 탄창 used")
	var front: Array = c.model.s.magazine.slice(0, 2)
	var anchored_first := Content.anchor(str(c.model.s.magazine[0])) == "first"
	if not anchored_first: check(front == [first_id, second_id], "picked rounds lead the magazine in the picked order")
	check(Content.valid_stack(c.model.s.magazine, Content.capacity(c.model.s)), "the magazine stays within capacity and anchors")
	check(owned(c.model.s) == before_owned, "rounds only move between bag and magazine")
	check(int(c.model.s.turns) == turns and c.model.s.enemies.map(func(e): return int(e.distance)) == distances, "no enemy action")
	check(c.model.s.tools.is_empty() and str(c.model.s.history.back().action) == "tool", "the tool is spent and recorded")
	var record: Dictionary = c.model.s.history.back().detail
	check(record.get("fetched", []) == [first_id, second_id] and record.has("returned"), "the record names the fetched and returned rounds")
	c.sync_combat()
	check(c.s.tools.is_empty(), "the run's tools follow the combat")
	check(roundtrip(c), "the state after 비상 탄창 saves and loads")

	# 2b · Rounds with a fixed place are not offered (one per magazine, at its end).
	var anchored := ""
	for id in Content.AMMO:
		if Content.anchor(str(id)) == "first" and Content.source_id(str(id)) != "basic": anchored = str(id); break
	if check(not anchored.is_empty(), "a 첫 발 고정 round exists to test with"):
		check(not FieldTools.special(anchored, Content), "a 첫 발 고정 round is not fetched")
		var f = new_run()
		first_combat(f)
		seed_specials(f, [anchored, "pierce"])
		var offered: Array = FieldTools.special_positions(f.model.s, Content).map(func(i): return str(f.model.s.draw[i]))
		check(not offered.has(anchored) and offered.has("pierce"), "the picker skips the fixed-place round")
		f.model.s.tools = ["emergency_magazine"]
		check(f.model.use_tool(0, [FieldTools.special_positions(f.model.s, Content)[0]]) and roundtrip(f), "the remaining pick still saves")

	# 3 · 냉각 분사기: heat to 0 without an enemy action. 제동 앵커: every enemy and shell 2m back.
	var d = new_run("burst", 43)
	d.s.tools = ["cooling_spray", "brake_anchor"]
	first_combat(d)
	check(not d.model.use_tool(0), "냉각 분사기 needs heat")
	check(d.model.fire(), "fire to build heat")
	d.sync_combat()
	if str(d.model.s.phase) != "ready" or int(d.model.s.heat) <= 0:
		# A forced cooling may have reset heat; set a ready, warm state from the same fight.
		d.model.s.heat = 5
	var heat := int(d.model.s.heat)
	turns = int(d.model.s.turns)
	if str(d.model.s.phase) == "ready":
		check(d.model.use_tool(0), "냉각 분사기 used")
		check(int(d.model.s.heat) == 0 and int(d.model.s.turns) == turns and heat > 0, "냉각 분사기: heat %d→0, no enemy action" % heat)
		check(d.model.s.tools == ["brake_anchor"], "the other tool keeps its place")
		var alive: Array = []
		for i in range(d.model.s.enemies.size()):
			if int(d.model.s.enemies[i].hp) > 0: alive.append([i, int(d.model.s.enemies[i].distance)])
		var shells: Array = d.model.s.get("projectiles", []).filter(func(p): return int(p.hp) > 0).map(func(p): return int(p.distance))
		check(d.model.use_tool(0), "제동 앵커 used")
		check(alive.all(func(pair): return int(d.model.s.enemies[pair[0]].distance) == int(pair[1]) + FieldTools.ANCHOR_PUSH), "제동 앵커 pushes every living enemy %dm" % FieldTools.ANCHOR_PUSH)
		check(d.model.s.get("projectiles", []).filter(func(p): return int(p.hp) > 0).map(func(p): return int(p.distance)) == shells.map(func(x): return x + FieldTools.ANCHOR_PUSH), "제동 앵커 pushes live shells too")
		check(int(d.model.s.turns) == turns and d.model.s.tools.is_empty(), "no enemy action and both tools spent")
		d.sync_combat()
		check(roundtrip(d), "the state after both tools saves and loads")

	# 4 · Only while the magazine is ready.
	var e = new_run()
	first_combat(e)
	e.model.s.phase = "plan"
	check(not e.model.use_tool(0, [0]), "no tool use outside the ready phase")
	e.model.s.phase = "ready"

	# 5 · Elite and boss wins hand out a tool; with full slots it waits and never blocks.
	var r = new_run()
	r.s.tools = []
	r._grant_tool("cooling_spray")
	check(r.s.tools == ["cooling_spray"] and r.s.tool_offer == "", "a won tool fills a free slot")
	r._grant_tool("brake_anchor")
	r._grant_tool("emergency_magazine")
	check(r.s.tools == ["cooling_spray", "brake_anchor"] and r.s.tool_offer == "emergency_magazine", "with both slots full the tool waits")
	check(roundtrip(r), "a waiting tool saves and loads")
	check(r.take_tool_offer(1) and r.s.tools == ["cooling_spray", "emergency_magazine"] and r.s.tool_offer == "", "the waiting tool swaps into a chosen slot")
	r._grant_tool("brake_anchor")
	check(r.discard_tool_offer() and r.s.tool_offer == "" and r.s.tools.size() == 2, "or is left behind")
	r._grant_tool("brake_anchor")
	for option in r.choices():
		r.enter(int(option.id)); break
	check(r.s.tool_offer == "", "the next place clears a tool left waiting")
	check(FieldTools.reward_for(17, 503) == FieldTools.reward_for(17, 503) and FieldTools.POOL.has(FieldTools.reward_for(17, 503)), "the reward draw is seeded and stays in the pool")
	var seen := {}
	for node_id in range(100, 140): seen[FieldTools.reward_for(17, node_id)] = true
	check(seen.size() == FieldTools.POOL.size(), "the reward draw reaches every tool")
	var repeats := 0
	for node_id in range(100, 160):
		if FieldTools.reward_for(17, node_id, ["brake_anchor"]) == "brake_anchor": repeats += 1
	check(repeats == 0, "a held tool is not drawn while another kind remains")
	check(FieldTools.POOL.has(FieldTools.reward_for(17, 120, FieldTools.POOL.duplicate())), "holding every kind still draws one")

	# 5b · Map-shop shelf: one tool per visit, priced, bought into a free slot (2026-11-18).
	var shop_c = Campaign.new()
	if check(shop_c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/ammo_upgrade_single_20261106/balance_final/shop_burst_17_r1_n503.json")))), "shop fixture restores"):
		shop_c.s.tools_version = FieldTools.VERSION; shop_c.s.tools = ["emergency_magazine", "cooling_spray"]; shop_c.s.tool_offer = ""
		shop_c._stock_tool()
		var shelf: Dictionary = shop_c.tool_shelf()
		check(not shelf.is_empty() and str(shelf.id) == "brake_anchor" and int(shelf.price) == shop_c.charge(FieldTools.PRICES.brake_anchor), "the shelf skips held kinds and is priced (%s)" % JSON.stringify(shelf))
		check(not shop_c.buy_tool() and shop_c.tool_purchase_block().contains("가득"), "full slots cannot buy")
		shop_c.s.tools = ["cooling_spray"]
		var credits := int(shop_c.s.credits)
		shop_c.s.credits = int(shelf.price) - 1
		check(not shop_c.buy_tool() and shop_c.tool_purchase_block().contains("크레딧"), "too few credits cannot buy")
		shop_c.s.credits = credits
		check(shop_c.buy_tool() and shop_c.s.tools == ["cooling_spray", "brake_anchor"] and int(shop_c.s.credits) == credits - int(shelf.price), "a purchase fills a slot and costs the price")
		check(bool(shop_c.tool_shelf().sold) and not shop_c.buy_tool(), "one purchase per visit")
		check(roundtrip(shop_c), "a shop with a sold shelf saves and loads")
		var bad_shelf: Dictionary = save_data(shop_c); bad_shelf.campaign.tool_stock = {"id": "grenade", "price": 5, "sold": false}
		check(not Campaign.new().restore_state(bad_shelf), "an unknown shelf tool is rejected")
		check(shop_c.leave(), "leave the shop")
		for option in shop_c.choices():
			shop_c.enter(int(option.id)); break
		check(shop_c.s.get("tool_stock", {}).is_empty(), "the next place clears the shelf")
	# A new run that walks into a map shop finds a stocked shelf (route set up as shop_live_runner does).
	var w = new_run("single", 17)
	var rooms: Array = w.current_nodes()
	var shops: Array = rooms.filter(func(n): return str(n.kind) == "shop")
	if check(not shops.is_empty(), "region 1 has a map shop"):
		var target: Dictionary = shops[0]
		var parent: Dictionary = rooms.filter(func(n): return n.next.has(target.id))[0]
		var path: Array = [parent.id]
		var walk: Dictionary = parent
		while int(walk.floor) > 1:
			walk = rooms.filter(func(n): return n.next.has(walk.id))[0]
			path.push_front(walk.id)
		w.s.node = parent.id; w.s.floor = parent.floor; w.s.visited = path
		check(w.enter(int(target.id)) and str(w.s.phase) == "shop", "walk into the map shop")
		check(not w.tool_shelf().is_empty() and str(w.tool_shelf().id) != "emergency_magazine", "entering a map shop stocks a tool the run does not hold")
		check(roundtrip(w), "a stocked shop saves and loads")

	# 5c · Quiet encounter choices also hand out a tool (encounter_scenes.gd "tool", 2026-11-18).
	var quiet := {"siphon": ["knock", "open"], "archive": ["record", "unlock"]}
	var tested := {}
	for seed_value in range(1, 60):
		if tested.size() == quiet.size(): break
		var probe = new_run("single", seed_value)
		for node in probe.current_nodes():
			var kind := str(node.get("event", ""))
			if str(node.kind) != "event" or not quiet.has(kind) or tested.has(kind): continue
			tested[kind] = true
			for full in [false, true]:
				var r2 = walk_to(new_run("single", seed_value), node)
				if not check(str(r2.s.phase) == "event", "walk into %s (seed %d)" % [kind, seed_value]): continue
				r2.s.tools = ["cooling_spray", "brake_anchor"] if full else ["cooling_spray"]
				var before: int = r2.s.tools.size()
				check(r2.resolve("encounter", quiet[kind][0]), "%s %s resolves" % [kind, quiet[kind][0]])
				if full:
					check(r2.s.tools.size() == 2 and not str(r2.s.tool_offer).is_empty() and str(r2.s.message).contains("가득"), "%s with full slots: the tool waits" % kind)
				else:
					check(r2.s.tools.size() == before + 1 and str(r2.s.message).contains("정비 도구"), "%s %s hands out a tool" % [kind, quiet[kind][0]])
				check(roundtrip(r2), "%s after the tool saves and loads" % kind)
			# The risky choice stays as it was: credits, loot or an ambush, no tool.
			var risky = walk_to(new_run("single", seed_value), node)
			var held: int = risky.s.tools.size()
			risky.s.credits = 99
			check(risky.resolve("encounter", quiet[kind][1]) and risky.s.tools.size() == held and str(risky.s.tool_offer) == "", "%s %s gives no tool" % [kind, quiet[kind][1]])
			# An older run without tools gets the old outcome only.
			var older = walk_to(new_run("single", seed_value), node)
			older.s.erase("tools_version"); older.s.erase("tools"); older.s.erase("tool_offer"); older.s.erase("tool_stock")
			check(older.resolve("encounter", quiet[kind][0]) and not older.s.has("tools") and not str(older.s.message).contains("정비 도구"), "%s on an older run gives no tool" % kind)
	check(tested.size() == quiet.size(), "both quiet encounters were reached (%s)" % JSON.stringify(tested.keys()))

	# 6 · Save validation.
	var v = new_run()
	first_combat(v)
	var data := save_data(v)
	var bad: Dictionary = data.duplicate(true); bad.campaign.tools = ["emergency_magazine", "cooling_spray", "brake_anchor"]
	check(not Campaign.new().restore_state(bad), "three tools are rejected")
	bad = data.duplicate(true); bad.campaign.tools = ["grenade"]
	check(not Campaign.new().restore_state(bad), "an unknown tool is rejected")
	bad = data.duplicate(true); bad.combat.tools = ["emergency_magazine", "grenade"]
	check(not Campaign.new().restore_state(bad), "an unknown tool in the combat is rejected")
	bad = data.duplicate(true); bad.campaign.tool_offer = "grenade"
	check(not Campaign.new().restore_state(bad), "an unknown waiting tool is rejected")

	# 7 · Older saves (no tools_version) are unchanged and cannot use tools.
	var old = new_run()
	old.s.erase("tools_version"); old.s.erase("tools"); old.s.erase("tool_offer")
	first_combat(old)
	check(not old.model.s.has("tools") and not old.model.use_tool(0), "an older run carries no tools")
	check(roundtrip(old), "an older run saves and loads")
	var smuggled := save_data(old)
	smuggled.combat.tools = ["cooling_spray"]
	check(not Campaign.new().restore_state(smuggled), "tools without the version are rejected")

	print("FIELD TOOLS RULES COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
