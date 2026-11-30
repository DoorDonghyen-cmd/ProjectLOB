extends "res://tests/supply_live_ui.gd"
## 특수탄 손패 장전 (docs/direction/special-hand-loading.md, 1단계, 2026-11-27). Rules on real live
## runs (3 guns × first fights: bag split, empty slots, anchors/two-slot rounds, 완료, conservation
## through whole fights, save/restore mid-loading, older runs untouched) and the real screen (the
## title's new run turns it on; the loading panel, keys 1/Space, fill order, the guide after it).
const Map = preload("res://redesign/campaign_content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const FirstSteps = preload("res://redesign/campaign_hud/first_steps.gd")
const ModelScript = preload("res://redesign/model.gd")
const Content = preload("res://redesign/content.gd")

## `v3`: 탄환 v3 (the game's set since 2026-11-28); false = a hand run saved before v3 (v2 tables).
func hand_run(gun: String, seed_value: int, enable: bool = true, v3: bool = true):
	var c = load("res://redesign/live_campaign.gd").new()
	c.start(gun, seed_value, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	if enable: c.enable_special_hand(v3)
	while c.departure_pending(): c.advance_departure(false)
	return c

func enter_first(c) -> bool:
	var fights: Array = c.choices().filter(func(n): return n.kind == "combat")
	return not fights.is_empty() and c.enter(int(fights[0].id))

## The bag's rounds as they really are: neighbour-changed rounds counted as their basic round.
func resolved_rounds(s: Dictionary) -> Array:
	var rounds: Array = []
	for zone in ["magazine", "draw", "discard", "hand", "prepared", "held_front"]: rounds.append_array(s.get(zone, []))
	for entry in s.get("hand_changed", []):
		var at := rounds.find(str(entry.id))
		if at >= 0: rounds[at] = str(entry.original)
	return rounds

func specials(s: Dictionary) -> int:
	var total := 0
	for zone in ["special_draw", "special_discard", "special_hand"]: total += s.get(zone, []).size()
	total += s.get("load_slots", []).filter(func(x): return not str(x).is_empty() and str(x) != SpecialHand.SPAN).size()
	return total + resolved_rounds(s).filter(func(id): return not SpecialHand.is_basic(str(id))).size()

func basics(s: Dictionary) -> int:
	return resolved_rounds(s).filter(func(id): return SpecialHand.is_basic(str(id))).size()

## 이웃 효과: each early source changes the right neighbour, the rounds turn back after a swap, and a
## run saves and resumes with changed rounds in its magazine.
func check_neighbors() -> void:
	# 탄환 v3 (new runs): only a grown 탄두 extends — the round after it becomes the same 탄두; a grown
	# 장약 stays one slot and changes nothing.
	var v3_expect := {"bore_starter_g1": [[4, "bore"]], "pierce_p1_g1": [[4, "pierce"]], "arc_starter_g1": [[4, "arc"]], "push_g1": [[4, "push"]]}
	for card in ["charge_g1", "twin_g1", "brake_g1", "jam_g1"]:
		var v = hand_run("single", 53)
		check(SpecialHand.v3(v.model.s) and SpecialHand.footprint(v.model.s, card) == 1 and SpecialHand.neighbor_effects(card, v.model.s).is_empty(), "v3: grown 장약 %s stays one slot" % card)
	check_neighbor_table(v3_expect, true)
	# 손패 빌드 v2 (hand runs saved before v3): the neighbour effect is what growth gives (확장 = 성장,
	# 2026-11-28): every grown special's effect from the table.
	var expect := {"bore_starter_g1": [[4, "bore"]], "pierce_p1_g1": [[4, "pierce"]], "arc_starter_g1": [[4, "arc"]], "precise_p1_g1": [[4, "precise"]], "charge_g1": [[2, "_g1"]]}
	for source in SpecialHand.NEIGHBORS_V2:
		var grown_id: String = str(source) + "_g1"
		if ["bore", "pierce", "arc", "precise", "charge", "vent"].has(source) or not Content.AMMO.has(grown_id): continue
		expect[grown_id] = SpecialHand.NEIGHBORS_V2[source].map(func(e): return [3 + int(e.side), str(e.source) if e.has("source") else "_g1"])
	check_neighbor_table(expect, false)

func check_neighbor_table(expect: Dictionary, v3: bool) -> void:
	for card in expect:
		var c = hand_run("single", 53, true, v3)
		enter_first(c)
		var s: Dictionary = c.model.s
		# The other cards stay in the special pile (the bag stays whole); a card the bag lacks joins it.
		var pile: Array = s.special_draw + s.special_discard
		if pile.has(card): pile.erase(card)
		else: s.deck.append(card)
		s.special_draw = []; s.special_discard = pile; s.special_hand = [card]
		var plan: Array = []; plan.resize(c.model.capacity()); plan.fill("")
		s.load_slots = plan; s.hand_dealt_for = int(s.reloads)
		var before_basics := basics(s)
		SpecialHand.place(s, 0, 3)
		var shown: Array = SpecialHand.preview(s)
		SpecialHand.complete(s)
		for pair in expect[card]:
			var slot: int = pair[0]
			var round := str(s.magazine[slot])
			var ok: bool = round.ends_with(str(pair[1])) if str(pair[1]).begins_with("_") else Content.source_id(round) == str(pair[1])
			check(ok and not str(shown[slot].changed).is_empty(), "%s changes slot %d (%s), shown before 완료" % [card, slot + 1, round])
		check(not SpecialHand.neighbor_line(card, s).is_empty(), card + " says its neighbour effect on the hand card")
		check(basics(s) == before_basics and s.hand_changed.size() == expect[card].size(), card + " changed rounds are still the bag's basic rounds")
		# Mid-fight save with changed rounds in the magazine.
		var path := "user://special_hand_neighbor.json"
		var back = load("res://redesign/live_campaign.gd").new()
		check(c.save(path) == OK and back.restore(path) and back.model.s.hand_changed.size() == expect[card].size(), card + " saves and resumes with changed rounds")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		# Fire once, then swap: every changed round is a basic round again.
		s.fire_heat_trial.rounds = 1
		c.model.fire()
		if s.phase == "ready" and c.model.reload_magazine():
			var leftover: Array = []
			for zone in ["magazine", "draw", "discard", "hand"]:
				leftover.append_array(s.get(zone, []).filter(func(id): return not SpecialHand.is_basic(str(id)) or str(id).contains("_g")))
			check(leftover.is_empty() and s.get("hand_changed", []).is_empty(), card + " after a swap no changed round remains (%s)" % str(leftover))
			check(basics(s) == before_basics, card + " the bag keeps its basic rounds through firing and swapping")

## 손패 빌드 v2 (docs/direction/hand-build-v2.md): growth of the cards placed and seen, the parts that
## change the loading, the redesigned parts in a shot, 예약탄, the parts-aware 자동 배치, the 비상 탄창,
## and runs saved at v1 keeping the first rules.
func fresh_plan(c, hand: Array) -> Dictionary:
	var s: Dictionary = c.model.s
	var pile: Array = s.special_draw + s.special_discard
	for card in hand:
		if pile.has(card): pile.erase(card)
		else: s.deck.append(card)
	s.special_draw = []; s.special_discard = pile; s.special_hand = hand.duplicate()
	var plan: Array = []; plan.resize(c.model.capacity()); plan.fill("")
	s.load_slots = plan; s.hand_dealt_for = int(s.reloads); s.hand_offered_for = -1
	return s

func check_hand_build_v2() -> void:
	var HandBuild = load("res://redesign/hand_build.gd")
	# The v2 tables (connected sources, 증폭 시퀀서 on a grown 증폭탄): a hand run saved before 탄환 v3.
	var c = hand_run("single", 61, true, false)
	enter_first(c)
	var s: Dictionary = c.model.s
	check(int(s.special_hand_version) == 2 and SpecialHand.v2(s), "a new hand-loading run uses 손패 빌드 v2")
	s.equipped_parts = []
	check(SpecialHand.inserts(s) == 2 and SpecialHand.hand_size(s) == 3, "v2 1구역: 2 cards placed from 3")
	s.hand_region = SpecialHand.INSERT_REGION
	check(SpecialHand.inserts(s) == 3 and SpecialHand.hand_size(s) == 4, "v2 3구역: 3 cards placed from 4")
	s.equipped_parts = ["supply", "indexer"]
	check(SpecialHand.inserts(s) == 4 and SpecialHand.hand_size(s) == 6, "보조 장전대 +1 placed, 예약 급탄기 +1 seen")
	var capacity_with := int(c.model.capacity())
	s.equipped_parts = []
	check(int(c.model.capacity()) == capacity_with, "보조 장전대 adds no magazine slot")
	s.equipped_parts = ["support_link", "triad", "supply", "lens"]
	var active: Array = Content.active_parts(s)
	check(not active.has("support_link") and not active.has("triad") and not active.has("supply") and active.has("lens"), "redesigned parts leave the old rule, kept parts stay")
	check(str(Content.part_spec("triad", s).name) == "삼중 탄띠" and str(Content.part_spec("supply", s).value) == "놓는 수 +1", "the part cards show the v2 rule")
	s.hand_region = 0
	# 확장 = 성장: a base special takes one slot and changes nothing; grown, it takes two.
	s.equipped_parts = []
	fresh_plan(c, ["pierce_p1", "pierce_p1_g1"])
	check(SpecialHand.neighbor_effects("pierce_p1", s).is_empty() and SpecialHand.footprint(s, "pierce_p1") == 1 and SpecialHand.footprint(s, "pierce_p1_g1") == 2, "a base special takes 1 slot, grown it takes 2")
	check(SpecialHand.growth_line("pierce_p1", s).begins_with("성장하면 2칸") and SpecialHand.growth_line("pierce_p1_g1", s).is_empty(), "a base special says what growth gives")
	SpecialHand.place(s, 0, 1)
	check(Content.source_id(str(SpecialHand.preview(s)[2].round)) != "pierce", "a base 철갑탄 leaves the round after it alone")
	var last_slot: int = SpecialHand.slots(s).size() - 1
	check(not SpecialHand.block_reason(s, "pierce_p1_g1", last_slot).is_empty(), "a grown special needs room for its extension (not the last slot)")
	check(not SpecialHand.block_reason(s, "pierce_p1_g1", 0).is_empty(), "its extension slot must be empty (slot 2 holds a card)")
	check(SpecialHand.place(s, 0, 3) and SpecialHand.extension_owner(s, 4) == 3, "a grown 철갑탄 in slot 4 takes slot 5 as its extension")
	check(not SpecialHand.block_reason(s, "precise_p1", 4).is_empty() or SpecialHand.placed_count(s) >= SpecialHand.inserts(s), "no card goes into an extension slot")
	check(SpecialHand.unplace(s, 4) and SpecialHand.slots(s)[3] == "" and s.special_hand.has("pierce_p1_g1"), "taking back the extension slot takes back its card")
	SpecialHand.finish(s)
	# 확산 장전기: a grown 철갑탄 in slot 4 makes slots 5·6 철갑탄 (one rule: changes go to the rounds after).
	s.equipped_parts = ["compression_sink"]
	fresh_plan(c, ["pierce_p1_g1"])
	SpecialHand.place(s, 0, 3)
	var reach: Array = SpecialHand.preview(s)
	check([4, 5].all(func(i): return Content.source_id(str(reach[i].round)) == "pierce") and Content.source_id(str(reach[2].round)) != "pierce", "확산 장전기: the neighbour effect reaches one more round, after the card only (%s)" % str(reach.map(func(e): return e.round)))
	check(SpecialHand.NEIGHBORS_V2.values().all(func(list): return (list as Array).size() == 1), "one rule: every v2 neighbour effect works one way")
	check(SpecialHand.neighbor_line("pierce_p1_g1", s).contains("2발") and SpecialHand.footprint(s, "pierce_p1_g1") == 3, "the hand card says the longer reach (3 slots)")
	SpecialHand.finish(s)
	# 증폭 시퀀서: power effects +4.
	s.equipped_parts = ["sequencer"]
	fresh_plan(c, ["charge_g1"])
	SpecialHand.place(s, 0, 3)
	check(str(SpecialHand.preview(s)[2].round).ends_with("_g2"), "증폭 시퀀서: 증폭탄 raises the round before it by +4")
	SpecialHand.finish(s)
	# The redesigned parts in a shot.
	s.equipped_parts = ["support_link", "magazine_tail", "triad", "capacitor", "coil"]
	var after_special: Dictionary = HandBuild.shot(s, "basic_p2", {"last_attack": false, "recent_sources": []}, "pierce_p1")
	check(int(after_special.add) == HandBuild.SUPPORT_LINK, "보조 연동기: the round after a special +2")
	check(int(HandBuild.shot(s, "basic_p2", {"last_attack": false, "recent_sources": []}, "basic_p2").add) == 0, "보조 연동기: nothing after a basic round")
	var saved_magazine: Array = s.magazine.duplicate()
	s.magazine = []
	check(int(HandBuild.shot(s, "pierce_p1", {"last_attack": true, "recent_sources": []}, "").add) == HandBuild.TAIL_SPECIAL, "후미 지지대: the last attack +3 when it is a special")
	s.magazine = ["pierce_p2"]
	check(int(HandBuild.shot(s, "pierce_p1", {"last_attack": false, "recent_sources": ["pierce"]}, "").add) == HandBuild.STACK_BONUS, "삼중 탄띠: three 철갑탄 in the magazine +3 each")
	s.magazine = []
	check(int(HandBuild.shot(s, "arc", {"last_attack": false, "recent_sources": []}, "").add) == HandBuild.FAMILY_BONUS and int(HandBuild.shot(s, "bore", {"last_attack": false, "recent_sources": []}, "").add) == HandBuild.FAMILY_BONUS, "전이 축전기·열축전 코일: 전격·소이 +2")
	s.magazine = saved_magazine
	check(not HandBuild.engine_parts(s, "basic_p2", ["siege_drive"]).has("siege_drive") and HandBuild.engine_parts(s, "pierce_p1", ["siege_drive"]).has("siege_drive"), "돌파 구동핵: no multiplier on basic rounds")
	# Parts-aware 자동 배치: 제3 격발기 puts the strongest attack card in slot 3 with 증폭탄 before it.
	s.equipped_parts = ["third_striker"]
	var placed := fresh_plan(c, ["precise_p1", "charge", "cool"])
	SpecialHand.auto_place(placed)
	var auto: Array = SpecialHand.slots(placed).duplicate()
	check(str(auto[2]) == "precise_p1" and str(auto[1]) == "charge", "자동 배치 reads 제3 격발기 (%s)" % str(auto))
	SpecialHand.finish(s)
	s.equipped_parts = ["afterburner"]
	placed = fresh_plan(c, ["pierce_p1", "charge", "cool"])
	SpecialHand.auto_place(placed)
	auto = SpecialHand.slots(placed).duplicate()
	check(str(auto[auto.size() - 1]) == "pierce_p1" and str(auto[auto.size() - 2]) == "charge", "자동 배치 reads 후미 점화기 (%s)" % str(auto))
	SpecialHand.finish(s)
	# 예약탄: the next hand +1.
	var p = hand_run("single", 67)
	enter_first(p)
	var ps: Dictionary = p.model.s
	ps.equipped_parts = []
	fresh_plan(p, ["prepare"])
	SpecialHand.place(ps, 0, 0)
	SpecialHand.complete(ps)
	ps.fire_heat_trial.rounds = 1
	p.model.fire()
	check(int(ps.get("hand_bonus", 0)) == 1, "예약탄: the next loading hand +1 (%d)" % int(ps.get("hand_bonus", 0)))
	if ps.phase == "ready" and p.model.reload_magazine():
		var dealt: Array = SpecialHand.deal(ps, p.model.capacity())
		check(dealt.size() == 4 and int(ps.hand_bonus) == 0, "예약탄: the next hand deals 4 and the bonus is spent (%d)" % dealt.size())
	# 비상 탄창 picks from the special pile.
	var e = hand_run("single", 71)
	enter_first(e)
	var es: Dictionary = e.model.s
	es.tools = ["emergency_magazine"]
	var FieldTools = load("res://redesign/field_tools.gd")
	if check(not FieldTools.special_positions(es, Content).is_empty(), "비상 탄창: the special pile offers rounds"):
		SpecialHand.deal(es, e.model.capacity()); SpecialHand.auto_place(es); SpecialHand.complete(es)
		var pile_before: int = es.special_draw.size()
		var picks_now: Array = FieldTools.special_positions(es, Content)
		if not picks_now.is_empty():
			var fetched := str(es.special_draw[int(picks_now[0])])
			var used: bool = e.model.use_tool(0, [picks_now[0]])
			check(used and es.special_draw.size() == pile_before - 1 and es.magazine.has(fetched), "비상 탄창: the picked special joins the magazine from the special pile")
	# A run saved at v1 keeps the first rules.
	var v1 = hand_run("single", 73)
	enter_first(v1)
	var vs: Dictionary = v1.model.s
	vs.special_hand_version = 1
	vs.equipped_parts = ["supply"]
	check(SpecialHand.inserts(vs) == 2 and SpecialHand.hand_size(vs) == 3 and Content.active_parts(vs).has("supply"), "a v1 run keeps 2 from 3 and the old parts")
	fresh_plan(v1, ["precise_p1"])
	SpecialHand.place(vs, 0, 3)
	check(str(SpecialHand.preview(vs)[4].round).ends_with("_g1"), "a v1 run keeps 연타탄's +2 neighbour")
	# 탄띠 grows by region: 8 · 10 · 12 (max).
	check(SpecialHand.pile_capacity(0) == 8 and SpecialHand.pile_capacity(1) == 10 and SpecialHand.pile_capacity(2) == 12 and SpecialHand.pile_capacity(5) == 12, "탄띠 8 → 10 → 12 by region")
	var room = hand_run("single", 83)
	room.s.region = 1
	check(room.special_capacity() == 10 and room.can_acquire_ammo("pierce_p1"), "the 2구역 탄띠 has room for two more")
	room.s.region = 0
	# The opening package trades owned specials, not basic rounds: the pile and the basics keep their size.
	var package: Array = room.opening_ammo_package("pierce_p1")
	if not package.is_empty():
		var before_specials: int = room.model.special_count()
		var swapped: Array = room.deck_with_opening_package("pierce_p1")
		var specials_after := swapped.filter(func(id): return not SpecialHand.is_basic(str(id))).size()
		var basics_after := swapped.filter(func(id): return SpecialHand.is_basic(str(id))).size()
		check(not swapped.is_empty() and specials_after == before_specials and basics_after == room.model.carried(), "the opening package swaps owned specials (%d specials, %d basics)" % [specials_after, basics_after])
		check(package.all(func(id): return swapped.count(id) >= package.count(id)), "the opening package's rounds are in the bag")

## Real mouse drag (2026-11-27, 사용자: "드래그 앤 드랍도 지원이 되어야 할 것 같아"): press on one
## control, move past the drag threshold in steps, release on another — the viewport's own drag path.
func screen_point(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)

func drag(from: Control, to: Control, shot: String = "") -> void:
	var start := screen_point(from)
	var end := screen_point(to)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT; press.pressed = true; press.position = start; press.global_position = start
	root.push_input(press, true)
	await process_frame
	var last := start
	for step in range(1, 9):
		var point := start.lerp(end, step / 8.0)
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT; motion.position = point; motion.global_position = point; motion.relative = point - last
		root.push_input(motion, true)
		last = point
		await process_frame
	if not shot.is_empty():
		await process_frame
		root.get_texture().get_image().save_png(output.path_join(shot))
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT; release.pressed = false; release.position = end; release.global_position = end
	root.push_input(release, true)
	await process_frame
	if not shot.is_empty():
		# The landing and the neighbours turning over, a few frames after the release.
		var waited := Time.get_ticks_msec()
		while Time.get_ticks_msec() - waited < 140: await process_frame
		root.get_texture().get_image().save_png(output.path_join(shot.replace("dragging", "landing")))
	await settle()

func loading_panel() -> Node:
	return host.find_child("HandLoading", true, false)

func check_drag_and_layout() -> void:
	# A v2 run in the 3구역 with position and neighbour parts: five cards, three placed.
	for extent in [Vector2i(1920, 1080), Vector2i(1280, 800)]:
		root.size = extent
		var c3 = hand_run("single", 79)
		enter_first(c3)
		var s3: Dictionary = c3.model.s
		s3.hand_region = SpecialHand.INSERT_REGION
		s3.equipped_parts = ["third_striker", "compression_sink", "indexer"]
		# A grown 철갑 탄두 leads the hand: it extends (two slots, three with 확산 장전기).
		s3.deck.append("pierce_p1_g1")
		s3.special_draw.push_front("pierce_p1_g1")
		host.campaign = c3
		host.model = c3.model; host.page = "run"; host.redraw()
		await settle(); await settle()
		var hud = host.campaign_hud
		var tag := "%dx%d" % [extent.x, extent.y]
		if not check(hud.hand_loading_open(), tag + " the loading opens for the 3구역 hand"): continue
		var dealt: Array = s3.special_hand.duplicate()
		check(dealt.size() == 5, tag + " 3구역 + 예약 급탄기: five cards (%d)" % dealt.size())
		var panel := loading_panel()
		# The rack rises and the cards are dealt one by one: wait for the motion to settle.
		var opened_at := Time.get_ticks_msec()
		while panel != null and panel.animating() and Time.get_ticks_msec() - opened_at < 4000: await process_frame
		check(panel != null and not panel.animating(), tag + " the opening motion settles")
		var tray := host.find_child("HandTray", true, false) as Control
		var slot0 := host.find_child("Slot_0", true, false) as Control
		var round0 := hud.node("Round0") as Control
		check(tray != null and slot0 != null and round0 != null and screen_point(slot0).distance_to(screen_point(round0)) < 3.0, tag + " the slots sit on the console's own magazine row (%s / %s)" % [str(screen_point(slot0)) if slot0 != null else "-", str(screen_point(round0)) if round0 != null else "-"])
		check(tray.get_global_rect().end.y <= slot0.get_global_rect().position.y + 1.0 and tray.get_global_rect().position.y >= 0.0, tag + " the hand tray sits just above the magazine row, on screen")
		# 아트 마감 1번 (2026-11-30): the rack opens past the hero; its key legend sits under the feet.
		var hero: Rect2 = panel.hero_rect()
		var keys := host.find_child("HandKeys", true, false) as Control
		# A v2 hand led by a three-slot grown card is wider than the room past the hero at 1920: there the
		# rack keeps the magazine's left end (cards never overlap), only because it cannot fit.
		var rack_box := Rect2(tray.position, tray.size)
		var clear: bool = hero.size.x >= 4 and keys != null and not rack_box.intersects(hero) and not Rect2(keys.position, keys.size).intersects(hero) and not Rect2(keys.position, keys.size).intersects(rack_box)
		var too_wide: bool = keys == null and hero.end.x + 8.0 + rack_box.size.x > panel._action_rect("Cool", 0).position.x - 4.0
		check(clear or too_wide, tag + " the rack and its key plate leave the hero in sight, or the cards cannot fit past the hero (%s / %s)" % [str(hero), str(rack_box)])
		if extent.x == 1280: check(clear, tag + " the five cards fit past the hero")
		if keys != null:
			var under: Array = []
			for found in hud.find_children("*", "BaseButton", true, false):
				var button := found as BaseButton
				# The loading fades the console's own magazine line (COVERED): only what is still seen counts.
				var alpha := 1.0
				var up: Node = button
				while up != null and up is CanvasItem:
					alpha *= (up as CanvasItem).modulate.a
					up = up.get_parent()
				if alpha > 0.05 and button.is_visible_in_tree() and button.get_global_rect().intersects(keys.get_global_rect()): under.append("%s<%s" % [str(button.name), str(button.get_parent().name)])
			check(under.is_empty(), tag + " the key plate covers no console button %s" % str(under))
		var cards_inside := true
		for i in range(dealt.size()):
			var card := host.find_child("Hand_%d" % i, true, false) as Control
			if card == null or not tray.get_global_rect().grow(1).encloses(card.get_global_rect()): cards_inside = false
		check(cards_inside, tag + " every hand card fits inside the tray")
		var fire := host.find_child("HandDone", true, false) as Control
		check(fire != null and fire.get_global_rect().intersects(hud.node("Fire").get_global_rect()) and host.find_child("HandFire", true, false) == null, tag + " 장전 완료 takes the console's fire key; no load-and-fire key")
		check(str(panel.part_tags(SpecialHand.slots(s3).size()).get(2, [""])[0]) == "×3", tag + " slot 3 carries the 제3 격발기 mark")
		var grown_card := host.find_child("Hand_0", true, false) as Control
		check(grown_card != null and grown_card.size.x > (host.find_child("Hand_1", true, false) as Control).size.x * 2.5, tag + " a grown card is as wide as the slots it takes")
		root.get_texture().get_image().save_png(output.path_join("hand_loading_%s_open.png" % tag))
		# Drag card 1 onto slot 4: the slot shows the result before the release, then holds the card.
		var card1 := host.find_child("Hand_0", true, false) as Control
		var slot3 := host.find_child("Slot_3", true, false) as Control
		var first_card := str(dealt[0])
		await drag(card1, slot3, "hand_loading_%s_dragging.png" % tag)
		check(str(SpecialHand.slots(s3)[3]) == first_card, tag + " a card dragged onto slot 4 sits there (%s)" % str(SpecialHand.slots(s3)))
		var placed_chip := host.find_child("Placed_3", true, false) as Control
		check(placed_chip != null and placed_chip.get_global_rect().end.x > (host.find_child("Slot_5", true, false) as Control).get_global_rect().position.x, tag + " the placed grown card covers its extension slots")
		# Drag the placed card to slot 1 (it takes slots 1~3 with its extension).
		await drag(host.find_child("Slot_3", true, false) as Control, host.find_child("Slot_0", true, false) as Control)
		check(str(SpecialHand.slots(s3)[0]) == first_card and str(SpecialHand.slots(s3)[3]).is_empty(), tag + " a placed card drags to another slot")
		# Drag it back to the tray, holding it by its extension slot.
		await drag(host.find_child("Slot_2", true, false) as Control, host.find_child("HandTray", true, false) as Control)
		check(SpecialHand.placed_count(s3) == 0 and s3.special_hand.has(first_card), tag + " a placed card dragged to the tray returns to the hand")
		# A blocked drop leaves the plan unchanged: fill the limit, then drag one more.
		await tap("HandAuto")
		var auto_at := Time.get_ticks_msec()
		while panel.animating() and Time.get_ticks_msec() - auto_at < 3000: await process_frame
		var planned: Array = SpecialHand.slots(s3).duplicate()
		check(SpecialHand.placed_count(s3) == SpecialHand.inserts(s3), tag + " 자동 배치 fills the three this magazine takes")
		var spare := host.find_child("Hand_0", true, false) as Control
		var open_slot := -1
		for i in range(planned.size()):
			if str(planned[i]).is_empty(): open_slot = i; break
		if spare != null and open_slot >= 0:
			await drag(spare, host.find_child("Slot_%d" % open_slot, true, false) as Control)
			check(SpecialHand.slots(s3) == planned, tag + " a drop past the limit changes nothing")
		var blocked_at := Time.get_ticks_msec()
		while panel.animating() and Time.get_ticks_msec() - blocked_at < 3000: await process_frame
		root.get_texture().get_image().save_png(output.path_join("hand_loading_%s_planned.png" % tag))
		await tap("HandDone")
		var waited := Time.get_ticks_msec()
		while (hud.hand_filling or hud.hand_loading_open()) and Time.get_ticks_msec() - waited < 8000: await process_frame
		check(not hud.hand_loading_open() and s3.magazine.size() == c3.model.capacity(), tag + " 장전 완료 loads the planned magazine")
		var strip := hud.node("PartStrip") as CanvasItem
		check(strip != null and strip.modulate.a > 0.99, tag + " the equipped-part row returns once the loading closes")

## 탄띠 view (ui/special_belt_view.gd): loops for the capacity, the incoming ghost, the outgoing mark,
## and the reward screen's two cases (room left, full belt) as captures.
func check_belt_view() -> void:
	var Belt = load("res://redesign/ui/special_belt_view.gd")
	root.size = Vector2i(1280, 800)
	var deck: Array = ["pierce_p1", "pierce_p1", "precise_p1", "precise_p1_g1", "charge", "push", "bore_starter", "arc_starter", "basic_p2", "basic_p2"]
	var frame := ColorRect.new()
	frame.color = Color("0d130c")
	frame.size = Vector2(1280, 800)
	root.add_child(frame)
	var room = Belt.new()
	room.setup(deck, 10, "arc")
	room.position = Vector2(40, 40)
	frame.add_child(room)
	var full = Belt.new()
	full.setup(deck, 8, "arc", "push")
	full.position = Vector2(40, 90)
	frame.add_child(full)
	await settle()
	check(room.rounds.size() == 8 and room.capacity == 10 and room.custom_minimum_size.x > full.custom_minimum_size.x, "탄띠 view: 8 specials in 10 loops (basic rounds are not on the belt)")
	check(room._label() == "특수탄 8/10" and full._label() == "특수탄 8/8" and room.tooltip_text.begins_with("가진 특수탄 8장 / 최대 10장"), "the view says what it counts: 특수탄 n/최대")
	root.get_texture().get_image().save_png(output.path_join("belt_view.png"))
	frame.queue_free()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	# Rules on real fights.
	for gun in ["single", "amplifier", "deadbolt"]:
		var c = hand_run(gun, 731042)
		var deck: Array = c.model.s.deck
		var special_count: int = deck.filter(func(id): return not SpecialHand.is_basic(str(id))).size()
		check(deck.filter(func(id): return SpecialHand.is_basic(str(id))).size() >= 14, gun + " bag carries at least 14 basic rounds")
		check(c.model.carried() == deck.size() - special_count and c.model.special_count() == special_count and c.model.deck_limit() == ModelScript.Reserve.limit(c.model.s), gun + " only basic rounds count against the carry limit")
		# 탄띠 (2026-11-28): the 1구역 pile holds 8 specials — full from the start, a new one replaces one.
		check(c.special_capacity() == SpecialHand.PILE_START and c.model.special_count() == SpecialHand.PILE_START, gun + " the 탄띠 starts full (%d/%d)" % [c.model.special_count(), c.special_capacity()])
		var a_special: String = str(deck.filter(func(id): return not SpecialHand.is_basic(str(id)))[0])
		var a_basic: String = str(deck.filter(func(id): return SpecialHand.is_basic(str(id)))[0])
		check(not c.can_acquire_ammo("arc") and c.can_acquire_ammo("arc", a_special) and not c.can_acquire_ammo("arc", a_basic), gun + " a full 탄띠 takes a special only in place of a special (%s, %s)" % [str(c.can_acquire_ammo("arc", a_special)), a_special])
		check(c.can_acquire_ammo(a_basic) or c.model.carried() >= c.model.deck_limit(), gun + " basic rounds keep their own carry limit")
		if not check(enter_first(c), gun + " first fight entered"): continue
		var s: Dictionary = c.model.s
		check(s.magazine.all(func(id): return SpecialHand.is_basic(str(id))), gun + " the opening magazine holds basic rounds only")
		check(s.magazine.size() == c.model.capacity(), gun + " the opening magazine is full (%d/%d)" % [s.magazine.size(), c.model.capacity()])
		check(s.special_draw.size() == special_count and SpecialHand.pending(s), gun + " the run's specials form the special pile, loading waits")
		var total_specials := specials(s)
		var total_basics := basics(s)
		var hand: Array = SpecialHand.deal(s, c.model.capacity())
		check(hand.size() == 3 and SpecialHand.slots(s).size() == c.model.capacity(), gun + " three cards, one empty slot per magazine slot")
		var before: Array = s.magazine.duplicate()
		check(SpecialHand.place(s, 0, 4) and s.magazine == before, gun + " planning changes nothing in the fight")
		check(SpecialHand.unplace(s, 4) and s.special_hand.size() == 3, gun + " a planned card comes back")
		var first := str(s.special_hand[0])
		check(SpecialHand.place(s, 0, 4) and SpecialHand.place(s, 0, 1), gun + " two cards planned")
		check(not SpecialHand.place(s, 0, 6), gun + " two per magazine")
		var plan_before: Array = SpecialHand.slots(s).duplicate()
		var mag_before: Array = s.magazine.duplicate()
		check(SpecialHand.complete(s) and not SpecialHand.pending(s), gun + " 완료 loads")
		if s.magazine.size() <= 4: print("DIAG %s plan=%s before=%s after=%s cap=%d" % [gun, plan_before, mag_before, s.magazine, c.model.capacity()])
		check(s.magazine.size() > 4 and str(s.magazine[4]) == first, gun + " the planned card sits in slot 5")
		check(s.magazine.size() == c.model.capacity(), gun + " after 완료 the magazine is full (%d/%d)" % [s.magazine.size(), c.model.capacity()])
		var changed_specials: int = s.get("hand_changed", []).filter(func(e): return not SpecialHand.is_basic(str(e.id))).size()
		check(s.magazine.size() <= c.model.capacity() and s.magazine.filter(func(id): return not SpecialHand.is_basic(str(id))).size() - changed_specials == 2, gun + " the magazine is the plan (2 cards, changed neighbours) filled with basic rounds")
		check(specials(s) == total_specials and basics(s) == total_basics, gun + " no round created or lost by loading")
		for step in range(200):
			if s.phase != "ready": break
			if SpecialHand.pending(s):
				if not s.magazine.all(func(id): return SpecialHand.is_basic(str(id))):
					check(false, gun + " a fresh magazine holds basic rounds only (step %d)" % step); break
				SpecialHand.deal(s, c.model.capacity()); SpecialHand.auto_place(s); SpecialHand.complete(s); continue
			s.fire_heat_trial.rounds = 99
			if not c.model.fire(): c.model.reload_magazine()
			if specials(s) != total_specials:
				check(false, gun + " specials conserved through the fight (step %d: %d)" % [step, specials(s)]); break
		check(s.phase in ["reward", "won", "lost"], gun + " fight ends (%s)" % s.phase)
		check(s.get("hand_log", []).size() >= 2, gun + " loading was played")
		# The loop asked for whole-magazine volleys; a saved state keeps an ordinary volley choice.
		s.fire_heat_trial.rounds = 1
		c.sync_combat()
		var after_path := "user://special_hand_after_%s.json" % gun
		var resumed = load("res://redesign/live_campaign.gd").new()
		check(c.save(after_path) == OK and resumed.restore(after_path), gun + " a finished fight saves and resumes (%s)" % c.s.phase)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(after_path))
	check_neighbors()
	check_hand_build_v2()
	# Anchors and two-slot rounds.
	var a = hand_run("single", 17)
	enter_first(a)
	var sa: Dictionary = a.model.s
	SpecialHand.deal(sa, a.model.capacity())
	sa.special_hand = ["cool_c", "push_c", "pierce_p1_c"]
	check(not SpecialHand.block_reason(sa, "cool_c", 3).is_empty() and SpecialHand.block_reason(sa, "cool_c", 0).is_empty(), "a first-slot round goes only into slot 1")
	var last := SpecialHand.slots(sa).size() - 1
	check(not SpecialHand.block_reason(sa, "push_c", 2).is_empty() and SpecialHand.block_reason(sa, "push_c", last).is_empty(), "a last-slot round goes only into the last slot")
	if Content.slot_cost("pierce_p1_c") == 2:
		check(not SpecialHand.block_reason(sa, "pierce_p1_c", last).is_empty(), "a two-slot round needs two empty slots")
		check(SpecialHand.place(sa, 2, 2) and str(SpecialHand.slots(sa)[3]) == SpecialHand.SPAN, "a two-slot round takes the next slot too")
		check(SpecialHand.unplace(sa, 3) and str(SpecialHand.slots(sa)[2]).is_empty(), "taking either half back frees both")
	# A run whose whole special pile is in hand: placing every card still leaves 완료 working.
	var few = hand_run("single", 41)
	enter_first(few)
	var sf: Dictionary = few.model.s
	sf.special_draw = []; sf.special_discard = []; sf.special_hand = ["pierce_p1", "bore_starter"]
	var empty_plan: Array = []; empty_plan.resize(few.model.capacity()); empty_plan.fill("")
	sf.load_slots = empty_plan; sf.hand_dealt_for = int(sf.reloads)
	check(SpecialHand.place(sf, 0, 2) and SpecialHand.place(sf, 0, 5) and SpecialHand.pending(sf), "every card placed: the loading stays open")
	check(SpecialHand.complete(sf) and str(sf.magazine[2]) == "pierce_p1" and str(sf.magazine[5]) == "bore_starter", "every card placed: 완료 puts both in")
	# Save and restore in the middle of a loading.
	var r = hand_run("single", 29)
	enter_first(r)
	SpecialHand.deal(r.model.s, r.model.capacity())
	SpecialHand.place(r.model.s, 0, 2)
	var hand_before: Array = r.model.s.special_hand.duplicate()
	var save_path := "user://special_hand_check.json"
	check(r.save(save_path) == OK, "a run saves in the middle of a loading")
	var back = load("res://redesign/live_campaign.gd").new()
	check(back.restore(save_path) and SpecialHand.pending(back.model.s), "restored: the loading is still open")
	check(back.model.s.special_hand == hand_before and not str(SpecialHand.slots(back.model.s)[2]).is_empty(), "restored: same hand and plan")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	# Older runs keep automatic loading.
	var old = hand_run("single", 731042, false)
	enter_first(old)
	check(not SpecialHand.enabled(old.model.s) and not SpecialHand.pending(old.model.s), "a run without hand loading never waits")
	check(old.model.s.magazine.any(func(id): return not SpecialHand.is_basic(str(id))), "a run without hand loading keeps specials in its magazine")
	# The real screen: the title's new run, then the first fight.
	root.size = Vector2i(1920, 1080)
	if is_instance_valid(host): host.free()
	# A save left by an earlier run would make 새 원정 ask before overwriting it.
	if FileAccess.file_exists(Campaign.SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(Campaign.SAVE))
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	await tap("new_run_setup"); await tap("weapon_select_single"); await tap("outfit_select_work"); await tap("start_single")
	check(host.campaign != null and host.campaign.special_hand_enabled(), "a new run from the title loads specials by hand")
	var c2 = host.campaign
	while c2.departure_pending(): c2.advance_departure(false)
	enter_first(c2)
	FirstSteps.in_tests = true
	host.preferences.data.first_steps_done = false
	host.preferences.data.hints = true
	host.model = c2.model; host.page = "run"; host.redraw()
	await settle(); await settle()
	var hud = host.campaign_hud
	var layer: Node = host.find_child("HandLoadingLayer", true, false)
	check(layer != null and hud.hand_loading_open(), "the first magazine opens the loading panel")
	check(is_equal_approx((hud.node("RoundRow") as CanvasItem).modulate.a, 0.0), "the magazine row is empty while loading")
	check(host.find_child("FirstStepsLayer", true, false) == null, "the first-fight guide waits for the loading")
	root.get_texture().get_image().save_png(output.path_join("special_hand_panel.png"))
	var shots := int(c2.model.s.shots)
	hud.node("Fire").pressed.emit(); await settle()
	check(int(c2.model.s.shots) == shots, "the fire button waits while loading")
	var dealt: Array = c2.model.s.special_hand.duplicate()
	for pressed in [true, false]:
		var k := InputEventKey.new(); k.keycode = KEY_1; k.pressed = pressed
		Input.parse_input_event(k); await process_frame
	await settle()
	check(str(SpecialHand.slots(c2.model.s)[0]) == str(dealt[0]), "key 1 puts card 1 in the first slot")
	root.get_texture().get_image().save_png(output.path_join("special_hand_planned.png"))
	for pressed in [true, false]:
		var space := InputEventKey.new(); space.keycode = KEY_SPACE; space.pressed = pressed
		Input.parse_input_event(space); await process_frame
	var waited := Time.get_ticks_msec()
	while (hud.hand_filling or hud.hand_loading_open()) and Time.get_ticks_msec() - waited < 8000: await process_frame
	await settle()
	if not check(not hud.hand_loading_open() and str(c2.model.s.magazine[0]) == str(dealt[0]), "Space completes the loading with the card in slot 1"):
		print("DIAG open=%s mag=%s dealt=%s log=%s shots=%d phase=%s" % [hud.hand_loading_open(), c2.model.s.magazine, dealt, c2.model.s.get("hand_log", []), int(c2.model.s.shots), c2.model.s.phase])
	check(range(c2.model.s.magazine.size()).all(func(i): return is_equal_approx((hud.node("Round%d" % i) as CanvasItem).modulate.a, 1.0)), "basic rounds filled the other slots")
	# 2026-11-28 (사용자: "장전 후 발사 하는 스텝으로"): loading never fires; the fire step comes next.
	check(int(c2.model.s.shots) == shots and c2.model.s.magazine.size() == c2.model.capacity(), "장전 완료 does not fire: the magazine waits for the fire step")
	check(host.find_child("FirstStepsLayer", true, false) != null, "the first-fight guide starts after the loading")
	# The console tells a neighbour-changed round from a placed card (2026-11-27, 사용자: "특수탄 1개를
	# 장착 시키면 2칸 장착 되는데 맞는거야?").
	var marked := 0
	var flags: Array = SpecialHand.changed_flags(c2.model.s)
	for i in range(c2.model.s.magazine.size()):
		var mark: Node = hud.node("Face%d" % i).get_node_or_null("SpecialMark") if hud.node("Face%d" % i) != null else null
		if mark != null and (mark as CanvasItem).visible and bool(mark.get("changed")): marked += 1
		if mark != null and bool(mark.get("changed")) != bool(flags[i]): marked = -99
	check(marked == c2.model.s.get("hand_changed", []).size(), "the console marks the changed rounds, and only them (%d / %d)" % [marked, c2.model.s.get("hand_changed", []).size()])
	root.get_texture().get_image().save_png(output.path_join("special_hand_after.png"))
	await check_drag_and_layout()
	await check_belt_view()
	FirstSteps.in_tests = false
	print("SPECIAL HAND UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
