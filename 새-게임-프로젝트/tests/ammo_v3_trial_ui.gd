extends SceneTree
## 탄환 v3 비교판 (2026-11-28, docs/direction/ammo-v3-design.md): the 장약 rules on real 1구역 fights
## (연타 +1 hit each, 조준 the second enemy, 장약 stacking on one attack, a grown 장약 lasting two
## attacks, grown 탄두 taking two slots, the live mode untouched) and the real preview — setup, the
## production combat screen with the loading panel, a fight played to its end with the outcome line.
## Captures ammo_v3_*.png. Isolated user data only.
const Preview = preload("res://redesign/samples/ammo_v3_trial/preview.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")
const Content = preload("res://redesign/content.gd")
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
const Readability = preload("res://redesign/readability.gd")
var checks := 0
var failures: Array = []
var output := ""
var host: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)
	return ok

func settle() -> void:
	for i in range(8): await process_frame
	await RenderingServer.frame_post_draw

func tap(id: String) -> void:
	var button := host.find_child(id, true, false) as Control
	if not check(button != null and button.is_visible_in_tree(), "available " + id): return
	await settle()
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = point; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await settle()

## A v3 fight with a fixed plan for the first magazine: `cards` into slots 0, 1, … in order.
func planned(cards: Array, gun: String = "single", fight: int = 0):
	var c = Preview.build_fight(gun, fight, 0)
	if c == null: return null
	var s: Dictionary = c.model.s
	# More than two cards: the 3구역's three placements.
	if cards.size() > 2: s.hand_region = SpecialHand.INSERT_REGION
	var pile: Array = s.special_draw + s.special_discard
	for card in cards:
		if pile.has(card): pile.erase(card)
		else: s.deck.append(card)
	s.special_draw = pile; s.special_discard = []; s.special_hand = cards.duplicate()
	var plan: Array = []; plan.resize(c.model.capacity()); plan.fill("")
	s.load_slots = plan; s.hand_dealt_for = int(s.reloads); s.hand_offered_for = -1
	var slot := 0
	for i in range(cards.size()):
		if not SpecialHand.place(s, 0, slot): return null
		slot += SpecialHand.footprint(s, str(cards[i]))
	SpecialHand.complete(s)
	# Sturdy enemies: a hit count is never cut short by a kill.
	for e in s.enemies:
		e.hp = 999
		if e.has("max_hp"): e.max_hp = 999
	return c

## Fire `rounds` rounds of the first magazine; the attack results in firing order.
func fire_results(c, rounds: int) -> Array:
	var s: Dictionary = c.model.s
	var results: Array = []
	# A volley may stop early (the gun's pulse, heat): keep firing the same magazine.
	for attempt in range(6):
		if results.size() >= rounds or s.phase != "ready" or s.magazine.is_empty(): break
		s.fire_heat_trial.rounds = rounds - results.size()
		if not c.model.fire(): break
		results.append_array(s.history.back().detail.get("results", []))
	return results

## The first round with `id` among the results, or {}.
func shot_of(results: Array, id: String) -> Dictionary:
	for r in results:
		if str(r.get("id", "")) == id: return r
	return {}

## A planned fight whose state carries one 계열 숙련.
func mastered(cards: Array, card: String, branch: String, level: int = 1):
	var c = planned(cards)
	if c != null: c.model.s.v3_mastery = {card: {"branch": branch, "level": level}}
	return c

