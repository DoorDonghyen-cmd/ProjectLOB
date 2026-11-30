extends RefCounted
## Run-long gate modifications; no part slot or core-growth replacement.
const Ammo = preload("res://redesign/content.gd")
const VERSION := 1
const Roles=preload("res://redesign/combat_roles.gd")
const MAX_LEVEL := 2
const Growth = preload("res://redesign/core_growth.gd")
const GrowthV2 = preload("res://redesign/growth_structure.gd")
const NAMES := {"thermal":"축열 변환기", "chain":"연쇄 격발기", "production":"전용 탄약 생산권", "growth":"코어 성장 확장", "cadence":"급탄 기구 확장", "efficiency":"저발열 약실", "conduction":"전이 회로 확장", "mastery":"탄종 숙련", "mastery_basic":"일반탄 숙련", "mastery_support":"보조 숙련", "drive":"구동 강화", "magazine":"탄창 확장"}

static func level(state: Dictionary, id: String) -> int:
	if Ammo.AmmoV3.is_mastery_option(id): return Ammo.AmmoV3.mastery_now(state, id)
	return int(state.get("gate_mods", {}).get(id, 0))

## A gate option's card title (탄환 v3 계열 숙련 included).
static func name_of(id: String, state: Dictionary) -> String:
	if Ammo.AmmoV3.is_mastery_option(id): return Ammo.AmmoV3.mastery_name(state, id, Ammo.AMMO)
	return str(NAMES.get(id, id))

## The short line under a gate card's title.
static func tagline(id: String, state: Dictionary) -> String:
	if Ammo.AmmoV3.is_mastery_option(id):
		return "%s 카드 전부 · 갈래를 정하면 다시 골라 강화" % str(Ammo.AMMO.get(Ammo.AmmoV3.parse_option(state, id)[0], {}).get("name", ""))
	return str({"thermal":"냉각한 열을 첫 발의 피해로", "chain":"처치할수록 남은 탄이 강하게", "production":"선택한 특수탄을 덱의 주력으로", "cadence":"한 번에 더 많은 탄을 선택", "efficiency":"같은 열로 더 오래 사격", "conduction":"처치 전이의 대상 수를 확장", "drive":"장착한 구동을 키움", "mastery":"주력 계열을 키움", "mastery_support":"지원 계열을 키움", "mastery_basic":"일반탄을 키움", "magazine":"한 탄창에 더 많은 탄"}.get(id, ""))

static func charge_limit(state: Dictionary) -> int:
	return [0, 6, 10][clampi(level(state,"thermal"),0,MAX_LEVEL)]

static func chain_limit(state: Dictionary) -> int:
	return [100, 175, 200][clampi(level(state,"chain"),0,MAX_LEVEL)]

static func chain_percent(state: Dictionary) -> int:
	return mini(chain_limit(state),100+25*int(state.get("gate_chain",0)))

static func begin(state: Dictionary) -> void:
	if not state.has("gate_mods"): return
	state.gate_charge = 0
	state.gate_chain = 0

static func after_reload(state: Dictionary, before: int, after: int, forced: bool) -> void:
	if not state.has("gate_mods"): return
	state.gate_chain = 0
	state.gate_charge = 0 if forced or state.phase not in ["plan","ready"] else mini(charge_limit(state), maxi(0,before-after))

static func specimens(deck: Array) -> Array:
	var result: Array = []
	for value in deck:
		var id := str(value)
		if Ammo.grade(id)==0 and Ammo.source_id(id)!="basic" and not Ammo.is_temporary(id) and not result.has(id): result.append(id)
	return result

static func basics(deck: Array) -> Array:
	return deck.filter(func(id): return Ammo.source_id(str(id))=="basic" and Ammo.grade(str(id))<=0 and not Ammo.is_temporary(str(id)))

