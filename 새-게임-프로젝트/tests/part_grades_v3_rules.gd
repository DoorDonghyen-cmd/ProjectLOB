extends SceneTree
## 파츠 등급 v3 trial 1 (2026-11-19, docs/direction/growth-grades.md; user: "파츠도 등급이 명확해야
## 할 것 같아. 일반, 희귀, 에픽" → "너가 제안한 방식대로 진행해 줘"). New runs grade parts by role
## (일반 더함 · 희귀 곱함 · 에픽 규칙), equip one 에픽, grow parts by ★ at the 공방 and the gate
## (drives ★2, no growth by winning), and the 2구역 boss offers three 에픽. Older runs keep theirs.
const Campaign = preload("res://redesign/campaign.gd")
const Data = preload("res://redesign/campaign_content.gd")
const Content = preload("res://redesign/content.gd")
const V3 = preload("res://redesign/part_grades_v3.gd")
const Engines = preload("res://redesign/damage_engines.gd")
const Gates = preload("res://redesign/gate_upgrades.gd")
var checks := 0
var failures: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)
	return ok

func new_run(gun: String = "burst", seed_value: int = 17):
	var c = Campaign.new()
	c.start(gun, seed_value, 0, "balanced", Data.RouteMap.VERSION, "carrier", true)
	return c

func roundtrip(c) -> bool:
	c.normalize_for_save()
	return Campaign.new().restore_state(JSON.parse_string("{\"campaign\":" + JSON.stringify(c.s) + ",\"combat\":" + c.model.serialized_state() + ",\"profile\":" + JSON.stringify(c.profile) + "}"))

func restore_with(c, combat: Dictionary) -> bool:
	return Campaign.new().restore_state(JSON.parse_string("{\"campaign\":" + JSON.stringify(c.s) + ",\"combat\":" + JSON.stringify(combat) + ",\"profile\":" + JSON.stringify(c.profile) + "}"))

func give(c, id: String) -> bool:
	if not c.s.parts.has(id): c.s.parts.append(id)
	return c.equip(id)

