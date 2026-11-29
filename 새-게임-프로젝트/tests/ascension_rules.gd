extends SceneTree
## 승천 (ascension.gd) rule checks, 2026-11-15. The rule table, the campaign hooks
## (start credits, prices, reward credits, encounter HP and distances, rearm) and the combat-model
## hooks (비상 보급, 과열, 열 한계, saved-state validation). Off the ladder nothing changes.
const Campaign = preload("res://redesign/campaign.gd")
const Model = preload("res://redesign/model.gd")
const Content = preload("res://redesign/content.gd")
const Ascension = preload("res://redesign/ascension.gd")
const Ranged = preload("res://redesign/ranged.gd")
const Overheat = preload("res://redesign/overheat_cost.gd")
var checks := 0
var failures: Array = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)

func ladder(level: int, gun: String = "single", seed_value: int = 17, on: bool = true):
	var c = Campaign.new()
	c.profile.ascension = level
	c.start(gun, seed_value, level, "balanced", 4, "carrier", true)
	if on: c.begin_ascension()
	return c

## Enter the first combat on the map; returns the campaign in combat.
func first_combat(c):
	for option in c.choices():
		if str(option.kind) == "combat" and not option.get("elite", false):
			c.enter(int(option.id)); c.sync_combat(); return c
	return c

func roundtrip(c) -> bool:
	var data: Dictionary = JSON.parse_string(JSON.stringify({"state": c.s, "model": c.model.s, "profile": c.profile}))
	var other = Campaign.new()
	return other.restore_state(data) if other.has_method("restore_state") else true