static func options(state: Dictionary, late_growth: bool = false) -> Array:
	var result: Array = []
	# 탄환 v3 관문 정리: 탄창 확장 joins 급탄 기구 as the 총기 개조 pair (curate keeps six cards).
	# 복장별 탄창 (ammo_v3 8): the magazine is the outfit's, so only version 7 runs offer 탄창 확장.
	var gun_mods: Array = (["magazine"] if Ammo.AmmoV3.tidy_gate(state) and not Ammo.AmmoV3.outfit_magazines(state) else []) + ["cadence","efficiency","conduction","chain"]
	for id in (gun_mods if Roles.enabled(state) else ["thermal","chain"]):
		if id=="cadence" and state.get("gun","")=="amplifier":continue
		if id=="conduction" and Roles.builds(state) and not Ammo.active_parts(state).any(func(part):return part in ["volley_drive","siege_drive"]):continue
		if level(state,id)<MAX_LEVEL: result.append(id)
	if can_grow_drive(state): result.append("drive")
	# 탄환 v3: the family branches (ammo_v3.gd 계열 숙련) replace 탄종 숙련 / 보조 숙련.
	if Ammo.AmmoV3.enabled(state): result.append_array(Ammo.AmmoV3.mastery_options(state, Ammo.AMMO))
	else:
		if GrowthV2.can_master(state): result.append("mastery")
		if GrowthV2.can_master_support(state): result.append("mastery_support")
	# 파츠 등급 v3: the gate sets direction only; 생산권 overlaps the 공방 탄종 교체.
	if basics(state.deck).size()>=3 and not specimens(state.deck).is_empty() and not Ammo.PartsV3.enabled(state): result.append("production")
	if late_growth and not GrowthV2.enabled(state) and Growth.enabled(state) and level(state,"growth")<Growth.MAX_UPGRADES and (not Roles.builds(state) or Ammo.active_parts(state).any(func(part):return part in ["volley_drive","siege_drive","thermal_drive"])): result.append("growth")
	return result

## 탄환 v3 관문 정리 (ammo_v3.gd GATE_VERSION): at most GATE_CARDS cards. 총기 개조 탄창 확장 · 급탄
## 기구 first, then up to GATE_MASTERY_CARDS 계열 숙련 cards (the families in order, a family's A/B kept
## together), 구동 강화, then the rest — 저발열 약실 and 연쇄 격발기 take turns by region.
static func curate(state: Dictionary, options: Array) -> Array:
	if not Ammo.AmmoV3.tidy_gate(state): return options
	if Ammo.AmmoV3.outfit_magazines(state): return _gun_or_family(state, options)
	var result: Array = options.filter(func(id): return id in ["magazine", "cadence"])
	var mastery: Array = []
	var family_cards := {}
	for id in options.filter(func(option): return Ammo.AmmoV3.is_mastery_option(str(option))):
		var card := str(Ammo.AmmoV3.parse_option(state, str(id))[0])
		if not family_cards.has(card): family_cards[card] = []
		family_cards[card].append(id)
	for card in family_cards:
		if mastery.size() + family_cards[card].size() > Ammo.AmmoV3.GATE_MASTERY_CARDS: break
		mastery.append_array(family_cards[card])
	result.append_array(mastery)
	if options.has("drive"): result.append("drive")
	var turn: Array = ["efficiency", "chain"] if posmod(int(state.get("region", 0)), 2) == 0 else ["chain", "efficiency"]
	var rest: Array = ["mastery_basic"] + turn + ["conduction"]
	for id in options:
		if not rest.has(id) and not result.has(id) and not Ammo.AmmoV3.is_mastery_option(str(id)): rest.append(id)
	for id in rest:
		if result.size() >= Ammo.AmmoV3.GATE_CARDS: break
		if options.has(id) and not result.has(id): result.append(id)
	return result