func run() -> void:
	# 1 · New runs are on v3; grades follow the role.
	var c = new_run()
	var st: Dictionary = c.model.s
	check(V3.enabled(st) and int(st.parts_version) == V3.VERSION, "new runs use 파츠 등급 v3")
	check(Content.part_grade_name("support_link", st) == "일반" and Content.part_grade_name("third_striker", st) == "희귀" and Content.part_grade_name("volley_drive", st) == "에픽", "grade names 일반 · 희귀 · 에픽")
	check(Content.part_grade_name("opening", st) == "희귀" and Content.part_grade_name("executioner", st) == "일반", "선두 격발기 (첫 발 ×2) is 희귀, 처형 조준기 (+4) is 일반")
	check(Content.part_grade_summary("support_link", st).begins_with("일반 · "), "일반 card line: " + Content.part_grade_summary("support_link", st))
	check(Content.part_grade_summary("third_striker", st).begins_with("희귀 · "), "희귀 card line: " + Content.part_grade_summary("third_striker", st))
	check(Content.part_grade_summary("siege_drive", st).begins_with("에픽 · ") and Content.part_grade_summary("siege_drive", st).ends_with("1개만 장착"), "에픽 card line and the limit: " + Content.part_grade_summary("siege_drive", st))
	var all_graded := true
	for id in V3.GRADES:
		if not Content.PARTS.has(id): all_graded = false; print("unknown part " + id)
	check(all_graded, "every re-graded id is a real part")
	check(Content.DRIVE_PARTS.all(func(id): return Content.part_grade(id, st) == V3.EPIC), "the three drives are 에픽")

	# 2 · One 에픽 equipped.
	check(give(c, "volley_drive"), "equip a first 에픽")
	c.s.parts.append("thermal_drive")
	check(not c.can_equip("thermal_drive") and not c.equip("thermal_drive"), "a second 에픽 cannot be equipped")
	check(c.replace_part("volley_drive", "thermal_drive") and c.is_equipped("thermal_drive") and not c.is_equipped("volley_drive"), "an 에픽 can replace the equipped one")
	check(give(c, "support_link") and give(c, "third_striker"), "일반 and 희귀 sit beside the 에픽")
	check(roundtrip(c), "a v3 run with an 에픽 saves and loads")

	# 3 · Drives do not grow by winning; ★ at the 공방 and gate.
	var e: Dictionary = st.get("engine", Engines.fresh()).duplicate(true)
	var sample := {"parts_version": 1, "phase": "reward", "engine": e, "growth_structure_version": 2}
	sample.engine.settled = false; sample.engine.hot = true; sample.engine.hits = 3; sample.engine.siege = true
	var before := int(sample.engine.levels.get("thermal_drive", 0))
	Engines.settle(sample, ["thermal_drive"])
	check(int(sample.engine.levels.get("thermal_drive", 0)) == before, "a won fight does not grow a v3 drive")
	var old_sample := sample.duplicate(true)
	old_sample.erase("parts_version"); old_sample.engine.settled = false
	Engines.settle(old_sample, ["thermal_drive"])
	check(int(old_sample.engine.levels.get("thermal_drive", 0)) == before + 1, "an older run's drive still grows by winning")
	check(V3.star_limit(st, "thermal_drive") == 2 and V3.star_limit(st, "support_link") == 1 and V3.stars(st, "thermal_drive") == 0, "에픽 ★2, 일반 ★1, starting at ★0")
	var line := V3.star_text(st, "thermal_drive")
	check(line.begins_with("★1 · 고열 ×") and line.contains("→"), "the ★ line shows before → after: " + line)
	check(V3.apply_star(st, "thermal_drive") and int(st.engine.levels.thermal_drive) == 4 and V3.stars(st, "thermal_drive") == 1, "drive ★1 = level 4")
	check(Gates.can_grow_drive(st) and Gates.grow_drive(st) and int(st.engine.levels.thermal_drive) == 8, "the gate's 구동 강화 is the second ★ (level 8)")
	check(not Gates.can_grow_drive(st) and not V3.can_star(st, "thermal_drive") and not V3.apply_star(st, "thermal_drive"), "★2 is the drive's ceiling")
	check(Engines.progress(st, "thermal_drive") == "★2/2 · 최대", "the drive card reads ★2/2: " + Engines.progress(st, "thermal_drive"))
	check(V3.apply_star(st, "support_link") and V3.stars(st, "support_link") == 1 and not V3.can_star(st, "support_link"), "일반 ★1 once")
	check(not V3.can_star(st, "volley_drive"), "a stored (unequipped) part takes no ★")
	check(roundtrip(c), "after ★ the run saves and loads")
	var bad: Dictionary = JSON.parse_string(c.model.serialized_state())
	bad.engine.levels.thermal_drive = 6
	check(not restore_with(c, bad), "a drive level between ★ is refused on load")

	# 3b · Trial 2 batch A: ★ on the damage and heat parts (part_tuning.gd star, part_grades_v3.gd STARS).
	var Tuning = preload("res://redesign/part_tuning.gd")
	var Ember = preload("res://redesign/conditional_parts.gd")
	var Tags = preload("res://redesign/tag_build.gd")
	var a = new_run("burst", 43)
	var sa: Dictionary = a.model.s
	var before_values := [Tuning.execute_bonus(sa), Tuning.igniter_bonus(sa), Tuning.opening_factor(sa), Tuning.ember_extra(sa), Ember.label(sa, Ember.HEAT), Ember.label(sa, Ember.PART)]
	for id in ["executioner", "igniter", "opening", "ember_core", "tag_hot_mult", "tag_burning_mult"]:
		a.s.parts.append(id)
	a.s.equipped_parts = ["executioner", "igniter", "opening", "ember_core", "tag_hot_mult"]
	a._sync_equipped_parts()
	var all_star := true
	for id in a.equipped_parts():
		if not (V3.has_star(id) and V3.can_star(sa, id) and V3.star_text(sa, id).begins_with("★1 · ")): all_star = false; print("no star " + id)
	check(all_star, "every equipped batch-A part has a ★ to take")
	var card_before := str(Content.part_spec("igniter", sa).value)
	for id in a.equipped_parts(): V3.apply_star(sa, id)
	Tuning.upgrade_in_shop(sa, "tag_burning_mult")  # the label reads the part's own ★ only
	var after_values := [Tuning.execute_bonus(sa), Tuning.igniter_bonus(sa), Tuning.opening_factor(sa), Tuning.ember_extra(sa), Ember.label(sa, Ember.HEAT), Ember.label(sa, Ember.PART)]
	check(int(after_values[0]) == int(before_values[0]) + 1, "처형 조준기 ★: +%d → +%d" % [before_values[0], after_values[0]])
	check(int(after_values[1]) == 3 and int(before_values[1]) == 2, "점화 약실 ★: +2 → +3")
	check(float(after_values[2]) == 2.5 and float(before_values[2]) == 2.0, "선두 격발기 ★: ×2 → ×2.5")
	check(int(after_values[3]) == int(before_values[3]) + 1, "잔열 노심 ★: +1 more")
	check(str(after_values[4]) == "고열 ×1.75" and str(before_values[4]) == "고열 ×1.5", "고열 배율기 ★ label: %s → %s" % [before_values[4], after_values[4]])
	check(str(after_values[5]) == "잔불 ×2.5" and str(before_values[5]) == "잔불 ×2", "잔불 추격기 ★ label: %s → %s" % [before_values[5], after_values[5]])
	check(Ember.description({Ember.HEAT: 175}) == "고열 ×1.75", "the hit description follows the applied percent")
	check(str(Content.part_spec("igniter", sa).value) == "화상 적 +3" and card_before == "화상 적 +2" and str(Content.part_spec("igniter", sa).text).contains("★1 · "), "the card value and details show the ★")
	check(not V3.can_star(sa, "igniter"), "일반·희귀 take one ★")
	var old_state: Dictionary = sa.duplicate(true)
	old_state.erase("parts_version")
	check(Tuning.igniter_bonus(old_state) == 2 and Tuning.star(old_state, "igniter") == 0, "runs before v3 ignore the ★ list")
	check(roundtrip(a), "a run with batch-A ★ saves and loads")

	# 3c · Batch B: ★ on the rule, magazine and control parts (content.gd reads part_tuning.gd star).
	var bb = new_run("burst", 60)
	var sb: Dictionary = bb.model.s
	bb.s.parts.append_array(["supply", "radiator", "loader", "reserve"])
	bb.s.equipped_parts = ["supply", "radiator", "loader", "reserve"]
	bb._sync_equipped_parts()
	var b0 := [Content.capacity(sb), Content.heat_limit(sb), Content.reload_modifier(sb), Content.eject_limit(sb)]
	for id in ["supply", "radiator", "loader", "reserve"]: V3.apply_star(sb, id)
	var b1 := [Content.capacity(sb), Content.heat_limit(sb), Content.reload_modifier(sb), Content.eject_limit(sb)]
	check(b1[0] == b0[0] + 1 and b1[1] == b0[1] + 1 and b1[2] == b0[2] - 1 and b1[3] == b0[3] + 1, "확장 탄창 +1칸, 확장 방열판 열 한계 +1, 회수 가속기 −1행동, 예비 급탄기 +1회: %s → %s" % [b0, b1])
	check(str(Content.part_spec("radiator", sb).value) == "열 한계 +4", "batch-B card value shows the ★: " + str(Content.part_spec("radiator", sb).value))
	var double := ""
	for ammo in Content.AMMO:
		if str(Content.AMMO[ammo].effect) == "double" and not Content.is_temporary(ammo): double = str(ammo); break
	bb.s.parts.append("resonator"); bb.s.equipped_parts = ["resonator"]; bb._sync_equipped_parts()
	var h0 := Content.hit_count(double, sb)
	check(V3.star_limit(sb, "resonator") == 2 and V3.apply_star(sb, "resonator") and Content.hit_count(double, sb) == h0 + 1, "연타 공명기 ★1: %s 타격 +1" % double)
	check(V3.apply_star(sb, "resonator") and Content.hit_count(double, sb) == h0 + 2 and V3.stars(sb, "resonator") == 2 and not V3.can_star(sb, "resonator"), "연타 공명기 ★2 (에픽): 타격 +2, then full")
	var covered := true
	var c2 = new_run("burst", 17)
	for id in Data.obtainable_parts("burst", int(c2.s.discovery_version), int(c2.s.get("focus_build_version", 0)), c2.model.s):
		if not V3.has_star(str(id)): covered = false; print("no ★ for " + str(id))
	check(covered, "every part a new run can find has a ★")
	check(roundtrip(bb), "a run with batch-B ★ saves and loads")

	# 3d · 2026-11-20: 열폭주 노심 · 분기 전이기 are 에픽 (★2); 처형 회로 joins the single part list.
	var ep = new_run("heavy", 17)
	var se: Dictionary = ep.model.s
	check(Content.part_grade("inferno", se) == V3.EPIC and Content.part_grade("arc_splitter", se) == V3.EPIC and V3.star_limit(se, "inferno") == 2, "열폭주 노심 · 분기 전이기 are 에픽 with ★2")
	ep.s.parts.append("inferno"); ep.s.equipped_parts = ["inferno"]; ep._sync_equipped_parts()
	var burn_round := ""
	for ammo in Content.AMMO:
		if str(Content.AMMO[ammo].effect) == "burn" and not Content.is_temporary(ammo): burn_round = str(ammo); break
	var burn0 := Content.burn_amount(burn_round, se)
	var swap0 := Content.reload_modifier(se)
	V3.apply_star(se, "inferno")
	# 에픽 보강 (2026-11-23): no swap cost to start with, so ★1 grows the burn instead.
	check(Content.reload_modifier(se) == swap0 and swap0 == 0 and Content.burn_amount(burn_round, se) == burn0 + 1, "열폭주 노심 ★1: no swap cost, burn +1")
	V3.apply_star(se, "inferno")
	check(Content.burn_amount(burn_round, se) == burn0 + 2 and str(Content.part_spec("inferno", se).text).contains("★2 · "), "열폭주 노심 ★2: burn +2 and the card lists both ★")
	var c3 = new_run("burst", 17)
	var s3: Dictionary = c3.model.s
	var pool3: Array = Data.obtainable_parts("burst", int(c3.s.discovery_version), int(c3.s.get("focus_build_version", 0)), s3)
	check(pool3.has("tag_low_mult") and Content.part_grade_name("tag_low_mult", s3) == "희귀", "처형 회로 is in the single v3 list as 희귀")
	var Tags2 = preload("res://redesign/tag_build.gd")
	var low_enemy := {"hp": 4, "max_hp": 10}
	var shot0: Dictionary = Tags2.shot(s3, "pierce", ["tag_low_mult"], low_enemy, 0, 99)
	Tuning.upgrade_in_shop(s3, "tag_low_mult")
	var shot1: Dictionary = Tags2.shot(s3, "pierce", ["tag_low_mult"], low_enemy, 0, 99)
	var healthy: Dictionary = Tags2.shot(s3, "pierce", ["tag_low_mult"], {"hp": 9, "max_hp": 10}, 0, 99)
	check(int(shot0.percent) == 200 and int(shot1.percent) == 250 and int(healthy.percent) == 100, "처형 회로 ×2 on a half-health enemy, ★ ×2.5, nothing on a healthy one: %d/%d/%d" % [int(shot0.percent), int(shot1.percent), int(healthy.percent)])

	# 3e · 후반 고착 풀기 (2026-11-23): the 에픽 chest holds at least one drive, in shuffled order, so it
	# differs by seed instead of always leading with the gun's own drive. The legacy switch keeps the old order.
	# The shuffled chest is behind a switch until decided (it cost completions, 2026-11-23).
	V3.epic_spread = true
	var chests: Dictionary = {}
	var with_drive := true
	for seed_value in range(11, 31):
		var g = new_run("deadbolt", seed_value)
		var gboss: Dictionary = Data.nodes(1, int(g.s.seed), int(g.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
		g.s.region = 1; g.s.floor = gboss.floor; g.s.node = gboss.id; g.s.phase = "reward"; g.s.resolved = false
		var eo: Array = g.epic_offers()
		if eo.size() != 3 or not eo.any(func(id): return Content.DRIVE_PARTS.has(str(id))): with_drive = false
		if not eo.is_empty(): chests[str(eo[0])] = int(chests.get(str(eo[0]), 0)) + 1
	check(with_drive, "every 에픽 chest holds three with at least one drive")
	check(chests.size() >= 3, "the chest's first card varies by seed %s" % [chests])
	V3.epic_spread = false
	var default_run = new_run("scatter", 43)
	var dboss: Dictionary = Data.nodes(1, int(default_run.s.seed), int(default_run.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
	default_run.s.region = 1; default_run.s.floor = dboss.floor; default_run.s.node = dboss.id; default_run.s.phase = "reward"; default_run.s.resolved = false
	check(str(default_run.epic_offers()[0]) == "volley_drive", "by default the 에픽 chest still leads with the gun's own drive")
	V3.funnel_legacy = true
	for gun_case in [["scatter", "volley_drive"], ["deadbolt", "siege_drive"], ["heavy", "thermal_drive"]]:
		var g = new_run(str(gun_case[0]), 43)
		var gboss: Dictionary = Data.nodes(1, int(g.s.seed), int(g.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
		g.s.region = 1; g.s.floor = gboss.floor; g.s.node = gboss.id; g.s.phase = "reward"; g.s.resolved = false
		var eo: Array = g.epic_offers()
		check(eo.size() == 3 and str(eo[0]) == str(gun_case[1]), "legacy switch: %s's 에픽 offer starts with %s: %s" % [gun_case[0], gun_case[1], eo])
	V3.funnel_legacy = false

	# 3f · 에픽 보강 (2026-11-23, on for new runs): epic_kit swaps the two weakest 일반탄 for the 에픽's
	# rounds when taken from the chest; epic_relief drops 분기·열폭주's cost and grows the effect by ★.
	check(V3.epic_kit and V3.epic_relief, "에픽 보강 is on by default")
	V3.epic_first_override = "arc_splitter"
	var kr = new_run("single", 17)
	var kboss: Dictionary = Data.nodes(1, int(kr.s.seed), int(kr.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
	kr.s.region = 1; kr.s.floor = kboss.floor; kr.s.node = kboss.id; kr.s.phase = "reward"; kr.s.resolved = false
	var arcs_before: int = kr.model.s.deck.filter(func(id): return Content.source_id(str(id)) == "arc").size()
	var basics_before: int = kr.model.s.deck.filter(func(id): return Content.source_id(str(id)) == "basic").size()
	var deck_size: int = kr.model.s.deck.size()
	check(kr.reward_note("arc_splitter") == "고르면 일반탄 2장이 전격으로 바뀝니다", "kit: the chest card says what changes: " + kr.reward_note("arc_splitter"))
	check(kr.reward("arc_splitter") and kr.s.parts.has("arc_splitter"), "kit: 분기 전이기 taken from the chest")
	var arcs_after: int = kr.model.s.deck.filter(func(id): return Content.source_id(str(id)) == "arc").size()
	var basics_after: int = kr.model.s.deck.filter(func(id): return Content.source_id(str(id)) == "basic").size()
	check(arcs_after == arcs_before + 2 and basics_after == basics_before - 2 and kr.model.s.deck.size() == deck_size, "kit: two 일반탄 became 전격탄, deck size kept: %d→%d / %d→%d" % [arcs_before, arcs_after, basics_before, basics_after])
	V3.epic_kit = false
	var kd = new_run("single", 17)
	var kdboss: Dictionary = Data.nodes(1, int(kd.s.seed), int(kd.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
	kd.s.region = 1; kd.s.floor = kdboss.floor; kd.s.node = kdboss.id; kd.s.phase = "reward"; kd.s.resolved = false
	var kd_offer: String = str(kd.epic_offers()[0])
	var kd_deck: Array = kd.model.s.deck.duplicate()
	check(kd_offer == "arc_splitter" and kd.reward(kd_offer) and kd.model.s.deck == kd_deck and kd.reward_note("arc_splitter").is_empty(), "kit switch off: the deck is unchanged by an 에픽 pick")
	V3.epic_kit = true
	V3.epic_first_override = ""
	var rs = new_run("single", 17)
	give(rs, "arc_splitter")
	var relieved_dmg: int = Content.damage("basic", rs.model.s)
	var arc_value: int = Content.effect_value("arc", rs.model.s)
	var arc_spec: Dictionary = Content.part_spec("arc_splitter", rs.model.s)
	check(str(arc_spec.downside).is_empty() and not str(arc_spec.text).contains("−1"), "relief: the 분기 card shows no cost: " + str(arc_spec.text))
	V3.epic_relief = false
	check(Content.damage("basic", rs.model.s) == relieved_dmg - 1 and Content.effect_value("arc", rs.model.s) == arc_value, "relief: without it 분기 costs 직접 피해 −1, same base 전이")
	V3.epic_relief = true
	Tuning.upgrade_in_shop(rs.model.s, "arc_splitter")
	check(Content.effect_value("arc", rs.model.s) == arc_value + 1 and V3.star_value("arc_splitter", 1) == "전이 +3", "relief: 분기 ★1 grows 전이 +1 and reads 전이 +3")
	var inf = new_run("single", 17)
	give(inf, "inferno")
	var inf_spec: Dictionary = Content.part_spec("inferno", inf.model.s)
	check(str(inf_spec.downside).is_empty() and not str(inf_spec.text).contains("교체 +1행동") and Content.reload_modifier(inf.model.s) == 0, "relief: 열폭주 노심 without the 교체 +1행동: " + str(inf_spec.text).get_slice("\n", 0))
	var gt = new_run("single", 17)
	gt.s.phase = "gate"; gt.s.resolved = true; gt.s.credits = 99; gt.s.boss_loot_paid = true
	var Gates2 = preload("res://redesign/gate_upgrades.gd")
	check(not Gates2.options(gt.model.s).has("production"), "the v3 gate offers no 전용 탄약 생산권")
	check(not gt.can_buy_gate_bag() and gt.gate_copy_options().is_empty() and gt.gate_part_offer().is_empty(), "the v3 gate sells no bag, copy or part")

	# 3f · 스파이크 (2026-11-20): the single-shot gun pays no magazine slot for the 돌파 구동핵.
	for gun_case in [["amplifier", 0], ["deadbolt", -1]]:
		var gc = new_run(str(gun_case[0]), 17)
		var cap0: int = Content.capacity(gc.model.s)
		gc.s.parts.append("siege_drive"); gc.equip("siege_drive")
		check(Content.capacity(gc.model.s) == cap0 + int(gun_case[1]), "%s: 돌파 구동핵 magazine %d → %d" % [gun_case[0], cap0, Content.capacity(gc.model.s)])
	var spike_text := str(Content.part_spec("siege_drive", new_run("amplifier", 17).model.s).text)
	check(not spike_text.contains("탄창 −1칸") and spike_text.contains("한 발씩 쏘는 총"), "the 스파이크 card says it pays no slot")
	var old_spike = new_run("amplifier", 17)
	old_spike.model.s.erase("parts_version")
	var old_cap: int = Content.capacity(old_spike.model.s)
	old_spike.s.parts.append("siege_drive"); old_spike.equip("siege_drive")
	check(Content.capacity(old_spike.model.s) == old_cap - 1, "runs before v3 keep the slot cost on 스파이크")

	# 3g · 다듬기 (2026-11-20): a special round taken as a reward can replace the weakest 일반탄.
	var rf = new_run("single", 17)
	var basics: Array = rf.model.s.deck.filter(func(id): return Content.source_id(str(id)) == "basic")
	var target := rf.basic_swap_target("pierce")
	var weakest := ""
	for id in basics:
		if weakest.is_empty() or Content.damage(str(id), rf.model.s) < Content.damage(weakest, rf.model.s): weakest = str(id)
	check(not basics.is_empty() and target == weakest, "the swap takes the weakest 일반탄 (%s)" % target)
	check(rf.basic_swap_target("basic_p2").is_empty() if Content.AMMO.has("basic_p2") else true, "a 일반탄 reward does not swap")
	var size0: int = rf.model.s.deck.size()
	var basic0: int = basics.size()
	check(rf.can_acquire_ammo("pierce", target), "the swap is a legal acquisition")
	rf._acquire_ammo("pierce", target)
	check(rf.model.s.deck.size() == size0 and rf.model.s.deck.filter(func(id): return Content.source_id(str(id)) == "basic").size() == basic0 - 1, "deck size stays, one 일반탄 fewer")
	var rf_old = new_run("single", 17)
	rf_old.model.s.erase("parts_version")
	check(rf_old.basic_swap_target("pierce").is_empty(), "runs before v3 keep the plain add")

	# 3h · 에픽 rarity (2026-11-21): no 에픽 in shops or 1·2구역 elites; 3구역 elites rarely.
	var rare_run = new_run("burst", 17)
	var early_epics := 0
	var late_epics := 0
	var late_parts := 0
	for seed_value in range(1, 61):
		for case in [["shop", 0, false], ["shop", 1, false], ["shop", 3, false], ["combat", 0, true], ["combat", 1, true], ["combat", 2, true], ["combat", 3, true]]:
			var place := {"id": 1000 + seed_value * 13 + int(case[1]) * 7, "kind": str(case[0]), "region": int(case[1]), "floor": 5, "elite": bool(case[2])}
			for offer in Data.offers(place, seed_value, 0, "burst", [], [], [], [], int(rare_run.s.discovery_version), int(rare_run.s.get("focus_build_version", 0)), rare_run.model.s):
				if str(offer.type) != "part": continue
				var epic: bool = Content.part_grade(str(offer.id), rare_run.model.s) == V3.EPIC
				if int(case[1]) >= V3.EPIC_ELITE_REGION and bool(case[2]):
					late_parts += 1
					if epic: late_epics += 1
				elif epic: early_epics += 1
	check(early_epics == 0, "no 에픽 in shops or 1·2구역 elites over 60 seeds (%d)" % early_epics)
	check(late_epics > 0 and late_epics * 4 < late_parts, "3구역+ elites show an 에픽 now and then: %d of %d parts" % [late_epics, late_parts])

	# 3i · 총기별 밸런스 (2026-11-22, gun_balance_v3.gd): new runs read the tuned values; older runs do not.
	var Guns = preload("res://redesign/gun_balance_v3.gd")
	for gun in Guns.TABLE:
		var v3_spec: Dictionary = Content.weapon_spec({"gun": gun, "parts_version": V3.VERSION})
		var old_spec: Dictionary = Content.weapon_spec({"gun": gun})
		var all_match := true
		for key in Guns.TABLE[gun]:
			if v3_spec[key] != Guns.TABLE[gun][key] or old_spec[key] != Content.GUNS[gun][key]: all_match = false
		check(all_match, "%s: tuned %s on new runs, authored values before" % [gun, Guns.TABLE[gun]])
	var rivet = new_run("single", 17)
	check(Content.damage("pierce", rivet.model.s) == Content.damage("pierce", {"gun": "single"}) + 1, "리벳's attack bonus +2 reaches the damage")
	check(str(Content.weapon_spec(rivet.model.s).identity).contains("+2") and str(Content.weapon_spec({"gun": "heavy", "parts_version": 1}).identity).ends_with("공격탄 +1"), "the gun lines name the tuned bonus")
	var splinter_new: Dictionary = new_run("scatter", 17).model.s
	var splinter_old: Dictionary = splinter_new.duplicate(true)
	splinter_old.erase("parts_version")
	check(Content.capacity(splinter_new) == Content.capacity(splinter_old) + 1 and str(Content.weapon_spec({"gun": "scatter", "parts_version": 1}).text).contains("탄창 6칸"), "스플린터 magazine +1 and its text (%d → %d)" % [Content.capacity(splinter_old), Content.capacity(splinter_new)])

	# 4 · The shop and the old +2 work do not tune v3 drives.
	c.s.phase = "shop"; c.s.credits = 999
	check(not c.can_tune_drive() and not c.can_grow_drive(), "no shop 구동 정비 and no 구동 성장 work on v3")

	# 5 · The first boss offers three 희귀; the 2구역 boss three 에픽 (2026-11-20, after play: "1구역 클리어 후
	# 에픽은 좀 과한 것 같아").
	var r = new_run("deadbolt", 43)
	var boss0r: Dictionary = Data.nodes(0, int(r.s.seed), int(r.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
	r.s.region = 0; r.s.floor = boss0r.floor; r.s.node = boss0r.id; r.s.phase = "reward"; r.s.resolved = false
	var rare_offers: Array = r.part_rewards()
	check(r.boss_loot() and rare_offers.size() == 3 and rare_offers.all(func(id): return Content.part_grade(str(id), r.model.s) == 1), "first boss: three 희귀 offered %s" % [rare_offers])
	check(r.epic_offers().is_empty() and not r.reward_options().is_empty(), "no 에픽 at the first boss; the rounds stay")
	# First card spread (2026-11-23, docs/qa/reports/part_concentration_2026-11-23): a 철갑탄 deck gets one of its
	# own three fits first, and different seeds do not all lead with the same card.
	var firsts: Dictionary = {}
	var pierce_main := 0
	for seed_value in range(11, 41):
		var p = new_run("single", seed_value)
		p.model.s.deck = ["pierce", "pierce", "pierce_p2", "pierce", "charge", "basic_p2", "basic_p2", "basic_p2"]
		if Campaign.Economy.Choices.family(p.model.s) != "pierce": continue
		pierce_main += 1
		var pb: Dictionary = Data.nodes(0, int(p.s.seed), int(p.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
		p.s.region = 0; p.s.floor = pb.floor; p.s.node = pb.id; p.s.phase = "reward"; p.s.resolved = false
		var chest: Array = p.part_rewards()
		if not chest.is_empty(): firsts[str(chest[0])] = int(firsts.get(str(chest[0]), 0)) + 1
	check(pierce_main >= 20 and firsts.keys().all(func(id): return V3.RARE_FITS.pierce.has(id)), "철갑탄 deck: the first card is one of its fits %s" % [firsts])
	check(firsts.size() >= 2 and firsts.values().max() < pierce_main, "the first card varies by seed %s" % [firsts])
	V3.rare_fit_legacy = true
	var legacy = new_run("single", 17)
	legacy.model.s.deck = ["pierce", "pierce", "pierce_p2", "pierce", "charge", "basic_p2", "basic_p2", "basic_p2"]
	var lb: Dictionary = Data.nodes(0, int(legacy.s.seed), int(legacy.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
	legacy.s.region = 0; legacy.s.floor = lb.floor; legacy.s.node = lb.id; legacy.s.phase = "reward"; legacy.s.resolved = false
	check(str(legacy.part_rewards()[0]) == "opening", "measurement switch keeps the earlier first card (선두 격발기)")
	V3.rare_fit_legacy = false
	var b = new_run("deadbolt", 43)
	var boss: Dictionary = Data.nodes(1, int(b.s.seed), int(b.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
	b.s.region = 1; b.s.floor = boss.floor; b.s.node = boss.id; b.s.phase = "reward"; b.s.resolved = false
	var offers: Array = b.part_rewards()
	check(b.boss_loot() and offers.size() == 3 and offers.all(func(id): return Content.part_grade(str(id), b.model.s) == V3.EPIC), "2구역 boss: three 에픽 offered %s" % [offers])
	check(offers == b.part_rewards(), "the offer is the same on every look (seeded)")
	var pick := str(offers[0]) if not offers.is_empty() else ""
	check(not pick.is_empty() and b.reward(pick) and b.s.parts.has(pick) and b.is_equipped(pick), "taking an 에픽 adds and equips it")
	check(str(b.s.phase) == "gate", "the boss reward then opens the gate")

	# 6 · Older runs keep their grades and growth.
	var old = Campaign.new()
	old.start("burst", 17, 0, "balanced", 4, "carrier", true)
	old.model.s.erase("parts_version")
	check(Content.part_grade_name("third_striker", old.model.s) == "고급" and Content.part_grade_name("volley_drive", old.model.s) == "희귀", "older runs keep 일반 · 고급 · 희귀")
	old.s.parts.append_array(["volley_drive", "thermal_drive"])
	check(old.equip("volley_drive") and old.equip("thermal_drive"), "older runs equip several drives")
	check(roundtrip(old), "an older run saves and loads")

	print("PART GRADES V3 RULES COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
