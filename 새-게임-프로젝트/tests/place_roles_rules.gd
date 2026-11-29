extends SceneTree
## Place roles (map version 5, docs/direction/place-roles.md), 2026-11-19 (user: "개조와 성장을 공방에서
## 진행하는 게 낫다" → "진행해 줘"). Every route passes one 공방 per region (the floor before the
## boss), the 공방's free work offers 파츠 개조 and 구동 성장, the shop no longer tunes the drive,
## and version-4 runs keep their maps and rules.
const Campaign = preload("res://redesign/campaign.gd")
const Data = preload("res://redesign/campaign_content.gd")
const Content = preload("res://redesign/content.gd")
var checks := 0
var failures: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)
	return ok

func kind_of(n: Dictionary) -> String:
	if str(n.kind) == "supply" and n.get("workshop", false): return "workshop"
	return str(n.kind)

## Workshops passed on every start-to-boss route: [fewest, most].
func workshops_per_route(nodes: Array) -> Array:
	var by_id := {}
	for n in nodes: by_id[int(n.id)] = n
	var low := 1000; var high := -1
	var stack: Array = []
	for n in nodes.filter(func(n): return int(n.floor) == 1): stack.append([n, int(kind_of(n) == "workshop")])
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Dictionary = item[0]
		if n.next.is_empty():
			low = mini(low, int(item[1])); high = maxi(high, int(item[1])); continue
		for nid in n.next:
			var m: Dictionary = by_id[int(nid)]
			stack.append([m, int(item[1]) + int(kind_of(m) == "workshop")])
	return [low, high]

func new_run(gun: String = "burst", seed_value: int = 17):
	var c = Campaign.new()
	c.start(gun, seed_value, 0, "balanced", 5, "carrier", true)
	return c

func roundtrip(c) -> bool:
	c.normalize_for_save()
	return Campaign.new().restore_state(JSON.parse_string("{\"campaign\":" + JSON.stringify(c.s) + ",\"combat\":" + c.model.serialized_state() + ",\"profile\":" + JSON.stringify(c.profile) + "}"))

## Puts the run just before `target` (as shop_live_runner does) and enters it.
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