## 복장별 탄창 (ammo_v3 8, 사용자 "관문에서 해야 할 게 너무 많게 느껴지기는 하네"): the gate asks one
## question — the gun or a 계열 숙련 (up to three cards, a family's A/B together). The gun side is
## 급탄 기구 and 저발열 약실 side by side (2026-11-30, 사용자 "탄환 성장 시 발열을 주는 옵션을 준다면?":
## tests/v3_gun_build_probe.gd, 리벳 3구역 급탄 2 + 저발열 1 won 16/20 against 7 with neither). 구동 ★ is the 공방's (it stars every equipped part); 일반탄 숙련 · 연쇄 격발기 ·
## 전이 회로 stay out unless nothing else is left.
static func _gun_or_family(state: Dictionary, options: Array) -> Array:
	var result: Array = options.filter(func(id): return id in ["cadence", "efficiency"])
	var families := {}
	for id in options.filter(func(option): return Ammo.AmmoV3.is_mastery_option(str(option))):
		var card := str(Ammo.AmmoV3.parse_option(state, str(id))[0])
		if not families.has(card): families[card] = []
		families[card].append(id)
	var mastery: Array = []
	for card in families:
		if mastery.size() + families[card].size() > Ammo.AmmoV3.GATE_MASTERY_CARDS: break
		mastery.append_array(families[card])
	result.append_array(mastery)
	for id in ["efficiency", "drive", "chain", "mastery_basic", "conduction"]:
		if result.size() >= 2: break
		if options.has(id) and not result.has(id): result.append(id)
	return result

## v2 drive growth (gate choice).
static func can_grow_drive(state: Dictionary) -> bool:
	var drive := Ammo.tunable_drive(state)
	var cap := Ammo.PartsV3.drive_limit() if Ammo.PartsV3.enabled(state) else Growth.V2_LIMIT
	return GrowthV2.enabled(state) and not drive.is_empty() and int(state.get("engine", {}).get("levels", {}).get(drive, 0)) < cap

static func grow_drive(state: Dictionary) -> bool:
	if not can_grow_drive(state): return false
	var drive := Ammo.tunable_drive(state)
	if not state.has("engine"): return false
	# 파츠 등급 v3: the gate's 구동 강화 is one drive ★ (part_grades_v3.gd).
	if Ammo.PartsV3.enabled(state): return Ammo.PartsV3.apply_star(state, drive)
	state.engine.levels[drive] = mini(Growth.V2_LIMIT, int(state.engine.levels.get(drive, 0)) + Growth.V2_STEP)
	return true

static func drive_name(state: Dictionary) -> String:
	return {"siege_drive": "돌파 구동", "volley_drive": "연쇄 구동", "thermal_drive": "열압 구동"}.get(Ammo.tunable_drive(state), "구동")

static func can_produce(state: Dictionary, specimen: String, sources: Array) -> bool:
	if sources.size()!=3 or not specimens(state.deck).has(specimen): return false
	var remaining := basics(state.deck)
	for id in sources:
		if not id is String or not remaining.has(id): return false
		remaining.erase(id)
	return true

