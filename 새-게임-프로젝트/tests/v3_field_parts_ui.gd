extends SceneTree
## 일반 전투 파츠 (ammo_v3 10, 2026-12-01, 사용자 플레이 테스트 "파츠 등장 부분만 잘 조율하면 좋을 것 같아 —
## 생각보다 파츠 획득이 좀 적어진 느낌이라 인게임에서 파츠 효과 부분의 그 연출의 맛이 뒤에 나와서 아쉽기는 해").
## A fresh v3 run as the title starts it: the 1구역 2층 normal fight settles its credits and shows the
## region's part on the real reward screen; it is taken by touch, survives a save, and the region's
## next fight is credits only. A shop part bought first does not cancel it; 2구역's first fight offers
## a part again; a version-9 run keeps the old credit-only fights. Captures v3_field_part_*.png.
## 상점이 파츠를 맡는다 (ammo_v3 11, 2026-12-02, 사용자 "1~3 진행해 줘"): new runs have no normal-fight
## part; the 1구역 counts wins for the 보급 단말기 (every 2, on the real map button), a 2구역 map shop
## shows two parts, and a shop and a terminal both survive a save. The v10 checks below run on version 10.
const SpecialHand = preload("res://redesign/special_hand.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
const Content = preload("res://redesign/content.gd")
var host
var checks := 0
var failures: Array = []
var output := ""

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label); print("FAIL: " + label)
	return ok

func settle() -> void:
	for i in range(8): await process_frame
	await RenderingServer.frame_post_draw

func capture(label: String) -> void:
	await settle()
	root.get_texture().get_image().save_png(output.path_join("%s_%dx%d.png" % [label, root.size.x, root.size.y]))

func tap(id: String) -> void:
	var button := host.find_child(id, true, false) as Button
	if not check(button != null and button.is_visible_in_tree() and not button.disabled, "available " + id): return
	await settle()
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = point; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await settle()

func mount(c) -> void:
	if is_instance_valid(host): host.free()
	host = load("res://redesign/main.tscn").instantiate()
	host.save_enabled = false
	root.add_child(host)
	host.campaign = c; host.model = c.model; host.page = "run"; host.redraw()
	await settle()

func fresh(version: int = AmmoV3.VERSION):
	var c = preload("res://redesign/live_campaign.gd").new()
	c.start("single", 17, 0, "balanced", preload("res://redesign/campaign_content.gd").RouteMap.VERSION, "work", true)
	c.begin_ascension(); c.enable_special_hand()
	c.model.s.ammo_v3 = version
	while c.departure_pending(): c.advance_departure(false)
	return c

func fight(c) -> void:
	var m = c.model
	for step in range(400):
		if m.s.phase != "ready": break
		for e in m.s.enemies: e.hp = mini(int(e.hp), 1)
		if SpecialHand.pending(m.s):
			SpecialHand.deal(m.s, m.capacity()); SpecialHand.auto_place(m.s); SpecialHand.complete(m.s); continue
		m.s.fire_heat_trial.rounds = 64
		if int(m.s.heat) >= 8 and m.cool_magazine(): continue
		if not m.fire():
			if not m.reload_magazine(): m.emergency_resupply()
	c.sync_combat()

## Walk into a normal fight of this region's `floor` (or the first one at or after it) and win it.
func fight_at(c, floor: int) -> bool:
	var rooms: Array = c.current_nodes().filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)) and int(n.floor) >= floor)
	rooms.sort_custom(func(a, b): return int(a.floor) < int(b.floor))
	if rooms.is_empty(): return false
	var target: Dictionary = rooms[0]
	var before: Array = c.current_nodes().filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	if not c.enter(int(target.id)): return false
	fight(c)
	return str(c.s.phase) == "reward"