## 계열 숙련 (관문, 2026-11-28): gate options, the state, every branch on the real resolver.
func check_mastery(hs: Dictionary) -> void:
	var Gates = load("res://redesign/gate_upgrades.gd")
	var st: Dictionary = hs.duplicate(true)
	st.erase("v3_mastery")
	var options: Array = AmmoV3.mastery_options(st, Content.AMMO)
	check(options.size() == 4 and options.has("v3m_pierce_a") and options.has("v3m_pierce_b") and Gates.options(st).has("v3m_pierce_a") and not Gates.options(st).has("mastery") and not Gates.options(st).has("mastery_support"), "gate: the two most held families with both branches replace 탄종·보조 숙련 (%s)" % str(options))
	check(AmmoV3.add_mastery(st, "v3m_pierce_b", Content.AMMO) and AmmoV3.mastery_level(st, "pierce", "b") == 1 and AmmoV3.mastery_options(st, Content.AMMO).has("v3m_pierce") and not AmmoV3.mastery_options(st, Content.AMMO).has("v3m_pierce_a"), "first pick sets the branch, then one 강화 card")
	AmmoV3.add_mastery(st, "v3m_pierce", Content.AMMO); AmmoV3.add_mastery(st, "v3m_pierce", Content.AMMO)
	check(AmmoV3.mastery_level(st, "pierce", "b") == AmmoV3.MASTERY_LIMIT and not AmmoV3.mastery_options(st, Content.AMMO).any(func(id): return str(id).begins_with("v3m_pierce")) and not AmmoV3.add_mastery(st, "v3m_pierce", Content.AMMO), "mastery stops at Lv3 and leaves the gate")
	check(Gates.name_of("v3m_arc_b", st) == "전격 · 과전류" and Gates.summary("v3m_pierce", st, true) == "Lv3 → Lv4" and not Gates.description("v3m_arc_a", st).is_empty() and Gates.active_summary(st).contains("관통 파괴 Lv3"), "gate card text")
	var plain: Dictionary = hs.duplicate(true)
	plain.erase("v3m_mastery")
	plain.erase("v3_mastery")
	var with := func(card: String, branch: String) -> Dictionary:
		var copy: Dictionary = plain.duplicate(true)
		copy.v3_mastery = {card: {"branch": branch, "level": 1}}
		return copy
	check(Content.burn_amount("bore", with.call("bore", "a")) == Content.burn_amount("bore", plain) + 1 and Content.burn_damage(with.call("bore", "b")) == Content.burn_damage(plain) + 1, "소이 지속 +1행동 · 맹렬 +1")
	check(Content.arc_target_bonus(with.call("arc", "a")) == Content.arc_target_bonus(plain) + 1 and Content.effect_value("arc", with.call("arc", "b")) == Content.effect_value("arc", plain) + 2, "전격 연쇄 +1명 · 과전류 +2")
	check(Content.effect_value("push", with.call("push", "a")) == Content.effect_value("push", plain) + 1 and Content.push_budget(with.call("push", "a")) == Content.push_budget(plain) + 1 and Content.effect_value("charge", with.call("charge", "a")) == Content.effect_value("charge", plain) + 2, "충격 밀어내기 +1m · 증폭 증강 +2")
	# On the resolver.
	var c = mastered(["pierce"], "pierce", "b")
	if check(c != null, "파괴 plan loads"):
		c.model.s.enemies[c.model.target_index()].def = 2
		var shot := shot_of(fire_results(c, 2), "pierce")
		check(str(shot.get("text", "")).contains("파괴 +2"), "관통 파괴: +2 on an armored target (%s)" % str(shot.get("text", "")))
		# 숙련 공통 (ammo_v3 9): Lv1 adds +2 per hit to the family's 탄두 on top of the branch.
		check(str(shot.get("text", "")).contains("숙련 +%d" % AmmoV3.MASTERY_DAMAGE_STEP) and AmmoV3.mastery_total({"ammo_v3": AmmoV3.MASTERY_DAMAGE_VERSION - 1, "v3_mastery": {"pierce": {"branch": "b", "level": 1}}}, "pierce") == 0, "숙련 공통: +2 per hit per level, from version 9 (%s)" % str(shot.get("text", "")))
	c = mastered(["pierce"], "pierce", "a", 3)
	if check(c != null, "꿰뚫기 plan loads"):
		var shot := shot_of(fire_results(c, 2), "pierce")
		check(shot.get("secondary", []).any(func(x): return str(x.get("kind", "")) == "pierce_through" and int(x.get("damage", 0)) > 0), "관통 꿰뚫기: the enemy behind is hit (%s)" % str(shot.get("text", "")))
	c = mastered(["pierce"], "jam", "b")
	if check(c != null, "약점 plan loads"):
		c.model.s.enemies[c.model.target_index()].jammed = 2
		var shot := shot_of(fire_results(c, 2), "pierce")
		check(str(shot.get("text", "")).contains("약점 +2"), "차단 약점: +2 on a blocked enemy (%s)" % str(shot.get("text", "")))
	c = mastered(["charge", "pierce"], "charge", "b")
	if check(c != null, "집중 plan loads"):
		var shot := shot_of(fire_results(c, 3), "pierce")
		check(str(shot.get("text", "")).contains("집중 ×1.25"), "증폭 집중: the boosted attack ×1.25 (%s)" % str(shot.get("text", "")))
	c = mastered(["twin", "pierce_p1"], "twin", "a")
	if check(c != null, "연사 plan loads"):
		var shot := shot_of(fire_results(c, 2), "pierce_p1")
		check(int(shot.get("hits", 0)) == 3 * Content.hit_count("pierce_p1", c.model.s), "연타 연사: one 연타 gives three hits (%s)" % str(shot.get("hits", "-")))
	c = mastered(["brake", "pierce_p1"], "brake", "a")
	if check(c != null, "깊게 plan loads"):
		var shot := shot_of(fire_results(c, 2), "pierce_p1")
		check(int(shot.get("slowed", 0)) == AmmoV3.SLOW_ACTIONS + 1, "감속 깊게: 3 actions (%s)" % str(shot.get("slowed", "-")))
	c = mastered(["brake", "pierce_p1"], "brake", "b")
	if check(c != null, "넓게 plan loads"):
		var shot := shot_of(fire_results(c, 2), "pierce_p1")
		check(str(shot.get("text", "")).contains("뒤 1명 감속"), "감속 넓게: the enemy behind is slowed too (%s)" % str(shot.get("text", "")))
	c = mastered(["push"], "push", "b")
	if check(c != null, "경직 plan loads"):
		var shot := shot_of(fire_results(c, 2), "push")
		check(str(shot.get("text", "")).contains("경직 2행동"), "충격 경직: the pushed enemy is slowed (%s)" % str(shot.get("text", "")))
	var barriers := []
	for branch in ["", "b"]:
		c = mastered(["twin", "pierce_p1"], "twin", branch) if not branch.is_empty() else planned(["twin", "pierce_p1"])
		if c == null: continue
		var target: Dictionary = c.model.s.enemies[c.model.target_index()]
		target.barrier = 8
		fire_results(c, 2)
		barriers.append(int(target.get("barrier", 0)))
	check(barriers.size() == 2 and barriers[1] < barriers[0], "연타 파쇄: more shield stripped per hit (%s)" % str(barriers))