static func summary(id: String, state: Dictionary, next: bool = false) -> String:
	if Ammo.AmmoV3.is_mastery_option(id):
		var now := Ammo.AmmoV3.mastery_now(state, id)
		if next: return "Lv%d → Lv%d" % [now, now + 1] if now > 0 else "새 갈래 · Lv1"
		return "Lv%d" % now
	var copy := state.duplicate(false)
	copy.gate_mods = state.get("gate_mods",{}).duplicate()
	if next and id!="production": copy.gate_mods[id] = mini(Growth.MAX_UPGRADES if id=="growth" else MAX_LEVEL,level(state,id)+1)
	match id:
		"drive":
			var drive_level := int(state.get("engine", {}).get("levels", {}).get(Ammo.tunable_drive(state), 0))
			# 파츠 등급 v3: the drive grows by ★ (one per 구동 강화).
			if Ammo.PartsV3.enabled(state):
				var star: int = drive_level / Ammo.PartsV3.DRIVE_STAR_LEVELS
				return "%s ★%d → ★%d · %s" % [drive_name(state), star, star + 1, Ammo.PartsV3.star_text(state, Ammo.tunable_drive(state)).get_slice(" · ", 1)] if next else "%s ★%d" % [drive_name(state), star]
			return "%s Lv%d → Lv%d" % [drive_name(state), drive_level, mini(Growth.V2_LIMIT, drive_level + Growth.V2_STEP)] if next else "%s Lv%d" % [drive_name(state), drive_level]
		"mastery_support":
			var level := GrowthV2.mastery(state, GrowthV2.support_family(state))
			return "%s 숙련 Lv%d → Lv%d" % [GrowthV2.support_name(state), level, level + 1] if next else "%s 숙련 Lv%d" % [GrowthV2.support_name(state), level]
		"mastery":
			var now := GrowthV2.mastery(state, GrowthV2.mastery_family(state))
			return "%s 숙련 Lv%d → Lv%d" % [GrowthV2.family_name(state), now, now + 1] if next else "%s 숙련 Lv%d" % [GrowthV2.family_name(state), now]
		"mastery_basic": return "일반탄 피해 +%d" % (1 if next else GrowthV2.mastery(state, "basic"))
		# 탄환 v3 관문 정리: the real numbers (탄창 7칸 → 8칸, 한 번에 2발 → 3발).
		"cadence": return "한 번에 %d발" % preload("res://redesign/magazine_trial.gd").pulse(copy) if Ammo.AmmoV3.tidy_gate(state) else "한 번에 쏠 발수 +%d"%level(copy,id)
		"magazine": return "탄창 %d칸 · 열 한계 %d" % [Ammo.capacity(copy), Ammo.heat_limit(copy)]
		"efficiency": return "탄마다 기본 열 −%d"%level(copy,id) if level(copy,id)>0 else "탄마다 기본 열 그대로"
		"conduction": return "처치 뒤 피해를 넘기는 대상 %d기"%(1+level(copy,id))
		"growth": return "성장 상한 %d → %d" % [Growth.limit(state),Growth.limit(copy)] if next else "성장 상한 %d단계" % Growth.limit(state)
		"thermal": return "첫 타격 +%d까지" % charge_limit(copy)
		"chain": return "처치마다 피해 배율 최대 ×%.2f" % (chain_limit(copy)/100.0) if chain_limit(copy)>100 else "처치 배율 없음"
	return "일반탄 3장 → 특수탄 3장"

static func description(id: String, state: Dictionary = {}) -> String:
	if Ammo.AmmoV3.is_mastery_option(id): return Ammo.AmmoV3.mastery_line(state, id) + "\n같은 계열의 모든 카드(앞으로 얻을 카드 포함)에 적용됩니다."
	match id:
		"drive": return "표시된 구동을 4단계 키웁니다. 승리로는 8단계까지만 자라고, 그 위는 관문과 상점에서만 오릅니다."
		"mastery_support": return "가장 많이 가진 지원탄 계열의 효과가 단계마다 커집니다. 증폭 +1, 잔열 증폭 +2, 파쇄 장갑 −1, 냉각 열 −1, 불씨 화상 이동 +1."
		"mastery": return "주력 계열 공격탄의 타격당 피해 +1(한 번만 맞히는 탄은 +2). 나중에 얻는 같은 계열 탄에도 적용됩니다."
		"mastery_basic": return "덱에 보유한 일반탄의 첫 타격 피해가 +1 증가합니다."
		"cadence": return "한 번에 쏠 수 있는 발수가 1발 늘어납니다."
		"magazine": return "탄창이 1칸, 열 한계가 %d 늘어납니다. 과열 전에 한 발 더 쏘고, 장약을 실을 자리도 늘어납니다." % Ammo.AmmoV3.GATE_MAGAZINE_HEAT
		"efficiency": return "모든 탄의 기본 열 −1(최소 1). 이어 쏠 때 붙는 추가 열은 그대로입니다."
		"conduction": return "연쇄·돌파 구동이 처치 뒤 피해를 넘기는 대상이 1기 늘어납니다."
		"growth": return "성장 코어의 상한을 2단계 높입니다. 이후 전투에서 기존 성장 조건을 달성하고 승리하면 추가로 성장합니다."
		"thermal": return "일반 재장전으로 식힌 열을 다음 공격탄의 첫 타격 피해로 전환합니다."
		"chain": return "한 탄창 안에서 탄으로 적을 처치할 때마다 이후 공격의 피해 배율 +0.25."
	return "보유한 일반 특수탄을 견본으로 골라 일반탄 3장을 동일한 탄으로 교체합니다."