func Economy_price() -> int:
	return preload("res://redesign/run_economy.gd").GATE_PART_PRICE

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/ascension_20261115/"): quit(2); return
	# Table.
	check(Ascension.RULES.size() == 20, "20 rules")
	var levels: Array = Ascension.RULES.map(func(r): return int(r.level))
	check(levels == range(1, 21), "one rule per level 1~20 in order")
	check(Ascension.label(0) == "기본 원정" and Ascension.label(7) == "승천 7" and Ascension.title(7) == "승천 7", "labels: 승천 N only")
	check(Ascension.newest(7) == "비상 보급에 적 1행동이 더 걸린다." and Ascension.newest(23).begins_with("모든 적의 체력이 15% 더 많다") and Ascension.newest(0) == "추가 규칙 없음", "one plain sentence per level")
	check(Ascension.RULES.all(func(r): return not r.has("name") and str(r.text).ends_with(".")), "no rule names; every rule is one sentence")
	# The numbers written in the sentences are the numbers the rules apply (2026-11-16 reading check).
	check(Ascension.total_in(9, "hp_normal", 0) - Ascension.total_in(8, "hp_normal", 0) == 3 and Ascension.total_in(9, "hp_normal", 4) - Ascension.total_in(8, "hp_normal", 4) == 9 and str(Ascension.rule(9).text).contains("1구역 +3% ~ 5구역 +9%"), "승천 9 sentence matches its region values")
	check(Ascension.workshop_price(14) == 12 and str(Ascension.rule(14).text).contains("12 Cr"), "승천 14 sentence shows the price paid")
	check(Ascension.hp_bonus(4, "elite", 1) == 6 and str(Ascension.rule(4).text).contains("6%") and str(Ascension.rule(4).text).contains("12%"), "승천 4 sentence matches")
	check(Ascension.rearm(15, 6, 3) == 12 and str(Ascension.rule(6).text).contains("20%"), "승천 6 sentence matches")
	check(not str(Ascension.rule(3).text).contains("공방") and Ascension.workshop_price(13) == 0, "승천 3 does not promise a workshop price while work is free")
	for entry in Ascension.RULES: check(not str(entry.text).contains("단단") and not str(entry.text).contains("패턴"), "plain player words in 승천 %d" % int(entry.level))
	check(Ascension.active(7).size() == 7 and Ascension.active(40).size() == 20, "rules accumulate, none added after 20")
	check(Ascension.hp_bonus(1, "normal", 4) == 0 and Ascension.hp_bonus(2, "normal", 1) == 0 and Ascension.hp_bonus(2, "normal", 2) == 10, "후반 순찰 starts at region 3")
	check(Ascension.hp_bonus(4, "elite", 1) == 6 and Ascension.hp_bonus(4, "elite", 2) == 12, "정예 강화 is half in regions 1~2")
	check(Ascension.hp_bonus(20, "normal", 0) == 3 and Ascension.hp_bonus(20, "normal", 4) == 19, "단단한 순찰 uses the region factor")
	check(Ascension.hp_percent(20, "boss", 4, true) == 140, "final boss at 20대: +20 boss +20 정상의 경계")
	check(Ascension.hp_bonus(25, "boss", 4) == 20 + 30, "levels past 20: +5% × 5 with the region factor")
	check(Ascension.price(20, 2) == 20 and Ascension.price(20, 3) == 23, "물가 상승 from 3대, rounded up")
	check(Ascension.base_price(23, 3) == 20 and Ascension.base_price(35, 3) == 30 and Ascension.base_price(23, 2) == 23, "base price behind a 물가 상승 price")
	check(Ascension.gate_price(18, 7) == 21 and Ascension.gate_price(18, 8) == 27, "정비 수수료 from 8대")
	check(Ascension.workshop_price(13) == 0 and Ascension.workshop_price(14) == 12, "유료 공방 from 14대 (물가 상승 포함)")
	check(Ascension.reward_cut(0) == 0 and Ascension.reward_cut(1) == 2 and Ascension.reward_cut(25) == 3, "reward cut: 2, +1 per 5 levels past 20")
	check(Ascension.rearm(10, 5, 1) == 10 and Ascension.rearm(15, 6, 3) == 12 and Ascension.rearm(10, 15, 1) == 8 and Ascension.rearm(18, 15, 4) == 11, "rearm by region and 대")
	check(Ascension.rearm(10, 60, 4) >= 4 and Ascension.rearm(2, 30, 4) == 2, "rearm never below 4 (or a lower base)")
	# Campaign: start credits and the ladder flag.
	var base = ladder(0, "single", 17, false)
	var zero = ladder(0)
	var wallet = ladder(18)
	check(not Ascension.enabled(base.s) and Ascension.enabled(zero.s), "begin_ascension puts the run on the ladder")
	check(int(zero.s.credits) == int(base.s.credits) and int(wallet.s.credits) == int(base.s.credits) - 10, "빈 지갑 from 18대 only")
	check(zero.charge(20) == 20 and ladder(3).charge(20) == 23 and base.charge(20) == 20, "campaign prices")
	check(ladder(8).gate_charge(18) == 27 and base.gate_charge(18) == 18, "campaign gate prices")
	check(ladder(14).workshop_charge() == 12 and zero.workshop_charge() == 0, "campaign workshop price")
	# Encounter: same seed, 기본 on the ladder equals off the ladder; 20대 changes HP and distance.
	var off = first_combat(ladder(0, "single", 17, false))
	var on0 = first_combat(ladder(0))
	var top = first_combat(ladder(20))
	check(off.s.phase == "combat" and on0.s.phase == "combat" and top.s.phase == "combat", "first combat entered")
	var hp := func(c): return c.model.s.enemies.map(func(e): return int(e.hp))
	var far := func(c): return c.model.s.enemies.map(func(e): return int(e.distance))
	check(hp.call(off) == hp.call(on0) and far.call(off) == far.call(on0), "기본 원정 on the ladder = the current game")
	check(int(top.model.s.ascension_level) == 20 and int(top.model.s.ascension_region) == 0, "model carries 대 and region")
	var expected_hp: Array = off.model.s.enemies.map(func(e): return ceili(int(e.hp) * Ascension.hp_percent(20, "normal", 0) / 100.0))
	check(hp.call(top) == expected_hp, "20대 region-1 normal HP")
	var expected_far: Array = off.model.s.enemies.map(func(e): return maxi(6, int(e.distance) - 2))
	check(far.call(top) == expected_far, "좁은 통로 −2m")
	var reserve_off: Array = off.model.s.reinforcements.map(func(e): return int(e.distance))
	var reserve_top: Array = top.model.s.reinforcements.map(func(e): return int(e.distance))
	check(reserve_top == reserve_off.map(func(d): return maxi(6, d - 3)), "가까운 증원 −3m")
	# Combat model rules.
	var plain = Model.new(); plain.s = Model.simulation_state(off.model.s)
	var hard = Model.new(); hard.s = Model.simulation_state(top.model.s)
	check(hard.emergency_cost() == plain.emergency_cost() + 1, "비싼 보급 +1행동")
	check(Overheat.extra(hard.s) == Overheat.extra(plain.s) + 1, "무거운 과열 +1행동")
	check(Content.heat_limit(hard.s) == Content.heat_limit(plain.s) - 1, "얇은 방열 −1")
	var mid = first_combat(ladder(16))
	var mid_model = Model.new(); mid_model.s = Model.simulation_state(mid.model.s)
	check(Content.heat_limit(mid_model.s) == Content.heat_limit(plain.s) and Overheat.extra(mid_model.s) == Overheat.extra(plain.s) + 0, "16대: no 과열 or 열 한계 rule yet")
	# Enemy detail: what the ascension changed on this enemy.
	check(Ascension.applied_lines(top.model.s, top.model.s.enemies[0]) == ["체력 +3%"] and str(top.model.s.ascension_kind) == "normal", "20대 region-1 normal enemy detail")
	check(Ascension.applied_lines(off.model.s, off.model.s.enemies[0]).is_empty(), "no ascension line off the ladder")
	check(Ascension.applied_lines({"ascension_version": 1, "ascension_level": 11, "ascension_region": 4, "ascension_kind": "boss"}, {"rank": "boss"}) == ["체력 +10%", "첫 특수 행동 1행동 빨리"], "11대 final boss detail (후반 보스 +10, 정상의 경계는 20대)")
	# Saved state: the model validates 대 fields; a forged level on an off-ladder model is rejected.
	var copy = Model.new()
	check(copy.restore_state(JSON.parse_string(JSON.stringify(top.model.s))), "20대 combat state restores")
	var forged: Dictionary = JSON.parse_string(JSON.stringify(off.model.s)); forged.ascension_level = 5
	check(not Model.new().restore_state(forged), "대 fields without the ladder version are rejected")
	var bad: Dictionary = JSON.parse_string(JSON.stringify(top.model.s)); bad.ascension_region = 9
	check(not Model.new().restore_state(bad), "region out of range rejected")
	# Rearm in validation: a foundry shooter at 15대 in region 2 carries 8, not 10.
	var shooter := {"kind": "spitter", "species": "pressure_worker", "foundry_version": 1, "hp": 9, "max_hp": 9, "def": 0, "speed": 0, "distance": 46, "burn": 0, "ranged_phase": "prepare", "ranged_left": 2, "ranged_rearm": 8}
	var state := {"enemies": [shooter], "reinforcements": [], "projectiles": [], "projectile_serial": 0, "phase": "ready", "ascension_version": 1, "ascension_level": 15, "ascension_region": 1}
	check(Ranged.valid_state(state), "rearm 8 valid at 15대 region 2")
	shooter.ranged_rearm = 10
	check(not Ranged.valid_state(state), "rearm 10 rejected at 15대 region 2")
	state.erase("ascension_level"); state.erase("ascension_region"); state.erase("ascension_version")
	check(Ranged.valid_state(state), "rearm 10 valid off the ladder")
	# 서두르는 지휘 / 서두르는 보스: only the opening clock of leaders moves.
	var warden := {"rank": "elite", "windup": 0, "windup_max": 2}
	var ruler := {"rank": "boss", "command_left": 4}
	var mother := {"species": "waterway_mother", "summon_left": 3, "leap_left": 2}
	var gate := {"species": "closure_watch", "ranged_phase": "guard", "ranged_left": 2}
	var escort := {"command_left": 4}
	check(Ascension.hasten({"enemies": [warden]}, 9, "elite") == 0 and int(warden.windup) == 0, "9대: elite clock unchanged")
	check(Ascension.hasten({"enemies": [warden, escort]}, 10, "elite") == 1 and int(warden.windup) == 1 and int(escort.command_left) == 4, "10대: elite first rush one action earlier, escorts unchanged")
	check(Ascension.hasten({"enemies": [ruler]}, 10, "boss") == 0, "10대: boss clock unchanged")
	Ascension.hasten({"enemies": [ruler, mother, gate]}, 11, "boss")
	check(int(ruler.command_left) == 3 and int(mother.summon_left) == 2 and int(mother.leap_left) == 1 and int(gate.ranged_left) == 1, "11대: boss first patterns one action earlier")
	# Campaign save round trip above the old 난도 cap of 10.
	var deep = ladder(25)
	check(int(deep.s.difficulty) == 25, "대 above 10 kept")
	var path := "user://ascension_rules_save.json"
	check(deep.save(path) == OK and Campaign.new().restore(path), "25대 campaign save restores")
	# Reward credits: 빠듯한 보수 −2 against 기본.
	var won0 = first_combat(ladder(0)); var won1 = first_combat(ladder(1))
	check(won1.credit_reward() == won0.credit_reward() - 2 or won0.credit_reward() <= 10, "빠듯한 보수 −2 (above the floor of 8)")
	# Per-gun profile: open, clear, best, 제어반 일지, migration and validation.
	var fresh := Campaign.defaults()
	var first := Ascension.record(fresh, "single", 0, true, 4, 10)
	check(int(first.get("opened", -1)) == 1 and Ascension.open_level(fresh, "single") == 1 and Ascension.open_level(fresh, "burst") == 0, "first win opens 1대 for that gun only")
	check(int(fresh.ascension) == 1 and Ascension.clear_level(fresh, "single") == 0, "shared value = highest open; clear = 기본")
	fresh.ascension_open.single = 4
	var fifth := Ascension.record(fresh, "single", 4, true, 4, 10)
	check(int(fifth.get("opened", -1)) == 5 and int(fifth.get("note", -1)) == 5 and fresh.ascension_notes == [5], "승천 5 opens with the first 제어반 일지")
	var again := Ascension.record(fresh, "burst", 0, true, 4, 10)
	fresh.ascension_open.burst = 4
	var burst5 := Ascension.record(fresh, "burst", 4, true, 4, 10)
	check(not burst5.has("note") and fresh.ascension_notes == [5], "the record is account-wide, once")
	var lower := Ascension.record(fresh, "single", 2, true, 4, 10)
	check(not lower.has("opened") and Ascension.open_level(fresh, "single") == 5, "a lower 대 win opens nothing")
	var lost := Ascension.record(fresh, "single", 5, false, 2, 4)
	check(not lost.has("opened") and lost.get("best", false) and fresh.ascension_best["single:5"] == [2, 4], "a loss keeps the furthest point")
	check(not Ascension.record(fresh, "single", 5, false, 1, 3).get("best", false), "a shorter run does not replace the best")
	check(Ascension.valid_profile(fresh, Content.GUNS), "settled profile valid")
	var broken: Dictionary = fresh.duplicate(true); broken.ascension_notes = [6]
	check(not Ascension.valid_profile(broken, Content.GUNS), "unknown 기록 rejected")
	broken = fresh.duplicate(true); broken.ascension_open["laser"] = 3
	check(not Ascension.valid_profile(broken, Content.GUNS), "unknown gun rejected")
	broken = fresh.duplicate(true); broken.ascension_clear.single = 9
	check(not Ascension.valid_profile(broken, Content.GUNS), "clear at or above open rejected")
	var old := Campaign.defaults(); old.ascension = 7
	check(Ascension.open_level(old, "deadbolt") == 7, "an old shared value opens every gun (developer profile)")
	Ascension.record(old, "deadbolt", 7, true, 4, 10)
	check(Ascension.open_level(old, "deadbolt") == 8 and Ascension.open_level(old, "single") == 7, "migration keeps the other guns")
	# Campaign: the run is clamped to the gun's own ladder, and settle records it.
	var per = Campaign.new()
	per.profile = fresh.duplicate(true)
	per.start("burst", 17, 9, "balanced", 4, "carrier", true)
	per.begin_ascension()
	check(int(per.s.difficulty) == Ascension.open_level(fresh, "burst"), "start clamps to the gun's open 대")
	per.settle(true)
	check(int(per.s.ascension_result.get("opened", -1)) == Ascension.open_level(fresh, "burst") + 1, "settle opens the next 대")
	# A settled run is not a resumable save; carry the settled profile into the next run instead.
	var next = Campaign.new()
	next.profile = per.profile.duplicate(true)
	next.start("burst", 18, 99, "balanced", 4, "carrier", true)
	next.begin_ascension()
	check(int(next.s.difficulty) == Ascension.open_level(per.profile, "burst"), "next run starts at the newly opened 대")
	check(next.save("user://ascension_profile_save.json") == OK and Campaign.new().restore("user://ascension_profile_save.json"), "per-gun profile and ladder run restore")
	# Found by the ladder measurement (2026-11-15), not an ascension rule: 리벳 pulls a round to the back of the
	# magazine; a 마지막 발 고정 round must stay last or the saved state is rejected.
	var rivet = first_combat(ladder(0, "single"))
	var gun_model = rivet.model
	gun_model.s.magazine = ["basic_p2", "basic_p3", "vent_c"]
	gun_model.s.magazine_ejected = 0
	check(Content.anchor("vent_c") == "last", "vent_c is a 마지막 발 고정 round")
	check(gun_model.eject_magazine_rounds([0]) and gun_model.s.magazine == ["basic_p3", "basic_p2", "vent_c"], "리벳 pull keeps 마지막 발 고정 last")
	check(Content.valid_stack(gun_model.s.magazine, Content.capacity(gun_model.s)), "magazine after the pull passes the saved-stack check")
	# 스플린터 첫 관문 (사용자 결정 2026-11-15): the paid gate service offers the 연쇄 구동핵.
	for case in [["scatter", true], ["single", false]]:
		var at_gate = ladder(0, str(case[0]))
		at_gate.s.phase = "gate"; at_gate.s.resolved = true; at_gate.s.boss_loot_paid = true; at_gate.s.credits = 40
		# 파츠 등급 v3 (2026-11-20): the first boss's 에픽 3택 1 leads with the gun's own drive, so the
		# 스플린터 gets its 연쇄 구동핵 there and the gate sells no part; older runs keep the gate offer.
		if at_gate.model.s.get("parts_version", 0) >= 1:
			check(at_gate.gate_part_offer().is_empty(), "%s: the v3 gate sells no part" % case[0])
			var boss_run = ladder(0, str(case[0]))
			var boss_node: Dictionary = preload("res://redesign/campaign_content.gd").nodes(1, int(boss_run.s.seed), int(boss_run.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
			boss_run.s.region = 1; boss_run.s.floor = boss_node.floor; boss_run.s.node = boss_node.id; boss_run.s.phase = "reward"; boss_run.s.resolved = false
			var epics: Array = boss_run.epic_offers()
			# 후반 고착 풀기 (2026-11-23): the chest no longer leads with the gun's own drive; one of the
			# three is a drive (part_grades_v3.gd epic_chest).
			check(epics.size() == 3 and epics.any(func(id): return preload("res://redesign/content.gd").DRIVE_PARTS.has(str(id))), "%s's 2구역 boss chest holds a drive (got %s)" % [case[0], epics])
			continue
		var offer: String = at_gate.gate_part_offer()
		if case[1]:
			check(offer == "volley_drive", "splinter's first gate offers the 연쇄 구동핵 (got %s)" % offer)
			check(at_gate.buy_gate_part(offer) and at_gate.s.parts.has("volley_drive") and int(at_gate.s.credits) == 40 - Economy_price(), "splinter buys it at the gate price")
		else:
			check(offer != "volley_drive", "other guns keep the fitting 고급 파츠 offer (got %s)" % offer)
	print("ASCENSION RULES COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