## 희귀 카드 (2026-11-28, ammo_v3.gd RARE): the four cards on the real resolver, no growth or mastery,
## and a mid-fight save that holds a mark and a 6-action 차단 restores.
func check_rare(hs: Dictionary) -> void:
	check(AmmoV3.RARE.all(func(id): return Content.AMMO.has(id) and bool(Content.AMMO[id].get("rare", false)) and Content.Growth.next_id(id, Content.AMMO).is_empty() and AmmoV3.translate(id, Content.AMMO) == id), "rare cards exist, keep their id and do not grow")
	check(Content.is_attack("v3_detonate") and Content.is_attack("v3_chase") and not Content.is_attack("v3_echo") and not Content.is_attack("v3_mark") and AmmoV3.heat("v3_detonate", Content.AMMO, false) == 3 and AmmoV3.heat("v3_echo", Content.AMMO, false) == 1, "기폭·추격 fire (열 3), 연발·표식 are 장약 (열 1)")
	var held: Dictionary = hs.duplicate(true)
	held.deck = AmmoV3.RARE + AmmoV3.RARE + ["pierce"]
	check(AmmoV3.mastery_families(held, Content.AMMO) == ["pierce"] and not AmmoV3.trade_line("v3_mark", Content.AMMO).is_empty(), "rare cards have no 계열 숙련 and carry a trade line")
	check(AmmoV3.rare_pick(["v3_detonate", "v3_chase", "v3_echo"], Content.AMMO, 0) == "v3_mark" and AmmoV3.RARE.has(AmmoV3.rare_pick([], Content.AMMO, 5)), "the offered rare is the one held fewest")
	# 기폭: 소이 first, then the burn bursts at double.
	var c = planned(["bore", "v3_detonate"])
	if check(c != null, "기폭 plan loads"):
		var target: Dictionary = c.model.s.enemies[c.model.target_index()]
		var shot := shot_of(fire_results(c, 2), "v3_detonate")
		check(str(shot.get("text", "")).contains("화상 기폭") and int(target.get("burn", 0)) == 0, "기폭: the burn bursts and is gone (%s)" % str(shot.get("text", "")))
	# 추격: the attack before it kills; a 장약 between them is skipped.
	c = planned(["pierce_p1", "jam", "v3_chase"])
	if check(c != null, "추격 plan loads"):
		c.model.s.enemies[c.model.target_index()].hp = 1
		var shot := shot_of(fire_results(c, 3), "v3_chase")
		check(str(shot.get("text", "")).contains("추격 +4"), "추격: +4 after a kill, past the 장약 between (%s)" % str(shot.get("text", "")))
	# 연발: the next attack fires twice, both heat.
	c = planned(["v3_echo", "pierce_p1"])
	if check(c != null, "연발 plan loads"):
		var results := fire_results(c, 2)
		var fired: Array = results.filter(func(r): return str(r.get("id", "")) == "pierce_p1")
		check(fired.size() == 2 and bool(fired[1].get("echo", false)) and str(fired[1].text).begins_with("연발") and int(fired[1].heat_added) > 0, "연발: the attack fires again with its heat (%s)" % str(results.map(func(r): return "%s%s" % [r.get("id", ""), "*" if r.get("echo", false) else ""])))
	# 표식: the marked enemy takes +2 from every hit this magazine; the save keeps it.
	c = planned(["v3_mark", "pierce_p1"])
	if check(c != null, "표식 plan loads"):
		var results := fire_results(c, 3)
		var after: Array = results.filter(func(r): return Content.is_attack(str(r.get("id", ""))))
		check(after.size() >= 2 and after.all(func(r): return str(r.get("text", "")).contains("표식 +2")), "표식: the marking attack and the next both +2 (%s)" % str(after.map(func(r): return str(r.get("text", "")))))
		var target: Dictionary = c.model.s.enemies[c.model.target_index()]
		target.jammed = AmmoV3.REFINED_ACTIONS + AmmoV3.MASTERY_LIMIT
		target.disrupted = true
		var copy = c.model.get_script().new()
		var parsed = JSON.parse_string(c.model.serialized_state())
		check(parsed is Dictionary and copy.restore_state(parsed) and copy.s.enemies.any(func(e): return e.has("v3_mark_for") and int(e.get("jammed", 0)) == 6), "a mid-fight save with a mark and a 6-action 차단 restores")

## 총기별 시작 구성 (2026-11-28, ammo_v3.gd GUN_STARTERS): the bag a new run prepares per gun, eight
## starters each, and the first gate's two 숙련 families differ by gun.
func check_starters() -> void:
	var expected := {"single": ["pierce", "charge"], "burst": ["pierce", "twin"], "amplifier": ["push", "charge"], "deadbolt": ["pierce", "arc"]}
	var seen: Array = []
	for gun in expected:
		var bag := {"deck": preload("res://redesign/magazine_build.gd").start_deck(gun), "gun": gun}
		load("res://redesign/live_campaign.gd").prepare_hand_bag(bag, true)
		var specials: Array = bag.deck.filter(func(id): return not SpecialHand.is_basic(str(id)))
		var families: Array = AmmoV3.mastery_families(bag, Content.AMMO)
		check(specials.size() == 8 and specials.all(func(id): return Content.AMMO.has(str(id)) and AmmoV3.POOL.has(AmmoV3.family(str(id), Content.AMMO))) and families == expected[gun], "%s starts with its own 8 (%s → first gate %s)" % [gun, str(specials), str(families)])
		seen.append(str(families))
	check(seen.size() == 4 and seen.count(seen[0]) == 1, "the four guns open different first-gate pairs")