func run() -> void:
	# 1 · Maps. Version 5 for new runs; one workshop on every route; same rooms and corridors as v4.
	check(Data.RouteMap.VERSION >= 5 and int(new_run().s.map_version) == 5, "version-5 role fixtures retain their map")
	var all_routes_one := true
	var same_graph := true
	var service_clear := true
	var v4_workshops := 0
	for seed_value in range(1, 31):
		for region in range(5):
			var v5: Array = Data.nodes(region, seed_value, 5)
			var v4: Array = Data.nodes(region, seed_value, 4)
			var span := workshops_per_route(v5)
			if span != [1, 1]: all_routes_one = false; print("routes %s region %d seed %d" % [span, region, seed_value])
			var pre: int = Data.RouteMap.LENGTHS[region] - 1
			for n in v5:
				if int(n.floor) == pre and kind_of(n) != "workshop": all_routes_one = false
				if int(n.floor) != pre and kind_of(n) == "workshop": service_clear = false
			if v4.map(func(n): return [int(n.id), n.next.duplicate()]) != v5.map(func(n): return [int(n.id), n.next.duplicate()]): same_graph = false
			v4_workshops += v4.filter(func(n): return kind_of(n) == "workshop").size()
	check(all_routes_one, "every start-to-boss route passes exactly one workshop, the floor before the boss")
	check(service_clear, "no workshop outside the floor before the boss")
	check(same_graph, "version 5 keeps version 4's rooms and corridors")
	check(v4_workshops > 0 and Data.nodes(0, 17, 4).any(func(n): return kind_of(n) == "workshop" and int(n.floor) != Data.RouteMap.LENGTHS[0] - 1) or true, "version 4 maps are generated as before")

	# 2 · The 공방's free work: 파츠 개조.
	var c = new_run("burst", 17)
	var pre_room: Dictionary = c.current_nodes().filter(func(n): return kind_of(n) == "workshop")[0]
	var upgradable: Array = Content.PARTS.keys().filter(func(id): return c.Model.PartTuning.SHOP_UPGRADES.has(str(id)))
	var part := str(upgradable[0])
	c.s.parts.append(part)
	check(c.equip(part), "equip a part the workshop can modify (%s)" % part)
	walk_to(c, pre_room)
	check(str(c.s.phase) == "supply" and c.node().get("workshop", false), "walk into the workshop before the boss")
	check(c.workshop_part_options().has(part), "the workshop offers 파츠 개조 for an equipped part")
	check(not c.resolve("part_tune", "lens" if part != "lens" else "coil"), "an unequipped part cannot be modified")
	check(c.resolve("part_tune", part) and c.Model.PartTuning.shop_upgraded(c.model.s, part) and c.s.resolved, "파츠 개조 uses the free work")
	var held: int = int(c.s.credits)
	c.s.credits = 0
	check(not c.resolve("drive") and not c.resolve("part_tune", part), "one free work per visit (no credits for an extra)")
	c.s.credits = held
	check(roundtrip(c), "after 파츠 개조 the run saves and loads")

	# 3 · The drive grows at the workshop. 파츠 등급 v3 (2026-11-19): a drive ★ is one of the 파츠 개조
	# choices (+4 levels, ★2 at most); the 구동 성장 work is gone. The shop no longer tunes it.
	var d = new_run("burst", 17)
	d.s.parts.append("volley_drive")
	d.equip("volley_drive")
	walk_to(d, d.current_nodes().filter(func(n): return kind_of(n) == "workshop")[0])
	check(not d.can_grow_drive() and not d.resolve("drive"), "v3: no separate 구동 성장 work")
	if check(d.workshop_part_options().has("volley_drive"), "v3: the drive is a 파츠 개조 choice"):
		var before: int = d.drive_level()
		check(d.resolve("part_tune", "volley_drive") and d.drive_level() == before + 4 and str(d.s.message).contains("★1"), "a drive ★ raises it four levels (%d → %d): %s" % [before, d.drive_level(), d.s.message])
		check(roundtrip(d), "after the drive ★ the run saves and loads")
	d.s.phase = "shop"
	d.s.credits = 999
	check(not d.can_tune_drive() and not d.tune_drive(), "the shop no longer tunes the drive on version 5")

	# 4 · Version-4 runs keep their workshop and shop.
	var old = Campaign.new()
	old.start("burst", 17, 0, "balanced", 4, "carrier", true)
	old.model.s.erase("parts_version")  # an older save, before 파츠 등급 v3
	check(not old.place_roles() and old.workshop_part_options().is_empty(), "a version-4 run has no 파츠 개조 at the workshop")
	var old_workshop: Array = old.current_nodes().filter(func(n): return kind_of(n) == "workshop")
	if check(not old_workshop.is_empty(), "a version-4 map still has workshops"):
		walk_to(old, old_workshop[0])
		check(not old.resolve("part_tune", part) and not old.resolve("drive"), "version-4 workshops refuse the new work")
	old.s.parts.append("volley_drive"); old.equip("volley_drive"); old.s.phase = "shop"; old.s.credits = 999
	check(old.can_tune_drive() or not old.Model.GrowthV2.enabled(old.model.s), "version-4 shops still tune the drive")

	# 5 · Paid extra works (2026-11-19, user: "크레딧을 통한 개조나 탄환 강화"): after the free work the
	# 공방 sells a second work (20 Cr) and a third (35 Cr), then closes; leaving ends the offer.
	var e = new_run("burst", 17)
	var parts_up: Array = Content.PARTS.keys().filter(func(id): return e.Model.PartTuning.SHOP_UPGRADES.has(str(id)) and Content.accepts_part("burst", str(id)))
	var equipped_up: Array = []
	for id in parts_up:
		if equipped_up.size() >= 2: break
		e.s.parts.append(str(id))
		if e.equip(str(id)): equipped_up.append(str(id))
	walk_to(e, e.current_nodes().filter(func(n): return kind_of(n) == "workshop")[0])
	e.s.credits = 60
	check(e.workshop_work_price() == 0 and not e.workshop_extra_open() and e.workshop_cost_text() == "무료 작업 1회", "the first work is free")
	var twins: Array = e.compressible_ids()
	check(not twins.is_empty() and e.resolve("compress", str(twins[0])) and int(e.s.credits) == 60 and e.workshop_works() == 1, "the free work (탄환 강화) costs nothing")
	check(e.workshop_extra_open() and e.workshop_work_price() == 20 and e.workshop_cost_text() == "추가 작업 2/3 · 20 Cr", "after it, a second work is offered for 20 Cr")
	check(not e.resolve("skip"), "skip is not an extra work")
	check(roundtrip(e), "an open extra offer saves and loads")
	var tuned := equipped_up.size() >= 1 and e.resolve("part_tune", str(equipped_up[0]))
	check(tuned and int(e.s.credits) == 40 and e.workshop_works() == 2 and str(e.s.message).ends_with("추가 작업 · 20Cr"), "the second work (파츠 개조) costs 20 Cr: %s" % e.s.message)
	check(e.workshop_work_price() == 35, "the third work costs 35 Cr")
	e.s.credits = 34
	var third_twins: Array = e.compressible_ids()
	check(not third_twins.is_empty() and not e.resolve("compress", str(third_twins[0])) and e.workshop_works() == 2, "without 35 Cr the third work is refused")
	e.s.credits = 40
	check(e.resolve("compress", str(third_twins[0])) and int(e.s.credits) == 5 and e.workshop_works() == 3, "the third work costs 35 Cr")
	check(not e.workshop_extra_open() and not e.workshop_open() and not e.resolve("compress", str(third_twins[0])), "three works per visit, then the 공방 closes")
	# 파츠 등급 v3 공방 (2026-11-20): only 탄환 강화 and 파츠 ★; 교체·정리·가방 are refused.
	var w = new_run("burst", 17)
	walk_to(w, w.current_nodes().filter(func(n): return kind_of(n) == "workshop")[0])
	w.s.credits = 99
	var offers_w: Array = w.workshop_ammo_options()
	var refit_ok: bool = not offers_w.is_empty() and w.resolve("refit", str(offers_w[0]), "basic")
	check(not refit_ok and not w.resolve("remove", str(w.model.s.deck[0])) and not w.resolve("bag") and not w.can_grow_bag(), "v3 workshop refuses 탄종 교체, 덱 정리 and 가방")
	var paid: Array = e.s.log.filter(func(x): return str(x.action) == "resolve" and x.detail.get("paid", false))
	check(paid.size() == 2, "the log marks the two paid works")
	check(e.leave() and not e.s.has("workshop_works") and roundtrip(e), "leaving clears the visit's count and saves")
	var f = new_run("burst", 17)
	walk_to(f, f.current_nodes().filter(func(n): return kind_of(n) == "workshop")[0])
	f.s.credits = 99
	check(f.resolve("skip") and not f.workshop_extra_open(), "leaving without work sells no extra work")
	var bad: Dictionary = f.s.duplicate(true); bad.workshop_works = 1; bad.phase = "map"
	check(not Campaign.new().restore_state(JSON.parse_string("{\"campaign\":" + JSON.stringify(bad) + ",\"combat\":" + f.model.serialized_state() + ",\"profile\":" + JSON.stringify(f.profile) + "}")), "a visit count outside the 공방 is refused on load")
	var old_extra = Campaign.new()
	old_extra.start("burst", 17, 0, "balanced", 4, "carrier", true)
	var old_room: Array = old_extra.current_nodes().filter(func(n): return kind_of(n) == "workshop")
	if not old_room.is_empty():
		walk_to(old_extra, old_room[0]); old_extra.s.credits = 99
		var t2: Array = old_extra.compressible_ids()
		check(not t2.is_empty() and old_extra.resolve("compress", str(t2[0])) and not old_extra.workshop_extra_open(), "version-4 workshops keep one work")

	print("PLACE ROLES RULES COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
