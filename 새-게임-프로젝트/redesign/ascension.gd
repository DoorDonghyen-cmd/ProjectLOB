extends RefCounted
## 승천 — endgame ladder, 2026-11-15 (docs/direction/ascension-endgame.md).
## Shown like Slay the Spire 1 (user, 2026-11-16): "승천 7" by number only, each level one plain
## effect sentence, no rule names. The cycle story (the first winner keeps the summit; a nameless
## lower-district resident climbs next) lives only in scenes and objects, never in labels.
## Each level adds one rule; rules are cumulative. Every rule only changes an existing number and
## is visible before the player acts (forecast, price, HUD). Levels above MAX add enemy HP only
## (DEPTH_HP_STEP% per level past 20, region factor 40% in region 1 up to 120% in region 5).
const VERSION := 1
const MAX := 20
const DEPTH_HP_STEP := 5
const DEPTH_BAND := 5

## id, the one-line effect, and the numbers the campaign reads. Bands (11-15 baseline: the current
## 난도 walls at region 1~2, so early bands squeeze routes, economy and regions 3~5 first):
## 1~5 경로·경제, 6~10 압박·자원, 11~15 정예·보스 시계, 16~20 핵심 자원·정상.
## "from_region": first region index (0-based) the rule applies to; absent = every region.
## "early_half": regions 0~1 get half of the percent. "scaled": the launch-balance region factor.
const RULES := [
	{"level": 1, "id": "lean_pay", "text": "전투 보상이 2 Cr 줄어든다.", "reward_credits": -2},
	{"level": 2, "id": "late_patrol", "text": "3구역부터 일반 적의 체력이 10% 많다.", "hp_normal": 10, "from_region": 2},
	{"level": 3, "id": "prices", "text": "상점과 관문 가격이 15% 오른다.", "price_percent": 15},
	{"level": 4, "id": "elite_hp", "text": "정예의 체력이 12% 많다(1·2구역은 6%).", "hp_elite": 12, "early_half": true},
	{"level": 5, "id": "late_boss", "text": "3구역부터 보스의 체력이 10% 많다.", "hp_boss": 10, "from_region": 2},
	{"level": 6, "id": "quick_rearm", "text": "3구역부터 발사체 요격 뒤 다음 발사 준비가 20% 짧다.", "rearm_percent": -20, "from_region": 2},
	{"level": 7, "id": "costly_supply", "text": "비상 보급에 적 1행동이 더 걸린다.", "emergency_cost": 1},
	{"level": 8, "id": "gate_fee", "text": "관문 유료 정비가 6 Cr 더 비싸다.", "gate_price": 6},
	{"level": 9, "id": "patrol_hp", "text": "후반으로 갈수록 일반 적의 체력이 더 많다(1구역 +3% ~ 최종 구역 +9%).", "hp_normal": 8, "scaled": true},
	{"level": 10, "id": "elite_clock", "text": "정예의 첫 특수 행동이 1행동 빨리 온다.", "elite_clock": -1},
	{"level": 11, "id": "boss_clock", "text": "보스의 첫 특수 행동이 1행동 빨리 온다.", "boss_clock": -1},
	{"level": 12, "id": "leader_hp", "text": "정예와 보스의 체력이 10% 더 많다.", "hp_elite": 10, "hp_boss": 10},
	{"level": 13, "id": "near_reserve", "text": "증원이 3m 더 가까이 들어온다.", "reserve_approach": -3},
	{"level": 14, "id": "paid_work", "text": "공방 작업이 유료가 된다(12 Cr).", "workshop_price": 10},
	{"level": 15, "id": "quick_rearm2", "text": "모든 구역에서 발사체 요격 뒤 다음 발사 준비가 20% 더 짧다.", "rearm_percent": -20},
	{"level": 16, "id": "narrow", "text": "적이 2m 더 가까이서 시작한다.", "approach": -2},
	{"level": 17, "id": "heavy_overheat", "text": "과열되면 강제 냉각에 적 1행동이 더 걸린다.", "overheat_extra": 1},
	{"level": 18, "id": "empty_wallet", "text": "시작 크레딧이 20으로 줄어든다.", "start_credits": -10},
	{"level": 19, "id": "thin_cooling", "text": "열 한계가 1 낮아진다.", "heat_limit": -1},
	{"level": 20, "id": "summit_guard", "text": "최종전 적의 체력이 20% 더 많다.", "final_hp": 20},
]
## 제어반 일지: text notes on the first account-wide arrival at these levels.
const MILESTONES := [5, 10, 15, 20]