## 조우 장면 7종 (2026-11-28, `ammo_v3` 5): every choice resolves, a region deals the seven without
## repeats, the v3 map uses them, and the 수리소 grows an owned special.
func check_encounters(v3, live) -> void:
	var Scenes = preload("res://redesign/encounter_scenes.gd")
	var broken: Array = []
	for kind in AmmoV3.ENCOUNTERS:
		var scene: Dictionary = Scenes.scene(kind)
		if not Scenes.SCENES.has(kind) or scene.choices.size() != 2: broken.append(kind)
		for option in scene.choices:
			for seed_value in range(24):
				var result: Dictionary = Scenes.outcome(kind, str(option.id), seed_value * 977, seed_value)
				if not str(result.get("type", "")) in ["combat", "ammo", "credits", "lore", "grow"] or str(result.get("text", "")).is_empty() or (str(result.type) == "combat" and int(result.get("bonus", 0)) <= 0): broken.append("%s:%s" % [kind, option.id])
	check(broken.is_empty(), "every 조우 choice resolves to an outcome (%s)" % str(broken))
	var dealt: Array = range(7).map(func(i): return AmmoV3.encounter_kind(731042, 2, i))
	dealt.sort()
	var all: Array = AmmoV3.ENCOUNTERS.duplicate()
	all.sort()
	check(dealt == all and AmmoV3.encounter_kind(731042, 2, 7) == AmmoV3.encounter_kind(731042, 2, 0), "a region deals the seven scenes before any repeats")
	var v3_events: Array = v3.current_nodes().filter(func(room): return str(room.kind) == "event").map(func(room): return str(room.event))
	var live_events: Array = live.current_nodes().filter(func(room): return str(room.kind) == "event").map(func(room): return str(room.event))
	var distinct := {}
	for kind in v3_events: distinct[kind] = true
	check(v3_events.size() >= 2 and distinct.size() == mini(v3_events.size(), 7) and live_events.all(func(kind): return kind in ["siphon", "archive", "salvage"]), "the v3 map's 조우 are all different, older runs keep three (%s / %s)" % [str(v3_events), str(live_events)])
	var before: Array = v3.model.s.deck.duplicate()
	var grown: String = v3._encounter_grow()
	check(not grown.is_empty() and Content.Growth.level(grown, Content.AMMO) == 1 and v3.model.s.deck.has(grown) and v3.model.s.deck.size() == before.size() and not SpecialHand.is_basic(grown), "수리소: one owned special grows a step (%s)" % grown)

## 탄창 자동 성장 (2026-11-29, `ammo_v3` 6): one more slot from the region a magazine takes a third
## special, so the basic room stays; older v3 runs keep their magazine.
func check_magazine(hs: Dictionary) -> void:
	# Version 6 runs (복장별 탄창 replaced the growth from version 8 on).
	var early: Dictionary = hs.duplicate(true)
	early.ammo_v3 = AmmoV3.MAGAZINE_VERSION
	early.hand_region = SpecialHand.INSERT_REGION - 1
	var later: Dictionary = hs.duplicate(true)
	later.hand_region = SpecialHand.INSERT_REGION
	var older: Dictionary = later.duplicate(true)
	older.ammo_v3 = AmmoV3.MAGAZINE_VERSION - 1
	check(AmmoV3.MAGAZINE_REGION == SpecialHand.INSERT_REGION and Content.capacity(later) == Content.capacity(early) + 1 and Content.capacity(older) == Content.capacity(early), "the magazine grows a slot with the third special, older runs keep theirs (%d → %d, older %d)" % [Content.capacity(early), Content.capacity(later), Content.capacity(older)])
	check(Content.capacity(later) - SpecialHand.inserts(later) == Content.capacity(early) - SpecialHand.inserts(early), "the basic room stays the same (%d)" % (Content.capacity(early) - SpecialHand.inserts(early)))

## 관문 정리 (2026-11-29, `ammo_v3` 7): at most six cards — 탄창 확장 · 급탄 기구 first, a family's
## A/B kept together, older runs keep every candidate; the 탄창 확장 mod adds slots and saves.
func check_gate_tidy(hs: Dictionary) -> void:
	var Gates = load("res://redesign/gate_upgrades.gd")
	var st: Dictionary = hs.duplicate(true)
	st.erase("v3_mastery")
	st.gate_mods = {}
	# Version 7 runs (the six-card gate with 탄창 확장).
	st.ammo_v3 = AmmoV3.GATE_VERSION
	var full: Array = Gates.options(st, true) + ["mastery_basic"]
	var shown: Array = Gates.curate(st, full)
	var split := false
	for id in shown:
		if str(id).ends_with("_a") and not shown.has(str(id).trim_suffix("_a") + "_b"): split = true
	check(shown.size() <= AmmoV3.GATE_CARDS and shown.slice(0, 2) == ["magazine", "cadence"] and not split and shown.filter(func(id): return AmmoV3.is_mastery_option(str(id))).size() <= AmmoV3.GATE_MASTERY_CARDS, "the gate shows at most six cards, 탄창 · 급탄 first (%s from %s)" % [str(shown), str(full)])
	var older: Dictionary = st.duplicate(true)
	older.ammo_v3 = AmmoV3.GATE_VERSION - 1
	check(Gates.curate(older, full) == full and not Gates.options(older, true).has("magazine"), "older runs keep every gate candidate and no 탄창 확장")
	var turned: Array = []
	for region in [0, 1]:
		var crowded: Dictionary = st.duplicate(true)
		crowded.region = region
		crowded.gate_mods = {"magazine": 2, "cadence": 2}
		turned.append(Gates.curate(crowded, Gates.options(crowded, true)))
	check(turned[0] != turned[1] and turned.all(func(list): return list.has("efficiency") or list.has("chain")), "저발열 · 연쇄 take turns when the pair is done (%s)" % str(turned))
	var grown: Dictionary = st.duplicate(true)
	grown.gate_mods = {"magazine": 2}
	check(Content.capacity(grown) == Content.capacity(st) + 2 and Gates.valid(grown) and Content.heat_limit(grown) == Content.heat_limit(st) + 2 * AmmoV3.GATE_MAGAZINE_HEAT and Gates.summary("magazine", grown) == "탄창 %d칸 · 열 한계 %d" % [Content.capacity(grown), Content.heat_limit(grown)] and Gates.summary("magazine", st, true).begins_with("탄창 %d칸" % (Content.capacity(st) + 1)), "탄창 확장 adds a slot and its heat per level, and saves")