static func caution(id: String, state: Dictionary = {}) -> String:
	if Ammo.AmmoV3.is_mastery_option(id): return "처음 고르면 이 갈래로 정해집니다 · 최대 %d단계" % Ammo.AmmoV3.MASTERY_LIMIT if Ammo.AmmoV3.mastery_now(state, id) == 0 else "최대 %d단계" % Ammo.AmmoV3.MASTERY_LIMIT
	match id:
		"drive": return "최대 12단계"
		"mastery_support": return "지원탄 계열 하나에만 적용 · 최대 4단계"
		"mastery": return "주력 계열에만 적용 · 최대 4단계"
		"mastery_basic": return "보유한 일반탄에 적용 · 이번 원정에 유지"
		"cadence": return "총기 개조 · 빠르게 쏘기 · 최대 2회"
		"magazine": return "총기 개조 · 길게 쏘기 · 최대 2회"
		"efficiency": return "최대 2회"
		"conduction": return "연쇄·돌파 구동에만 적용"
		"growth": return "즉시 피해 증가 없음 · 다른 관문 개조 대신 선택 · 코어를 바꿔도 상한 유지"
		"thermal": return "강제 냉각 제외 · 중첩 없음 · 장갑·보호막 적용"
		"chain": return "같은 탄창에서 처치할 때마다 배율 +0.25 · 교체하면 처음부터 · 화상·전이 처치는 제외"
	return "탄약 수는 그대로 · 바꿀 일반탄은 직접 고릅니다"

static func active_summary(state: Dictionary) -> String:
	var lines: PackedStringArray = []
	for id in ["thermal","chain","growth","magazine","cadence","efficiency","conduction"]:
		if level(state,id)>0: lines.append(NAMES[id]+" · "+summary(id,state))
	var mastery := Ammo.AmmoV3.mastery_summary(state, Ammo.AMMO) if Ammo.AmmoV3.enabled(state) else ""
	if not mastery.is_empty(): lines.append("숙련 " + mastery)
	return " / ".join(lines)

static func valid(state: Dictionary) -> bool:
	var mods = state.get("gate_mods",{})
	if not mods is Dictionary: return false
	for id in mods:
		if id == "growth":
			if not Growth.enabled(state) or not whole(mods[id],1,Growth.MAX_UPGRADES): return false
		elif id in ["cadence","efficiency","conduction","magazine"]:
			if not Roles.enabled(state) or not whole(mods[id],1,MAX_LEVEL):return false
		elif id not in ["thermal","chain"] or not whole(mods[id],1,MAX_LEVEL): return false
	if not whole(state.get("gate_charge",0),0,charge_limit(state)): return false
	if not whole(state.get("gate_chain",0),0,4 if level(state,"chain")>0 else 0): return false
	if state.get("phase","") in ["reward","won","lost"] and (int(state.get("gate_charge",0))>0 or int(state.get("gate_chain",0))>0): return false
	return true

static func whole(v: Variant, low: int, high: int) -> bool:
	return (v is int or v is float) and is_finite(v) and v==floorf(v) and v>=low and v<=high