## The opening fight and its first-round package, as the title run plays them.
func opening(c) -> void:
	check(fight_at(c, 1), "the first fight is won")
	check(c.opening_part_offer().is_empty(), "the first fight offers no part (the opening package comes first)")
	c.reward("skip")
	if c.has_method("opening_supply_ready") and c.opening_supply_ready():
		c.open_field_shop()
		var options: Array = c.reward_options()
		if not options.is_empty(): c.reward(str(options[0]))

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/v3_field_parts/"): quit(2); return
	root.content_scale_size = Vector2i.ZERO; root.content_scale_factor = 1
	Input.emulate_mouse_from_touch = true
	var prefs = preload("res://redesign/preferences.gd").new(); prefs.data.first_steps_done = true; prefs.save_preferences()

	# 1구역 2층 (version 10 saves): the part beside the settled credits, on the real reward screen.
	var c = fresh(10)
	check(AmmoV3.field_parts(c.model.s), "a new run carries 일반 전투 파츠 (ammo_v3 %d)" % int(c.model.s.ammo_v3))
	await opening(c)
	var second: Array = c.current_nodes().filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)) and int(n.floor) == 2)
	check(not second.is_empty() and not c.opening_part_at(second[0]).is_empty(), "the map marks the 2층 fight with a part")
	var credits_before := int(c.s.credits)
	check(fight_at(c, 2), "the 2층 fight is won")
	var part: String = c.opening_part_offer()
	check(not part.is_empty() and Content.PARTS.has(part), "the 2층 fight offers a part (%s)" % part)
	check(int(c.s.credits) > credits_before, "the fight's credits are paid as before (%d → %d)" % [credits_before, int(c.s.credits)])
	check(not bool(c.combat_credit_receipt().get("summary_only", true)), "the reward screen opens instead of the credit summary")
	for extent in [Vector2i(1920, 1080), Vector2i(1280, 800)]:
		root.size = extent
		await mount(c)
		var card := host.find_child("city_reward_" + part, true, false) as Button
		check(card != null and card.is_visible_in_tree(), "%s: the part card shows" % str(extent))
		var section := host.find_child("Section", true, false) as Label
		check(section != null and section.text == "구역 파츠 · 1개 받기", "%s: the section names the region's part (%s)" % [str(extent), section.text if section != null else ""])
		var receipt := host.find_child("Receipt", true, false) as Label
		check(receipt != null and receipt.visible and receipt.text.contains("Cr"), "%s: the settled credits stay on the receipt" % str(extent))
		var skip := host.find_child("Skip", true, false) as Button
		check(skip != null and skip.text == "파츠 없이 계속", "%s: the skip says it leaves the part" % str(extent))
		await capture("v3_field_part_offer")
	await tap("Confirm")
	check(c.s.parts.has(part) and str(c.s.phase) == "map", "the part is taken from the screen (%s)" % part)
	check(c.field_part_taken(0), "the region's part is recorded")
	var path := OS.get_user_data_dir().path_join("field_part_save.json")
	check(c.save(path) == OK, "the run saves")
	var restored = preload("res://redesign/live_campaign.gd").new()
	check(restored.restore(path) and restored.field_part_taken(0) and restored.s.parts.has(part), "the taken part and its record survive a save")
	check(fight_at(c, 3) and c.opening_part_offer().is_empty() and bool(c.combat_credit_receipt().get("summary_only", false)), "the region's next fight is credits only")
	c.reward("skip")
	if is_instance_valid(host): host.free(); host = null

	# A shop part does not cancel the region's part.
	var bought = fresh(10)
	await opening(bought)
	bought._acquire_part("reload_vent")
	check(fight_at(bought, 2) and not bought.opening_part_offer().is_empty(), "a part bought first still leaves the region's part (%s)" % bought.opening_part_offer())

	# 2구역: its first fight offers a part again, one that fits the main round.
	var later = fresh(10)
	await opening(later)
	later.s.region = 1
	check(fight_at(later, 1), "a 2구역 fight is won")
	var next_part: String = later.opening_part_offer()
	check(not next_part.is_empty() and Content.part_grade(next_part, later.model.s) != Content.PartsV3.EPIC and not Content.DRIVE_PARTS.has(next_part), "2구역's first fight offers a part, not an 에픽 or a drive (%s)" % next_part)

	# Version 9 runs keep the credit-only fights.
	var old = fresh(9)
	await opening(old)
	check(fight_at(old, 2) and old.opening_part_offer().is_empty() and bool(old.combat_credit_receipt().get("summary_only", false)), "a version-9 run keeps its credit-only fights")

	await shop_parts()
	await part_exchange()
	await reward_exchange()

	print("V3 FIELD PARTS UI COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

## Walk into a room of this kind on this region's map (the first reachable from the region start).
func enter_kind(c, kind: String) -> bool:
	var rooms: Array = c.current_nodes().filter(func(n): return str(n.kind) == kind)
	if rooms.is_empty(): return false
	var target: Dictionary = rooms[0]
	var before: Array = c.current_nodes().filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	return c.enter(int(target.id))

func shop_parts() -> void:
	var c = fresh()
	check(AmmoV3.shop_parts(c.model.s) and not AmmoV3.field_parts(c.model.s), "a new run is 상점 파츠 (ammo_v3 %d), no normal-fight part" % int(c.model.s.ammo_v3))
	await opening(c)
	check(fight_at(c, 2), "v11: the 2층 fight is won")
	check(c.opening_part_offer().is_empty() and bool(c.combat_credit_receipt().get("summary_only", false)), "v11: the 2층 fight pays credits only")
	c.reward("skip")
	# The 1구역's first terminal (2 wins) opens once; after it, every 2 wins without a shop opens another.
	if c.field_shop_ready() and c.open_field_shop(): c.leave()
	check(not c.field_shop_ready(), "v11: the terminal closes after a visit")
	c.s.credits = 200
	for floor in [3, 4]:
		if fight_at(c, floor): c.reward("skip")
	check(int(c.s.region) == 0 and c.field_shop_ready(), "v11: two more 1구역 wins open the terminal again (%d wins)" % int(c.s.get("shopless_wins", 0)))
	# 보급 단말기 표시 (2026-12-02): brass action style, '열림', and a callout under it until a press.
	for extent in [Vector2i(1920, 1080), Vector2i(1280, 800)]:
		root.size = extent
		await mount(c)
		var terminal := host.find_child("FieldShop", true, false) as Button
		check(terminal != null and terminal.is_visible_in_tree(), "%s: the map shows the terminal button in the 1구역" % str(extent))
		check(terminal != null and terminal.theme == preload("res://redesign/ui/dark_primary.tres") and terminal.text == "보급 단말기 열림", "%s: the open terminal wears the action style and says it is open" % str(extent))
		var map_screen = terminal.get_parent()
		while map_screen != null and not map_screen.has_method("terminal_callout"): map_screen = map_screen.get_parent()
		var callout: Control = map_screen.terminal_callout() if map_screen != null else null
		var view := Rect2(Vector2.ZERO, Vector2(extent))
		check(callout != null and view.encloses(callout.get_global_rect()) and not callout.get_global_rect().intersects(terminal.get_global_rect()), "%s: a callout under the button says what the terminal sells" % str(extent))
		var side := host.find_child("SideColumn", true, false) as Control
		check(callout != null and side != null and callout.get_global_rect().end.x <= side.get_global_rect().position.x, "%s: the callout keeps off the side column's key and legend" % str(extent))
		var header_buttons: Array = terminal.get_parent().get_children().filter(func(n): return n is Control and n.visible)
		check(header_buttons.all(func(n): return view.encloses(n.get_global_rect())), "%s: the header still fits with the wider button" % str(extent))
		await capture("v3_shop_parts_terminal_map")
		if map_screen != null:
			var key := InputEventKey.new(); key.keycode = KEY_SHIFT; key.pressed = true
			map_screen._input(key)
			await settle()
			check(map_screen.terminal_callout() == null, "%s: the callout clears on the next press" % str(extent))
		host.redraw()
		await settle()
		map_screen = host.find_child("FieldShop", true, false).get_parent()
		while map_screen != null and not map_screen.has_method("terminal_callout"): map_screen = map_screen.get_parent()
		check(map_screen != null and map_screen.terminal_callout() == null, "%s: the same opening does not show the callout again" % str(extent))
	check(c.open_field_shop() and c.s.offers.filter(func(o): return o.type == "part").size() >= 1, "v11: the 1구역 terminal sells parts (%s)" % str(c.s.offers.map(func(o): return o.id)))
	# 파츠 값 75% (ammo_v3 12): terminal parts sell at 14/23 and keep their stocked price.
	var terminal_parts: Array = c.s.offers.filter(func(o): return o.type == "part" and not o.get("upgrade", false))
	check(terminal_parts.all(func(o): return o.has("list_price") and int(o.list_price) in [18, 30] and int(o.price) == AmmoV3.sale_price(int(o.list_price))), "v12: terminal parts sell at 75%% (%s)" % str(terminal_parts.map(func(o): return "%s %s→%s" % [o.id, o.get("list_price", "?"), o.price])))
	var path := OS.get_user_data_dir().path_join("shop_parts_terminal.json")
	var back = preload("res://redesign/live_campaign.gd").new()
	check(c.save(path) == OK and back.restore(path) and back.s.offers.filter(func(o): return o.type == "part").all(func(o): return int(o.price) == AmmoV3.sale_price(int(o.list_price))), "v12: a run saved at a 1구역 terminal restores at the sale price")
	# A save whose sale price was edited does not load.
	var forged: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for o in forged.campaign.offers:
		if o.get("type", "") == "part": o.price = 1
	var forged_path := OS.get_user_data_dir().path_join("shop_parts_forged.json")
	var forged_file := FileAccess.open(forged_path, FileAccess.WRITE); forged_file.store_string(JSON.stringify(forged)); forged_file.close()
	check(not preload("res://redesign/live_campaign.gd").new().restore(forged_path), "v12: an edited sale price is refused")
	var credits_before := int(c.s.credits)
	var cheap: int = c.s.offers.find(terminal_parts[0])
	check(c.buy(cheap) and int(c.s.credits) == credits_before - int(terminal_parts[0].price), "v12: buying pays the sale price (%d)" % int(terminal_parts[0].price))
	c.leave()
	# 2구역 map shop: two parts, reached on a real route (1구역 boss, gate, then the 2구역 map).
	check(walk_to_shop(c, 1), "v11: a 2구역 shop opens on the route (phase %s, region %d)" % [str(c.s.phase), int(c.s.region)])
	var parts: Array = c.s.offers.filter(func(o): return o.type == "part")
	check(parts.size() == AmmoV3.SHOP_PARTS, "v11: the 2구역 shop shows %d parts (%s)" % [AmmoV3.SHOP_PARTS, str(c.s.offers.map(func(o): return "%s/%s" % [o.type, o.id]))])
	check(parts.all(func(o): return not Content.DRIVE_PARTS.has(str(o.id)) and Content.part_grade(str(o.id), c.model.s) != Content.PartsV3.EPIC), "v11: shop parts are no drive or 에픽")
	check(parts.all(func(o): return int(o.price) == AmmoV3.sale_price(int(o.get("list_price", -100)))), "v12: map shop parts sell at 75%% (%s)" % str(parts.map(func(o): return o.price)))
	path = OS.get_user_data_dir().path_join("shop_parts_shop.json")
	check(c.save(path) == OK and preload("res://redesign/live_campaign.gd").new().restore(path), "v11: a run saved in that shop restores")
	await mount(c)
	await capture("v3_shop_parts_shop")
	# Carry line (아트 마감 10): a bundle reads 일반탄 against the limit, the specials beside it.
	var bundle := -1
	for i in range(c.s.offers.size()):
		if c.s.offers[i].has("rounds"): bundle = i
	if bundle >= 0:
		var console = null
		for n in host.find_children("*", "Control", true, false):
			if n.has_method("open_part_exchange"): console = n; break
		if console != null:
			console.select_offer(bundle); await settle()
			var owned := console.find_child("Owned", true, false) as Label
			check(owned != null and owned.text == "일반탄 %d / %d · 특수탄 %d" % [c.model.carried(), c.model.deck_limit(), c.model.special_count()], "the bundle's carry line counts 일반탄 (%s)" % (owned.text if owned != null else ""))
			await capture("v3_shop_bundle_carry")
	var old = fresh(10)
	await opening(old)
	check(walk_to_shop(old, 1) and old.s.offers.filter(func(o): return o.type == "part").size() == 1, "v10: a 2구역 shop keeps one part")
	if is_instance_valid(host): host.free(); host = null

## Play on from the map along real links until a map shop of `region` is entered: fights are won,
## rewards and places skipped, the gate departs. Returns true inside that shop.
func walk_to_shop(c, region: int) -> bool:
	for step in range(200):
		match str(c.s.phase):
			"map":
				if c.has_method("opening_supply_ready") and c.opening_supply_ready():
					c.open_field_shop()
					var options: Array = c.reward_options()
					if not options.is_empty(): c.reward(str(options[0]))
					continue
				var choices: Array = c.choices()
				if choices.is_empty(): return false
				var pick: Dictionary = choices[0]
				for room in choices:
					if int(c.s.region) == region and reaches_shop(c, room): pick = room; break
				if not c.enter(int(pick.id)): return false
				if int(c.s.region) == region and str(c.s.phase) == "shop" and not c.field_shop_active(): return true
			"combat": fight(c)
			"reward":
				if not c.reward("skip") and not c.reward("credits"):
					var opts: Array = c.reward_options() + c.part_rewards()
					if opts.is_empty() or not c.reward(str(opts[0])): return false
			"shop", "supply", "event", "bypass":
				if str(c.s.phase) != "shop" and str(c.s.phase) != "bypass": c.resolve("skip")
				c.leave()
			"gate":
				c.gate("skip")
				if not c.depart_gate(): return false
			_: return false
	return false

func walk_to_elite(c) -> bool:
	for step in range(80):
		match str(c.s.phase):
			"map":
				if c.has_method("opening_supply_ready") and c.opening_supply_ready():
					c.open_field_shop()
					var options: Array = c.reward_options()
					if not options.is_empty(): c.reward(str(options[0]))
					continue
				var choices: Array = c.choices()
				if choices.is_empty(): return false
				var pick: Dictionary = choices[0]
				for room in choices:
					if reaches_elite(c, room): pick = room; break
				if not c.enter(int(pick.id)): return false
				if str(c.s.phase) == "combat" and bool(c.node().get("elite", false)): return true
			"combat": fight(c)
			"reward":
				if not c.reward("skip") and not c.reward("credits"): return false
			"shop", "supply", "event", "bypass":
				if str(c.s.phase) != "shop" and str(c.s.phase) != "bypass": c.resolve("skip")
				c.leave()
			_: return false
	return false

func reaches_elite(c, room: Dictionary) -> bool:
	var pending: Array = [int(room.id)]
	var seen: Array = []
	while not pending.is_empty():
		var id: int = pending.pop_front()
		if seen.has(id): continue
		seen.append(id)
		for r in c.current_nodes():
			if int(r.id) != id: continue
			if str(r.kind) == "combat" and bool(r.get("elite", false)): return true
			pending.append_array(r.next)
	return false

func reaches_shop(c, room: Dictionary) -> bool:
	var pending: Array = [int(room.id)]
	var seen: Array = []
	var rooms: Array = c.current_nodes()
	while not pending.is_empty():
		var id: int = pending.pop_front()
		if seen.has(id): continue
		seen.append(id)
		for r in rooms:
			if int(r.id) != id: continue
			if str(r.kind) == "shop": return true
			pending.append_array(r.next)
	return false

## 교체 구매 (2026-12-02, 사용자 "단말기에도 사면서 교체 넣어 줘"): with every slot full, a terminal part
## says 교체 구매; the window lists the mounted parts, with "보관함에 두고 구매" as a key; confirming buys and mounts it
## in one step, the replaced part goes to storage, and the terminal's one purchase is used.
func part_exchange() -> void:
	var c = fresh()
	await opening(c)
	if fight_at(c, 2): c.reward("skip")
	if c.field_shop_ready() and c.open_field_shop(): c.leave()
	c.s.credits = 300
	for floor in [3, 4]:
		if fight_at(c, floor): c.reward("skip")
	for id in c.unowned_part_pool():
		if c.equipped_parts().size() >= 5: break
		if Content.DRIVE_PARTS.has(str(id)): continue
		c._acquire_part(str(id))
	check(c.equipped_parts().size() == 5, "exchange: every slot is full (%s)" % str(c.equipped_parts()))
	check(c.field_shop_ready() and c.open_field_shop(), "exchange: the 1구역 terminal opens")
	var index := -1
	for i in range(c.s.offers.size()):
		if c.s.offers[i].type == "part" and not c.part_exchange_options(i).is_empty(): index = i; break
	check(index >= 0, "exchange: a terminal part can replace a mounted one (%s)" % str(c.s.offers.map(func(o): return o.id)))
	if index < 0: return
	var incoming := str(c.s.offers[index].id)
	for extent in [Vector2i(1920, 1080), Vector2i(1280, 800)]:
		root.size = extent
		await mount(c)
		var console = null
		for n in host.find_children("*", "Control", true, false):
			if n.has_method("open_part_exchange"): console = n; break
		check(console != null, "%s: the terminal console is shown" % str(extent))
		if console == null: return
		console.select_offer(index)
		await settle()
		var buy := console.find_child("Buy", true, false) as Button
		check(buy != null and buy.text == "교체 구매" and not buy.disabled, "%s: the full-slot part says 교체 구매 (%s)" % [str(extent), buy.text if buy != null else ""])
		await tap_node(buy)
		var overlay := console.find_child("ReplaceOverlay", true, false) as Control
		var candidates := console.find_child("Candidates", true, false) as Control
		check(overlay != null and overlay.visible and candidates.get_child_count() == c.part_exchange_options(index).size(), "%s: the window lists the mounted parts" % str(extent))
		check(overlay != null and Rect2(Vector2.ZERO, Vector2(extent)).encloses(overlay.get_global_rect()), "%s: the window fits the screen" % str(extent))
		var first_id := str(c.part_exchange_options(index)[0])
		var first_value := str(Content.part_spec(first_id, c.model.s).get("value", "")).get_slice(" · ", 0).get_slice(" / ", 0).trim_prefix("현재 ")
		check(first_value.is_empty() or (candidates.get_child(0) as Button).text.ends_with(first_value), "%s: each mounted part shows what it does (%s)" % [str(extent), (candidates.get_child(0) as Button).text])
		var store := console.find_child("PartStore", true, false) as Button
		check(store != null and store.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(extent)).encloses(store.get_global_rect()), "%s: 보관함에 두고 구매 is a visible key, no scrolling" % str(extent))
		var title := console.find_child("ReplaceTitle", true, false) as Label
		check(title != null and title.text == "장착 파츠와 교체", "%s: the window speaks of parts, not rounds" % str(extent))
		await capture("v3_part_exchange_window")
		if extent == Vector2i(1280, 800):
			var outgoing := str(c.part_exchange_options(index)[0])
			var credits := int(c.s.credits)
			await tap_node(candidates.get_child(0) as Button)
			check((console.find_child("Confirm", true, false) as Button).text == "이 파츠와 교체", "exchange: the confirm key names the part swap")
			await tap_node(console.find_child("Confirm", true, false) as Button)
			check(c.is_equipped(incoming) and not c.is_equipped(outgoing) and c.s.parts.has(outgoing), "exchange: %s mounted in place of %s, which is kept in storage" % [incoming, outgoing])
			check(int(c.s.credits) == credits - int(c.s.offers[index].price) and c.field_shop_purchased(), "exchange: paid once, the terminal's purchase is used")
			await capture("v3_part_exchange_done")
		else:
			await tap_node(console.find_child("Cancel", true, false) as Button)
	if is_instance_valid(host): host.free(); host = null