## 복장별 탄창 · 관문 한 질문 (2026-11-29, `ammo_v3` 8): the outfit fixes the magazine (and its one
## trait) for the run, nothing grows it in the run; the gate asks 급탄 or a 계열 숙련 (four cards at most).
func check_outfits(hs: Dictionary) -> void:
	var Gates = load("res://redesign/gate_upgrades.gd")
	var base: Dictionary = hs.duplicate(true)
	base.ammo_v3 = AmmoV3.OUTFIT_VERSION
	base.outfit = "work"
	base.hand_region = SpecialHand.INSERT_REGION
	var plain: Dictionary = base.duplicate(true)
	plain.ammo_v3 = AmmoV3.MAGAZINE_VERSION - 1
	var rows: Array = []
	var right := true
	for outfit in Content.OUTFITS:
		var st: Dictionary = base.duplicate(true)
		st.outfit = outfit
		var old: Dictionary = plain.duplicate(true)
		old.outfit = outfit
		right = right and Content.capacity(st) == Content.capacity(old) + int(AmmoV3.OUTFIT_MAGAZINE[outfit]) 			and Content.heat_limit(st) == Content.heat_limit(old) + int(AmmoV3.OUTFIT_HEAT.get(outfit, 0)) 			and SpecialHand.hand_size(st) == SpecialHand.hand_size(old) + int(AmmoV3.OUTFIT_HAND.get(outfit, 0)) 			and Content.reload_modifier(st) == Content.reload_modifier(old) and AmmoV3.outfit_reload(st) == int(AmmoV3.OUTFIT_RELOAD.get(outfit, 0))
		rows.append("%s %d" % [outfit, Content.capacity(st)])
	check(right and AmmoV3.OUTFIT_MAGAZINE.size() == Content.OUTFITS.size(), "every outfit sets its magazine and trait (%s)" % ", ".join(rows))
	check(AmmoV3.magazine_bonus(base) == 0 and not Gates.options(base, true).has("magazine"), "nothing grows the magazine in the run (no 3구역 +1, no 탄창 확장)")
	var st: Dictionary = base.duplicate(true)
	st.erase("v3_mastery")
	st.gate_mods = {}
	var full: Array = Gates.options(st, true) + ["mastery_basic"]
	var shown: Array = Gates.curate(st, full)
	check(shown.size() <= 5 and shown.slice(0, 2) == ["cadence", "efficiency"] and not shown.any(func(id): return id in ["drive", "chain", "conduction", "mastery_basic", "magazine"]) and shown.slice(2).all(func(id): return AmmoV3.is_mastery_option(str(id))), "the gate asks the gun (급탄 · 저발열) or a 계열 숙련 (%s)" % str(shown))
	var spike: Dictionary = st.duplicate(true)
	spike.gun = "amplifier"
	var spike_shown: Array = Gates.curate(spike, Gates.options(spike, true))
	var Guns = load("res://redesign/gun_balance_v3.gd")
	var bolt := {"gun": "deadbolt", "weapon_version": 1, "combat_revision": Content.COMBAT_REVISION, "parts_version": Content.PartsV3.VERSION, "ammo_v3": AmmoV3.OUTFIT_VERSION}
	var bolt_old: Dictionary = bolt.duplicate()
	bolt_old.ammo_v3 = AmmoV3.OUTFIT_VERSION - 1
	check(int(Content.weapon_spec(bolt).bonus) == 1 and int(Content.weapon_spec(bolt_old).bonus) == -1 and str(Content.weapon_spec(bolt).identity).contains("공격탄 +1"), "데드볼트 공격탄 +1 in v3 runs (−1 before)")
	check(spike_shown[0] == "efficiency" and not spike_shown.has("cadence"), "스파이크 (no 급탄) is offered 저발열 약실 alone on the gun side (%s)" % str(spike_shown))