static func rule(level: int) -> Dictionary:
	for entry in RULES:
		if int(entry.level) == level: return entry
	return {}

static func active(level: int) -> Array:
	return RULES.filter(func(entry): return int(entry.level) <= mini(level, MAX))

static func depth(level: int) -> int:
	return maxi(0, level - MAX)

## Sum of one numeric key over the active rules (e.g. "hp_normal", "approach").
static func total(level: int, key: String) -> int:
	var sum := 0
	for entry in active(level): sum += int(entry.get(key, 0))
	return sum

## Enemy HP percent bonus for an encounter kind ("normal", "elite", "boss") before the region
## factor; depth adds DEPTH_HP_STEP per depth to every kind.
static func hp_bonus(level: int, kind: String, region: int = 4) -> int:
	return total_in(level, "hp_" + kind, region) + region_scaled(DEPTH_HP_STEP * depth(level), region)

## Like total(), for one region: skips rules that start later and halves early_half rules in
## regions 0~1 (rounded toward zero).
static func total_in(level: int, key: String, region: int) -> int:
	var sum := 0
	for entry in active(level):
		if region < int(entry.get("from_region", 0)): continue
		var value := int(entry.get(key, 0))
		if bool(entry.get("early_half", false)) and region <= 1: value = value / 2
		if bool(entry.get("scaled", false)): value = region_scaled(value, region)
		sum += value
	return sum

## The current launch-balance region factor: 40% of the step in region 1 up to 120% in region 5.
static func region_scaled(percent: int, region: int) -> int:
	return percent * (2 + clampi(region, 0, 4)) / 5

## Every DEPTH_BAND depths: one more action off pressure rearm (floor 4) and reward credits −1.
static func depth_bands(level: int) -> int:
	return depth(level) / DEPTH_BAND

## "승천 7" everywhere (badges, keys, results, map). 0 is the plain run.
static func label(level: int) -> String:
	return "기본 원정" if level <= 0 else "승천 %d" % level

static func title(level: int) -> String:
	return label(level)

## The sentence of this level's own rule (the second line of the selector key).
static func newest(level: int) -> String:
	if level <= 0: return "추가 규칙 없음"
	if level > MAX: return "모든 적의 체력이 %d%% 더 많다(구역마다 다름, 승천 20 규칙 포함)." % (DEPTH_HP_STEP * depth(level))
	return str(rule(level).get("text", ""))

# --- Application (2026-11-15). Campaign state: s.ascension_version + s.difficulty = 대.
# Combat model state: model.s.ascension_version, ascension_level, ascension_region (set at entry).
const LIMIT := 999

static func enabled(state: Dictionary) -> bool:
	return int(state.get("ascension_version", 0)) == VERSION

## The 대 a combat model plays under (0 when the run is not on the ladder).
static func level_of(state: Dictionary) -> int:
	return clampi(int(state.get("ascension_level", 0)), 0, LIMIT) if enabled(state) else 0

static func valid(state: Dictionary) -> bool:
	var version = state.get("ascension_version", 0)
	if not (version is int or version is float) or int(version) != version or int(version) < 0 or int(version) > VERSION: return false
	for key in ["ascension_level", "ascension_region"]:
		if not state.has(key): continue
		var value = state[key]
		if int(version) != VERSION or not (value is int or value is float) or int(value) != value: return false
		if int(value) < 0 or int(value) > (LIMIT if key == "ascension_level" else 4): return false
	if state.has("ascension_result") and not state.ascension_result is Dictionary: return false
	if state.has("ascension_kind") and (int(version) != VERSION or not str(state.ascension_kind) in ["normal", "elite", "boss"]): return false
	return true

## Shop, field supply and drive tuning prices (승천 3). Rounded up.
static func price(base: int, level: int) -> int:
	var percent := total(level, "price_percent")
	return base if percent == 0 else ceili(base * (100 + percent) / 100.0)

## Gate paid services (bag, copy, part): 물가 상승 and 정비 수수료.
static func gate_price(base: int, level: int) -> int:
	return price(base, level) + total(level, "gate_price")

## Workshop work (승천 14). 0 = the free work of the current game.
static func workshop_price(level: int) -> int:
	return price(total(level, "workshop_price"), level) if total(level, "workshop_price") > 0 else 0

## Credits taken from each combat reward (승천 1, then −1 every DEPTH_BAND levels past 20).
static func reward_cut(level: int) -> int:
	return -total(level, "reward_credits") + depth_bands(level)

static func start_credits(level: int) -> int:
	return total(level, "start_credits")

