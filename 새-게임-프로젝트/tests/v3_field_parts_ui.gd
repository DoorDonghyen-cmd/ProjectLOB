extends SceneTree
## 일반 전투 파츠 (ammo_v3 10, 2026-12-01, 사용자 플레이 테스트 "파츠 등장 부분만 잘 조율하면 좋을 것 같아 —
## 생각보다 파츠 획득이 좀 적어진 느낌이라 인게임에서 파츠 효과 부분의 그 연출의 맛이 뒤에 나와서 아쉽기는 해").
## A fresh v3 run as the title starts it: the 1구역 2층 normal fight settles its credits and shows the
## region's part on the real reward screen; it is taken by touch, survives a save, and the region's
## next fight is credits only. A shop part bought first does not cancel it; 2구역's first fight offers
## a part again; a version-9 run keeps the old credit-only fights. Captures v3_field_part_*.png.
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

	# 1구역 2층: the part beside the settled credits, on the real reward screen.
	var c = fresh()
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
	var bought = fresh()
	await opening(bought)
	bought._acquire_part("reload_vent")
	check(fight_at(bought, 2) and not bought.opening_part_offer().is_empty(), "a part bought first still leaves the region's part (%s)" % bought.opening_part_offer())

	# 2구역: its first fight offers a part again, one that fits the main round.
	var later = fresh()
	await opening(later)
	later.s.region = 1
	check(fight_at(later, 1), "a 2구역 fight is won")
	var next_part: String = later.opening_part_offer()
	check(not next_part.is_empty() and Content.part_grade(next_part, later.model.s) != Content.PartsV3.EPIC and not Content.DRIVE_PARTS.has(next_part), "2구역's first fight offers a part, not an 에픽 or a drive (%s)" % next_part)

	# Version 9 runs keep the credit-only fights.
	var old = fresh(9)
	await opening(old)
	check(fight_at(old, 2) and old.opening_part_offer().is_empty() and bool(old.combat_credit_receipt().get("summary_only", false)), "a version-9 run keeps its credit-only fights")

	print("V3 FIELD PARTS UI COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