func check_rules() -> void:
	var v3 = Preview.build_fight("single", 0, 0)
	if not check(v3 != null, "a v3 fight starts"): return
	var s: Dictionary = v3.model.s
	var pile: Array = s.special_draw + s.special_discard + s.special_hand
	check(SpecialHand.v3(s) and pile.size() == Preview.V3_PILE.size() and pile.has("twin") and pile.has("brake") and pile.has("jam"), "v3 pile: the 10 cards with 연타·감속·차단 장약 (%s)" % str(pile))
	check(not Content.is_attack("twin") and not Content.is_attack("brake") and not Content.is_attack("jam") and Content.is_attack("pierce_p1"), "장약 do not fire; 탄두 do")
	var live = Preview.build_fight("single", 0, 2)
	check(live != null and not SpecialHand.v3(live.model.s) and not (live.model.s.special_draw + live.model.s.special_discard).has("twin"), "the live mode keeps today's specials and rules")
	# 연타: the attack after it hits twice.
	var c = planned(["twin", "pierce_p1"])
	if check(c != null, "연타 plan loads"):
		var results := fire_results(c, 2)
		var attack: Dictionary = results.filter(func(r): return str(r.get("id", "")) == "pierce_p1").front() if results.any(func(r): return str(r.get("id", "")) == "pierce_p1") else {}
		check(int(attack.get("hits", 0)) == 2 * Content.hit_count("pierce_p1", c.model.s), "연타 장약: the next attack hits twice (%s)" % str(attack.get("hits", "-")))
	# Two 연타 stack on the same attack.
	c = planned(["twin", "twin", "pierce_p1"])
	if check(c != null, "stacked plan loads"):
		var stack_magazine: Array = c.model.s.magazine.slice(0, 4)
		var results := fire_results(c, 3)
		var attack: Dictionary = results.filter(func(r): return str(r.get("id", "")) == "pierce_p1").front() if results.any(func(r): return str(r.get("id", "")) == "pierce_p1") else {}
		check(int(attack.get("hits", 0)) == 3 * Content.hit_count("pierce_p1", c.model.s), "two 연타 장약 stack: three hits (%s · %s · magazine was %s)" % [str(attack.get("hits", "-")), str(results.map(func(r): return "%s:%s" % [r.get("id", ""), r.get("hits", "")])), str(stack_magazine)])
	# 조준: the second enemy.
	c = planned(["aim", "pierce_p1"])
	if check(c != null, "조준 plan loads"):
		var targets: Array = [c.model.target_index()] + c.model.shot_targets("bypass")
		var results := fire_results(c, 2)
		var attack: Dictionary = results.filter(func(r): return str(r.get("id", "")) == "pierce_p1").front() if results.any(func(r): return str(r.get("id", "")) == "pierce_p1") else {}
		check(targets.size() > 1 and int(attack.get("target", -1)) == int(targets[1]), "조준 장약: the next attack hits the second enemy (%s of %s)" % [str(attack.get("target", "-")), str(targets)])
	# 감속: the enemy the next attack hits is slowed for two enemy actions.
	c = planned(["brake", "pierce_p1"])
	if check(c != null, "감속 plan loads"):
		var results := fire_results(c, 2)
		var attack: Dictionary = results.filter(func(r): return str(r.get("id", "")) == "pierce_p1").front() if results.any(func(r): return str(r.get("id", "")) == "pierce_p1") else {}
		var hit: Dictionary = c.model.s.enemies[int(attack.get("target", 0))] if not attack.is_empty() else {}
		check(int(attack.get("slowed", 0)) == AmmoV3.SLOW_ACTIONS and int(hit.get("slow_left", 0)) >= AmmoV3.SLOW_ACTIONS - 1 and bool(hit.get("slow_used", false)), "감속 장약: the next attack slows its target for 2 actions (the enemy turn after the volley spends one) (%s · %s)" % [str(attack.get("slowed", "-")), str(hit.get("slow_left", "-"))])
	# 차단: the next attack interrupts a charging enemy's special action.
	c = planned(["jam", "pierce_p1"])
	if check(c != null, "차단 plan loads"):
		var front: Dictionary = c.model.s.enemies[c.model.target_index()]
		front.charge_max = 2
		var results := fire_results(c, 2)
		var attack: Dictionary = results.filter(func(r): return str(r.get("id", "")) == "pierce_p1").front() if results.any(func(r): return str(r.get("id", "")) == "pierce_p1") else {}
		check(int(attack.get("interrupted", 0)) >= AmmoV3.JAM_ACTIONS and bool(front.get("disrupted", false)), "차단 장약: the next attack blocks a charging enemy's special action (%s)" % str(attack.get("interrupted", "-")))
	# A plain attack without 장약 slows and blocks nothing.
	c = planned(["pierce_p1"])
	if check(c != null, "plain plan loads"):
		var results := fire_results(c, 1)
		check(not results.is_empty() and int(results[0].get("slowed", 0)) == 0 and int(results[0].get("interrupted", 0)) == 0, "no 장약: no slow, no block")
	# v3 heat (2026-11-28 강약점): 탄두 3 · 충격 2 · 장약 1, the basic round its own, a grown 탄두's extension 1.
	var hs: Dictionary = v3.model.s
	check(Content.round_heat("pierce", hs) == 3 and Content.round_heat("arc", hs) == 3 and Content.round_heat("bore", hs) == 3 and Content.round_heat("push", hs) == 2 and Content.round_heat("twin", hs) == 1 and Content.round_heat("charge", hs) == 1 and Content.round_heat("basic_p2", hs) == Content.heat_cost("basic_p2"), "v3 heat table")
	check(Content.round_heat("pierce_p1_g1", hs, true) == 1 and Content.round_heat("pierce", live.model.s) == Content.heat_cost("pierce"), "extension heat 1; runs before v3 keep their heat")
	# Weak points: 전격 hits 1 lower with no penetration; 관통 loses 1 on a target with no armor.
	check(Content.damage("arc", hs) == Content.damage("arc", live.model.s) - 1 and Content.penetration("arc", hs) == 0 and Content.damage("arc_starter", hs) == Content.damage("arc_starter", live.model.s), "전격: direct hit −1 (the starter keeps its 1), no penetration")
	check(AmmoV3.bare_penalty("pierce_p1", Content.AMMO, 0) == 1 and AmmoV3.bare_penalty("pierce_p1", Content.AMMO, 2) == 0 and AmmoV3.bare_penalty("arc", Content.AMMO, 0) == 0, "관통: −1 only on an unarmored target")
	for armored in [false, true]:
		c = planned(["pierce"])
		if check(c != null, "관통 plan loads"):
			var target: Dictionary = c.model.s.enemies[c.model.target_index()]
			target.def = 3 if armored else 0
			var results := fire_results(c, 2)
			var shot: Dictionary = results.filter(func(r): return str(r.get("id", "")) == "pierce").front() if results.any(func(r): return str(r.get("id", "")) == "pierce") else {}
			var marked := str(shot.get("text", "")).contains("장갑 없음 −1")
			check(not shot.is_empty() and marked != armored, "관통 %s: '장갑 없음 −1' %s (%s)" % ["armored" if armored else "bare", "absent" if armored else "shown", str(shot.get("text", ""))])
	for card in AmmoV3.POOL:
		var line := AmmoV3.trade_line(str(card), Content.AMMO)
		check(line.begins_with("강함 ") and line.contains("\n약함 "),"%s has a strong and weak line" % card)
	check(Readability.description("pierce", hs).contains("약함 장갑 없는 적") and not Readability.description("pierce", live.model.s).contains("약함"), "card detail shows the trade in v3 runs only")
	c = planned(["arc_g1"])
	if check(c != null, "grown 전격 heat plan loads"):
		var before := int(c.model.s.heat)
		var results := fire_results(c, 2)
		var heats: Array = results.map(func(r): return int(r.get("heat_after", 0)) - int(r.get("heat_before", 0)))
		check(results.size() >= 2 and int(heats[0]) - int(heats[1]) == 2, "grown 전격: the card heats 3, its extension 1 (%s from %d)" % [str(heats), before])
	# 장약 stage 2 (정련): 감속·차단 3행동, 연타 the carried attack +1 per hit; stage 1 stays 2 actions.
	check(Content.AMMO.has("brake_g2") and Content.AMMO.has("jam_g2") and Content.AMMO.has("twin_g2") and AmmoV3.carry_actions("brake_g2", Content.AMMO) == 3 and AmmoV3.carry_actions("brake_g1", Content.AMMO) == 2 and AmmoV3.carry_actions("jam_g2", Content.AMMO) == 3, "장약 stage 2 exists: 감속·차단 3 actions")
	c = planned(["brake_g2", "pierce_p1"])
	if check(c != null, "refined 감속 plan loads"):
		var results := fire_results(c, 2)
		var attack: Dictionary = results.filter(func(r): return str(r.get("id", "")) == "pierce_p1").front() if results.any(func(r): return str(r.get("id", "")) == "pierce_p1") else {}
		check(int(attack.get("slowed", 0)) == AmmoV3.REFINED_ACTIONS, "refined 감속: the next attack slows for 3 actions (%s)" % str(attack.get("slowed", "-")))
	c = planned(["twin_g2", "pierce_p1"])
	if check(c != null, "refined 연타 plan loads"):
		var results := fire_results(c, 2)
		var attack: Dictionary = results.filter(func(r): return str(r.get("id", "")) == "pierce_p1").front() if results.any(func(r): return str(r.get("id", "")) == "pierce_p1") else {}
		check(str(attack.get("text", "")).contains("연타 정련 +1") and int(attack.get("hits", 0)) == 2 * Content.hit_count("pierce_p1", c.model.s), "refined 연타: two hits, each +1 (%s)" % str(attack.get("text", "")))
	check(str(Content.growth_stat("brake_g2", hs).value) == "다음 2발 · 3행동" and str(Content.growth_stat("twin_g2", hs).value) == "다음 2발 · 타격당 +1", "the 공방 row shows stage 2")
	# Parts in v3: 화염 점화기 left, 과구경 총열 takes grown 탄두, old card names reworded.
	check(AmmoV3.DEAD_PARTS.has("tag_fire_add") and Content.heavy_attack("pierce_p1_g1", hs) and not Content.heavy_attack("pierce_p1_g1", live.model.s) and not Content.heavy_attack("pierce_p1", hs), "과구경 총열: a grown 탄두 is heavy in v3 only")
	check(str(Content.part_spec("lens", hs).text).contains("(관통·소이)") and str(Content.part_spec("lens", live.model.s).text).contains("우회탄") and str(Content.part_spec("momentum", hs).upside).contains("감속 +1행동") and not str(Content.part_spec("coil", hs).text).contains("불씨탄"), "v3 part wording names v3 cards")
	# 탄약고 → 조우 (v3 version 3): no depot rooms on a v3 map, the 공방 stays; runs before v3 keep theirs.
	var is_depot := func(room): return str(room.kind) == "supply" and not room.get("workshop", false)
	var v3_rooms: Array = v3.current_nodes()
	var live_rooms: Array = live.current_nodes()
	check(not v3_rooms.any(is_depot) and v3_rooms.any(func(room): return room.get("workshop", false)) and live_rooms.any(is_depot) and v3_rooms.filter(func(room): return str(room.kind) == "event").size() > live_rooms.filter(func(room): return str(room.kind) == "event").size() and v3_rooms.size() == live_rooms.size(), "v3 map: 탄약고 rooms became 조우, 공방 kept (%d events vs %d)" % [v3_rooms.filter(func(room): return str(room.kind) == "event").size(), live_rooms.filter(func(room): return str(room.kind) == "event").size()])
	check_mastery(hs)
	check_rare(hs)
	check_starters()
	check_encounters(v3, live)
	check_magazine(hs)
	check_gate_tidy(hs)
	check_outfits(hs)
	# Offers: old families come in as their v3 card, and only v3 cards are offered.
	check(AmmoV3.translate("precise_p2", Content.AMMO) == "twin" and AmmoV3.translate("vent", Content.AMMO) == "brake" and AmmoV3.translate("disrupt", Content.AMMO) == "jam" and AmmoV3.translate("bypass_g1", Content.AMMO) == "pierce_g1" and AmmoV3.translate("pierce_p1", Content.AMMO) == "pierce_p1", "old families translate to v3 cards")
	var merged: Array = AmmoV3.translate_offers(["precise", "precise_p2", "cool"], Content.AMMO, 3)
	check(merged.size() == 3 and merged.has("twin") and merged.has("brake") and merged.all(func(id): return AmmoV3.translate(str(id), Content.AMMO) == str(id)), "merged offers keep their count with v3 cards (%s)" % str(merged))
	# A grown 장약 lasts two attacks; a plain one only the next.
	c = planned(["twin_g1"])
	if check(c != null, "grown 연타 plan loads"):
		var results := fire_results(c, 3)
		var attacks: Array = results.filter(func(r): return Content.is_attack(str(r.get("id", ""))))
		check(attacks.size() >= 2 and int(attacks[0].hits) == 2 * Content.hit_count(str(attacks[0].id), c.model.s) and int(attacks[1].hits) == 2 * Content.hit_count(str(attacks[1].id), c.model.s), "grown 연타 장약: the next two attacks hit twice (%s)" % str(results.map(func(r): return "%s:%s" % [r.get("id", ""), r.get("hits", "")])))
	# A grown 탄두 takes two slots: the round after it becomes the same 탄두; a grown 장약 stays one slot.
	var g = Preview.build_fight("single", 0, 1)
	if check(g != null, "a grown v3 fight starts"):
		check(SpecialHand.footprint(g.model.s, "pierce_p1_g1") == 2 and SpecialHand.footprint(g.model.s, "charge_g1") == 1 and SpecialHand.footprint(g.model.s, "twin_g1") == 1, "grown 탄두 2 slots, grown 장약 1 slot")
	c = planned(["arc_g1"], "single", 0)
	if check(c != null, "grown 전격 plan loads"):
		check(Content.source_id(str(c.model.s.magazine[1])) == "arc", "grown 전격: the round after it is 전격 too (%s)" % str(c.model.s.magazine.slice(0, 3)))
	# A new magazine drops what the old one carried.
	c = planned(["twin"])
	if check(c != null, "carry reset plan loads"):
		c.model.s.fire_heat_trial.rounds = 1
		c.model.fire()
		check(not c.model.s.get("v3_carry", []).is_empty(), "the 장약 waits for an attack round")
		if c.model.s.phase == "ready" and c.model.reload_magazine():
			c.model._v3_carry("basic_p2")
			check(c.model.s.v3_carry.is_empty(), "a new magazine starts with nothing carried")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/ammo_v3_trial_20261128/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	check_rules()
	# The real preview: setup, a fight on the production combat screen, the outcome.
	root.size = Vector2i(1920, 1080)
	host = load("res://redesign/samples/ammo_v3_trial/preview.tscn").instantiate()
	root.add_child(host)
	await settle(); await settle()
	check(host.find_child("AmmoV3Setup", true, false) != null, "the comparison opens on its setup")
	root.get_texture().get_image().save_png(output.path_join("ammo_v3_setup.png"))
	await tap("TrialStart")
	await settle(); await settle()
	var hud = host.campaign_hud
	if check(hud != null and hud.hand_loading_open(), "the v3 fight opens the production loading panel"):
		var dealt: Array = host.model.s.special_hand.duplicate()
		check(dealt.size() == 3, "three v3 cards dealt (%s)" % str(dealt))
		var waited := Time.get_ticks_msec()
		var panel: Node = host.find_child("HandLoading", true, false)
		while panel != null and panel.animating() and Time.get_ticks_msec() - waited < 4000: await process_frame
		root.get_texture().get_image().save_png(output.path_join("ammo_v3_loading.png"))
		await tap("HandAuto")
		root.get_texture().get_image().save_png(output.path_join("ammo_v3_planned.png"))
		await tap("HandDone")
		waited = Time.get_ticks_msec()
		while (hud.hand_filling or hud.hand_loading_open()) and Time.get_ticks_msec() - waited < 8000: await process_frame
		await settle()
		root.get_texture().get_image().save_png(output.path_join("ammo_v3_loaded.png"))
	# Play the fight to its end through the model (the HUD follows), then the outcome line.
	var m = host.model
	for step in range(300):
		if m.s.phase != "ready": break
		if SpecialHand.pending(m.s):
			SpecialHand.deal(m.s, m.capacity()); SpecialHand.auto_place(m.s); SpecialHand.complete(m.s); continue
		m.s.fire_heat_trial.rounds = 99
		if not m.fire(): m.reload_magazine()
	host.campaign.sync_combat()
	host.redraw()
	await settle()
	var outcome := host.find_child("TrialOutcome", true, false) as Label
	check(outcome != null and outcome.text.contains("v3"), "the outcome line names the mode (%s)" % (outcome.text if outcome != null else "-"))
	root.get_texture().get_image().save_png(output.path_join("ammo_v3_outcome.png"))
	print("AMMO V3 TRIAL UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