static func approach(level: int) -> int:
	return total(level, "approach")

static func reserve_approach(level: int) -> int:
	return total(level, "reserve_approach")

static func emergency_extra(level: int) -> int:
	return total(level, "emergency_cost")

static func overheat_extra(level: int) -> int:
	return total(level, "overheat_extra")

static func heat_limit_delta(level: int) -> int:
	return total(level, "heat_limit")

## Follow-up preparation after an interception for shooters that carry ranged_rearm.
## Percent rules for the region, then −1 per DEPTH_BAND; never below 4 (or the base if lower).
static func rearm(base: int, level: int, region: int) -> int:
	if level <= 0: return base
	var value := roundi(base * (100 + total_in(level, "rearm_percent", region)) / 100.0) - depth_bands(level)
	return maxi(mini(base, 4), value)

## Enemy HP for an encounter kind ("normal" / "elite" / "boss"); the final boss adds 정상의 경계.
static func hp_percent(level: int, kind: String, region: int, final_boss: bool = false) -> int:
	return 100 + hp_bonus(level, kind, region) + (total(level, "final_hp") if final_boss else 0)

static func harden(state: Dictionary, level: int, region: int, kind: String, final_boss: bool = false) -> void:
	var percent := hp_percent(level, kind, region, final_boss)
	if percent == 100: return
	for group in [state.get("enemies", []), state.get("reinforcements", [])]:
		for enemy in group:
			var hp := ceili(int(enemy.get("hp", 0)) * percent / 100.0)
			enemy.hp = hp
			enemy.max_hp = maxi(hp, ceili(int(enemy.get("max_hp", hp)) * percent / 100.0))

## 승천 10 / 11: the leader's first pattern comes one enemy action
## earlier. Only the opening clock moves (periods stay), so every zone's saved-state ranges hold.
const LEADER_SPECIES := ["chief_servant", "cupronickel_marquis", "closure_watch", "waterway_mother"]

static func hasten(state: Dictionary, level: int, kind: String) -> int:
	var key := "elite_clock" if kind == "elite" else "boss_clock" if kind == "boss" else ""
	if key.is_empty() or total(level, key) == 0: return 0
	var moved := 0
	for enemy in state.get("enemies", []):
		if not (str(enemy.get("rank", "")) in ["elite", "boss"] or str(enemy.get("species", "")) in LEADER_SPECIES): continue
		if enemy.has("windup") and enemy.has("windup_max") and int(enemy.windup) < int(enemy.windup_max) - 1:
			enemy.windup = int(enemy.windup) + 1; moved += 1
		if int(enemy.get("charge_max", 0)) > 0 and int(enemy.get("charge", 0)) < int(enemy.charge_max) - 1:
			enemy.charge = int(enemy.get("charge", 0)) + 1; moved += 1
		for field in ["command_left", "shield_open_left", "summon_left", "leap_left"]:
			if int(enemy.get(field, 0)) > 1:
				enemy[field] = int(enemy[field]) - 1; moved += 1
		if str(enemy.get("species", "")) == "closure_watch" and str(enemy.get("ranged_phase", "")) in ["guard", "prepare"] and int(enemy.get("ranged_left", 0)) > 1:
			enemy.ranged_left = int(enemy.ranged_left) - 1; moved += 1
	return moved

# --- Profile (2026-11-15): per-gun ladder. Additive keys; the old profile.ascension stays as the
# highest open 대 of any gun so the existing title/equipment screens and checks keep working.
#   ascension_open  {gun: highest open 대}     ascension_clear {gun: highest won 대}
#   ascension_best  {"gun:level": [region, floor]} ascension_notes [5, 10, ...] (제어반 일지)

## Highest open 대 for a gun. A profile from before the per-gun table opens every gun up to the
## old shared value (developer profiles); a release profile starts at 0.
static func open_level(profile: Dictionary, gun: String) -> int:
	var table: Dictionary = profile.get("ascension_open", {})
	if table.is_empty(): return clampi(int(profile.get("ascension", 0)), 0, LIMIT)
	return clampi(int(table.get(gun, 0)), 0, LIMIT)

static func clear_level(profile: Dictionary, gun: String) -> int:
	return int(profile.get("ascension_clear", {}).get(gun, -1))