## 보상 교체 (2026-12-02): with every slot full, an elite's part card says 교체할 파츠 고르기; the row turns
## into the mounted parts it can replace, 이 파츠와 교체 mounts it (the old part goes to storage) and it
## survives a save; 보관함에 두고 받기 keeps the plain claim. Real reward screen, touch, 1920 and 1280.
func reward_exchange() -> void:
	var c = fresh()
	var part: String = await elite_full(c)
	if part.is_empty(): return
	var options: Array = c.reward_part_exchange_options(part)
	for extent in [Vector2i(1920, 1080), Vector2i(1280, 800)]:
		root.size = extent
		await mount(c)
		var card := host.find_child("city_reward_" + part, true, false) as Button
		if not check(card != null and card.is_visible_in_tree(), "%s: the elite part card shows (%s)" % [str(extent), part]): return
		await tap_node(card)
		var confirm := host.find_child("Confirm", true, false) as Button
		var trade := host.find_child("Trade", true, false) as Button
		check(confirm.text == "교체할 파츠 고르기", "%s: the main key picks a part to swap out (%s)" % [str(extent), confirm.text])
		check(trade != null and trade.is_visible_in_tree() and trade.text == "보관함에 두고 받기" and Rect2(Vector2.ZERO, Vector2(extent)).encloses(trade.get_global_rect()), "%s: 보관함에 두고 받기 stays as the second key" % str(extent))
		await capture("v3_reward_exchange_offer")
		await tap_node(confirm)
		var row: Array = host.find_children("part_replace_*", "Button", true, false)
		var section := host.find_child("Section", true, false) as Label
		check(row.size() == mini(options.size(), 3) and section.text == "뺄 장착 파츠", "%s: the row lists the mounted parts (%d of %d, %s)" % [str(extent), row.size(), options.size(), section.text])
		check(not trade.is_visible_in_tree(), "%s: the second key leaves while choosing" % str(extent))
		if row.is_empty(): return
		await tap_node(row[0] as Button)
		check(confirm.text == "이 파츠와 교체" and not confirm.disabled, "%s: the key names the part swap" % str(extent))
		var out_label := host.find_child("Exchange", true, false).get_node("Outgoing/Direction") as Label
		check(out_label.text == "뺄 파츠", "%s: the outgoing side speaks of a part (%s)" % [str(extent), out_label.text])
		await capture("v3_reward_exchange_pick")
		if extent == Vector2i(1920, 1080):
			await tap_node(host.find_child("Skip", true, false) as Button)
			check(host.find_child("city_reward_" + part, true, false) != null and c.s.phase == "reward", "back to the reward cards without taking anything")
			continue
		var outgoing := str(row[0].name).trim_prefix("part_replace_")
		await tap_node(confirm)
		check(c.is_equipped(part) and not c.is_equipped(outgoing) and c.s.parts.has(outgoing) and c.equipped_parts().size() == 5, "reward swap: %s mounted in place of %s, which is kept in storage" % [part, outgoing])
		check(str(c.s.phase) == "map", "the reward is resolved")
		var path := OS.get_user_data_dir().path_join("reward_exchange_save.json")
		var restored = preload("res://redesign/live_campaign.gd").new()
		check(c.save(path) == OK and restored.restore(path) and restored.is_equipped(part) and not restored.is_equipped(outgoing), "the swap survives a save")
	# 보관함에 두고 받기: the old path.
	var other = fresh()
	var stored: String = await elite_full(other)
	if stored.is_empty(): return
	root.size = Vector2i(1280, 800)
	await mount(other)
	await tap_node(host.find_child("city_reward_" + stored, true, false) as Button)
	var mounted: Array = other.equipped_parts()
	await tap_node(host.find_child("Trade", true, false) as Button)
	check(other.s.parts.has(stored) and not other.is_equipped(stored) and other.equipped_parts() == mounted and str(other.s.phase) == "map", "보관함에 두고 받기 stores the part and keeps the mounted set")
	var kept = preload("res://redesign/live_campaign.gd").new()
	var kept_path := OS.get_user_data_dir().path_join("reward_store_save.json")
	check(other.save(kept_path) == OK and kept.restore(kept_path) and kept.s.parts.has(stored) and not kept.is_equipped(stored), "the stored part survives a save")
	if is_instance_valid(host): host.free(); host = null