## Settle one finished run on the ladder. Returns what the results screen shows:
## {"opened": level} when a new level opened, {"note": level} when a 제어반 일지 was earned,
## {"best": true} when this 대's furthest point improved.
static func record(profile: Dictionary, gun: String, level: int, won: bool, region: int, floor_index: int, region_count: int = 5) -> Dictionary:
	var result := {}
	if not profile.has("ascension_open") or profile.ascension_open.is_empty():
		var start := clampi(int(profile.get("ascension", 0)), 0, LIMIT)
		profile.ascension_open = {}
		if start > 0:
			for id in ["single", "burst", "scatter", "heavy", "amplifier", "rewinder", "deadbolt"]: profile.ascension_open[id] = start
	for key in ["ascension_clear", "ascension_best"]:
		if not profile.has(key): profile[key] = {}
	if not profile.has("ascension_notes"): profile.ascension_notes = []
	var key := "%s:%d" % [gun, level]
	var reached := [region_count, 0] if won else [region, floor_index]
	var before: Array = profile.ascension_best.get(key, [-1, -1])
	if reached[0] > int(before[0]) or (reached[0] == int(before[0]) and reached[1] > int(before[1])):
		profile.ascension_best[key] = reached
		result.best = true
	if won:
		profile.ascension_clear[gun] = maxi(clear_level(profile, gun), level)
		if level >= open_level(profile, gun) and level < LIMIT:
			profile.ascension_open[gun] = level + 1
			result.opened = level + 1
			if MILESTONES.has(level + 1) and not profile.ascension_notes.any(func(n): return int(n) == level + 1):
				profile.ascension_notes.append(level + 1)
				result.note = level + 1
	var highest := 0
	for id in profile.ascension_open: highest = maxi(highest, int(profile.ascension_open[id]))
	profile.ascension = maxi(int(profile.get("ascension", 0)), highest)
	return result

static func valid_profile(profile: Dictionary, guns: Dictionary) -> bool:
	for key in ["ascension_open", "ascension_clear"]:
		if not profile.has(key): continue
		if not profile[key] is Dictionary: return false
		for gun in profile[key]:
			var value = profile[key][gun]
			if not guns.has(gun) or not (value is int or value is float) or int(value) != value or int(value) < 0 or int(value) > LIMIT: return false
	for gun in profile.get("ascension_clear", {}):
		if int(profile.ascension_clear[gun]) >= open_level(profile, gun): return false
	if profile.has("ascension_best"):
		if not profile.ascension_best is Dictionary: return false
		for key in profile.ascension_best:
			var parts: PackedStringArray = str(key).split(":")
			var spot = profile.ascension_best[key]
			if parts.size() != 2 or not guns.has(parts[0]) or not parts[1].is_valid_int() or not spot is Array or spot.size() != 2: return false
			if int(spot[0]) < 0 or int(spot[0]) > 6 or int(spot[1]) < 0 or int(spot[1]) > 20: return false
	if profile.has("ascension_notes"):
		if not profile.ascension_notes is Array: return false
		for note in profile.ascension_notes:
			if not MILESTONES.has(int(note)): return false
	if profile.has("master_seen") and not profile.master_seen is bool: return false
	return true

## 제어반 일지 (draft text, 2026-11-16). Account-wide, the first time any gun opens the level.
const NOTES := {
	5: {"title": "제어반 일지 1", "text": "밸브 전부 열어 둠. 부품값 부족, 작업 보수 줄임. 다음 사람에게: 이건 나중에 되돌릴 것."},
	10: {"title": "제어반 일지 2", "text": "명단 고침. 한 줄 넣고 한 줄 지움. 지운 줄 옆에 연필로 '다음에'."},
	15: {"title": "제어반 일지 3", "text": "손잡이에 장갑이 겹겹이 걸려 있다. 손목 안쪽마다 긁은 이름. 대여 총 개머리의 이름과 같은 손버릇."},
	20: {"title": "제어반 일지 4", "text": "친위대 지시서 맨 아래 서명 칸 스무 개. 마지막 칸은 비어 있다."},
}

## What the ascension changed on one enemy of the current fight, for the enemy detail (7-4).
static func applied_lines(state: Dictionary, enemy: Dictionary) -> Array:
	var level := level_of(state)
	if level <= 0: return []
	var kind := str(state.get("ascension_kind", "normal"))
	var region := int(state.get("ascension_region", 0))
	var result: Array = []
	var percent := hp_percent(level, kind, region, kind == "boss" and region == 4) - 100
	if percent > 0: result.append("체력 +%d%%" % percent)
	var leader := str(enemy.get("rank", "")) in ["elite", "boss"] or str(enemy.get("species", "")) in LEADER_SPECIES
	if leader and ((kind == "elite" and total(level, "elite_clock") != 0) or (kind == "boss" and total(level, "boss_clock") != 0)):
		result.append("첫 특수 행동 1행동 빨리")
	if enemy.has("ranged_rearm") and total_in(level, "rearm_percent", region) != 0:
		result.append("재발사 준비 %d행동" % int(enemy.ranged_rearm))
	return result