## Fill the five slots and win this region's first elite; the part reward that can swap in.
func elite_full(c) -> String:
	# The opening fight on a 1층 room the elite can be reached from (this seed's elite sits on the right).
	var starts: Array = c.current_nodes().filter(func(n): return int(n.floor) == 1 and str(n.kind) == "combat" and reaches_elite(c, n))
	if not check(not starts.is_empty(), "reward swap: a 1층 fight leads to the elite"): return ""
	c.s.floor = 0; c.s.node = -1; c.s.phase = "map"
	check(c.enter(int(starts[0].id)), "reward swap: the opening fight is entered")
	fight(c)
	c.reward("skip")
	if c.has_method("opening_supply_ready") and c.opening_supply_ready():
		c.open_field_shop()
		var options: Array = c.reward_options()
		if not options.is_empty(): c.reward(str(options[0]))
	for id in c.unowned_part_pool():
		if c.equipped_parts().size() >= 5: break
		if Content.DRIVE_PARTS.has(str(id)): continue
		c._acquire_part(str(id))
	if not check(c.equipped_parts().size() == 5, "reward swap: every slot is full"): return ""
	# Walk the real route (a save checks the path), as walk_to_shop does.
	if not check(walk_to_elite(c), "reward swap: an elite is reached on the map"): return ""
	fight(c)
	var parts: Array = c.part_rewards().filter(func(id): return not c.reward_part_exchange_options(str(id)).is_empty())
	check(str(c.s.phase) == "reward" and not parts.is_empty(), "reward swap: the elite offers a part that can swap in (%s)" % str(c.part_rewards()))
	return "" if parts.is_empty() else str(parts[0])

func tap_node(button: Button) -> void:
	if not check(button != null and button.is_visible_in_tree() and not button.disabled, "available " + (str(button.name) if button != null else "button")): return
	await settle()
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = point; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await settle()