# --- Story (user-confirmed concept 2026-11-15, wording 2026-11-16). The first winner keeps the summit;
# a later run is a nameless resident of a lower district. Told by labels, short lines and objects
# (the rental gun's names, the gloves on the lever) in the base game's register; never explained.
## [district, facility, subject particle, object particle]
const PLACES := [
	["아래 배수 골목", "펌프", "가", "를"],
	["녹슨 계단촌", "난방 코일", "이", "을"],
	["보일러 밑 다섯째 줄", "급수 밸브", "가", "를"],
	["빨래 굴뚝 마을", "환기 팬", "이", "을"],
	["옛 승강장 천막", "전등 분기", "가", "를"],
	["물탱크 그늘", "정수 필터", "가", "를"],
]

static func place(seed_value: int) -> Array:
	return PLACES[posmod(seed_value, PLACES.size())]

static func objective(level: int, seed_value: int) -> String:
	var at := place(seed_value)
	return "정상 제어실에서 %s의 %s%s 다시 돌린다." % [at[0], at[1], at[3]]

static func departure_beats(level: int, seed_value: int) -> Array:
	var at := place(seed_value)
	return [
		{"title": "%s %s 정지." % [at[0], at[1]], "text": "수리 요청서 세 장이 반려 도장을 받고 돌아왔다.\n벽에서 대여 총을 내린다. 개머리에 이름이 %d개 긁혀 있다." % level, "action": "총을 든다"},
		{"title": "중앙 회신.", "text": "등록 목록 외 구역. 공급 대상 아님.", "action": "회신 확인"},
		{"title": "고칠 곳은 저 위에 있다.", "text": "옆집 사람: “불은 내가 지킬게. 꼭 내려와.”", "action": "원정 시작"},
	]

static func departure_place(seed_value: int) -> String:
	return "출발 전 · " + str(place(seed_value)[0])

static func final_order(_level: int) -> String:
	return "중앙 명령\n기존 공급 목록 유지"

## One summit line: the gloves left on the lever (the last keeper is never named).
static func gloves(level: int) -> String:
	if level <= 1: return "제어반 손잡이에 정비소 장갑 한 켤레가 걸려 있다."
	if level < 10: return "제어반 손잡이에 장갑이 %d켤레 걸려 있다." % level
	return "제어반 손잡이에 장갑이 겹겹이 걸려 있다."

static func summit(level: int, seed_value: int) -> Dictionary:
	var at := place(seed_value)
	return {"title": "아직, 저 아래에 사람들이 산다.", "text": "%s\n옛 공급 목록을 불러오면 %s 같은 곳은 다시 닫힌다. 차단 명령을 지우고 밸브를 돌려주자." % [gloves(level), at[0]]}

static func homecoming(level: int, seed_value: int) -> Dictionary:
	var at := place(seed_value)
	return {"place": "귀환 · " + str(at[0]), "title": "%s에 불이 들어왔다." % at[0], "text": "옆집에서 연락이 온다. “불 들어왔어. 언제 내려와?”\n제어반 손잡이에 장갑 한 켤레가 더 걸렸다."}

## The account's first win (opened 승천 1 while no gun had any): one extra scene after the homecoming.
const MASTER_SEAT := {"place": "귀환 이후 · 정상 수동제어실", "title": "제어반 손잡이에 장갑이 걸렸다.", "text": "정비소 동료: “며칠만 지키고 온다더니.”\n중앙 기록: 현장 관리자 1명 등록.", "action": "원정 결과 보기"}

static func first_master(run_state: Dictionary, profile: Dictionary) -> bool:
	if not enabled(run_state) or int(run_state.get("difficulty", 0)) != 0: return false
	if int(run_state.get("ascension_result", {}).get("opened", 0)) != 1: return false
	for gun in profile.get("ascension_open", {}):
		if gun != str(run_state.get("gun", "")) and int(profile.ascension_open[gun]) > 0: return false
	return true

## The base price of a stocked (already charged) price, for the "승천 +N Cr" note. Prices rise
## strictly with the base, so the first base that charges to this price is the only one.
static func base_price(charged: int, level: int) -> int:
	if total(level, "price_percent") == 0: return charged
	for base in range(1, charged + 1):
		if price(base, level) == charged: return base
	return charged
