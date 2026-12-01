extends RefCounted
const Roles=preload("res://redesign/combat_roles.gd")
const WeaponRoles=preload("res://redesign/weapon_role_trial.gd")
const Sustained = preload("res://redesign/sustained_heat.gd")
## Damage is transparent; scatter alone chooses a random primary target.
## Every round exposes two numbers, one attribute, and at most one effect.
const Merge = preload("res://redesign/ammo_merge.gd")
const Growth = preload("res://redesign/ammo_growth.gd")
## 탄환 v3 (2026-11-28 정식): the eight cards, the old-family translation and the heat table.
const AmmoV3 = preload("res://redesign/ammo_v3.gd")
const Supply = preload("res://redesign/ammo_supply.gd")
const Variants = preload("res://redesign/ammo_variants.gd")
const COMBAT_REVISION := 2
# Existing saves omit combat_revision and retain the original part rules.
const REVISED_PARTS := {
	"volley_drive": {"text":"직접 타격당 피해 +1. 처치 후 남은 타격은 최근접 표적으로 이어지며 장갑·배리어를 적용합니다. 다회 타격탄 열 +1. 한 전투에서 피해 타격 3회 후 승리하면 성장 1, 성장 2마다 타격 피해 +1, 최대 +5. 이번 원정 유지."},
	"thermal_drive": {"text":"발사 직전 열이 한계의 절반 이상이면 직접 피해 ×1.50. 고열 직접 피해를 주고 승리하면 배율 +0.15, 최대 ×2.70. 전투당 1회 성장, 이번 원정 유지. 고열 공격으로 열 한계에 도달하면 나머지 전열에 1회 타격 피해의 절반을 충격파로 전달합니다. 장갑·배리어 적용. 자신의 발열로 고열 조건을 채우지 않습니다. 열 한계 −2."},
	"siege_drive": {"text":"1회 타격 공격탄의 직접 피해 ×2.00. 처치 후 초과 피해는 최근접 표적에 전달하며 장갑·배리어를 적용합니다. 한 탄의 직접 피해(전달 포함) 8 이상 후 승리하면 배율 +0.15, 최대 ×3.20. 전투당 1회 성장, 이번 원정 유지. 탄창 −1칸. 기폭·전이 피해 제외."},
	"sequencer": {"value":"증폭 +3","upside":"증폭 추가 피해 +3","text":"일반·잔열·유지 증폭의 타격당 추가 피해 +3. 적용 발수와 고열 조건은 탄환을 따릅니다. 배율탄의 배율은 바꾸지 않습니다."},
	"duplex": {"value":"+2 타격","upside":"연타 타격 +2","downside":"연타탄 열 +1","text":"연타탄의 직접 타격 +2, 발열 +1. 증폭은 각 타격에 적용되고 연쇄 구동핵은 남은 타격을 다음 적에게 전달합니다. 배리어는 타격마다 소모합니다."},
	"afterburner": {"effect":"강화 단타 결산","value":"마지막 단타 ×2","role":"증폭 후 마무리","upside":"증폭된 마지막 단타 피해 ×2","text":"탄창의 마지막 공격탄이 증폭 또는 배율 강화를 받은 1회 타격 탄이면 직접 피해 ×2. 뒤에 냉각 등 지원탄이 있어도 발동합니다. 장갑 차감 전 적용하며 기폭·전이에는 적용하지 않습니다. 재장전 +1턴."}
}

# New full-climb runs (`magazine_build_version` 1) load magazines automatically, so
# these parts read the loaded magazine instead of a hand-built order. See magazine_build.gd.
const MAGAZINE_BUILD_PARTS := {
	"opening": {"text":"탄창의 첫 발 직접 피해 +2. 탄창은 자동으로 채워지며, 쏘기 전에 앞 탄을 빼내면 다음 탄이 첫 발이 됩니다."},
	"triad": {"effect":"3종 탄창","value":"+3 피해","role":"혼합 탄창","upside":"특수탄 3종 이상 탄창 · 특수 공격탄 피해 +3","text":"장전된 탄창에 서로 다른 특수 탄종이 3종 이상이면 그 탄창의 특수 공격탄 직접 피해 +3. 순서는 상관없고 빼낸 탄은 세지 않습니다. 일반탄 직접 피해 −1."},
	"compression_sink": {"effect":"특수탄과 압축","upside":"특수탄이 든 탄창의 압축탄 발열 −2","text":"장전된 탄창에 강화되지 않은 특수탄이 1장 이상 있으면 그 탄창의 압축탄 발생 열 −2(최소 0). 순서는 상관없고 빼낸 탄은 세지 않습니다. 열 한계 −1, 점유 칸·첫/마지막 발 제약은 유지합니다."},
	"afterburner": {"upside":"증폭이 든 탄창의 마지막 단타 ×2","text":"탄창에 증폭·배율탄이 있으면 마지막 공격탄이 1회 타격 탄일 때 직접 피해 ×2. 증폭이 바로 앞에 없어도 되며, 빼낸 탄은 세지 않습니다. 장갑 차감 전 적용하며 기폭·전이에는 적용하지 않습니다. 재장전 +1턴."}
}

const FOCUS_PARTS := {
	"opening": {"value":"첫 발 ×2", "upside":"탄창 첫 발 직접 피해 ×2", "text":"같은 탄창에서 실제로 발사한 첫 탄의 직접 피해 ×2. 지원탄도 순서에 포함되어 강화 기회를 사용합니다. 빼낸 탄은 세지 않습니다. 연타의 모든 직접 타격에 적용하며 화상·기폭·전이에는 적용하지 않습니다."},
	"afterburner": {"value":"강화 마무리 ×3", "upside":"증폭된 마지막 단타 직접 피해 ×3", "text":"실제 증폭 또는 배율 효과를 받은 마지막 공격탄이 단타일 때 직접 피해 ×3. 탄창에 지원탄이 들어 있는 것만으로는 발동하지 않습니다. 뒤의 지원탄은 허용합니다. 화상·기폭·전이에는 적용하지 않으며 재장전 +1행동."}
}

static func revised_combat(state: Dictionary) -> bool:
	return int(state.get("combat_revision", 0)) >= 1

static func pressure_combat(state: Dictionary) -> bool:
	return int(state.get("combat_revision", 0)) >= 2

static func armor_percent(armor: int) -> int:
	return mini(80, maxi(0, armor) * 10)

static func armored_damage(raw: int, armor: int, state: Dictionary, minimum: int = 1) -> int:
	if raw <= 0: return 0
	var reduced := floori(raw * (100 - armor_percent(armor)) / 100.0) if pressure_combat(state) else raw - maxi(0, armor)
	return maxi(minimum, reduced)

static func overdrive_percent(state: Dictionary) -> int:
	return 200 if pressure_combat(state) and reactor_enabled(state) else 100

const BUILD_ROLE_PARTS:={
	"inferno":{"effect":"지역 불길","value":"화상 +2 · 범위 +1m","role":"지역 소이","upside":"화상 +2 · 불길 4행동 / 앞뒤 3m","text":"화상과 지역 불길의 행동당 피해 +2. 소이 화상 기간 +2(최대 6), 불씨 이동 한도 +2. 착발 지점 앞뒤 3m의 불길이 4적 행동 지속됩니다. 화상/불길 중첩 합산 없음. 재장전 +1행동. 성장형 열압 코어와 동시 장착할 수 없습니다."},
	"momentum":{"effect":"접근 제어","value":"경직 +1 · 밀기 +2m","role":"제어 유지","upside":"차단탄 경직 +1행동 · 밀기/한도 +2m","text":"차단탄 접근 감속 +1행동(일반 3, 압축 4).\n경직은 적마다 전투당 1회. 특수 행동 차단 기간은 유지.\n충격 밀치기·탄창당 한도 +2m. 직접 피해 −1."},
	"rammer":{"effect":"경직 후속","value":"직접 피해 +2","role":"제어 후 화력","upside":"경직 중인 적 직접 피해 +2 · 밀기 +1m","text":"접근 감속 중인 적에게 타격당 직접 피해 +2.\n화상·기폭·전격 전이 제외. 연쇄 타격은 새 표적의 감속 상태를 판정.\n밀치기·탄창당 한도 +1m."},
	"capacitor":{"effect":"전이 확장","value":"전이 +1 · 대상 +1","role":"전이 모듈","upside":"전격 전이 피해 +1 · 처치 전이 대상 +1","text":"전격 전이 피해 +1. 연쇄·돌파 구동핵의 처치 전달 대상 +1기.\n해당 구동핵과 동시 장착 가능. 처치 전달 배율은 유지."},
	"arc_splitter":{"text":"전격 전이 피해 +2, 전격 전이 대상 +1. 모든 직접 피해 −1. 전격의 광역 전이를 위한 코어이며 연쇄·돌파 코어와 동시 장착할 수 없습니다.","upside":"전격 전이 피해 +2 · 대상 +1"}}
## Part text after the 11-11 fixes (part_tuning.gd), runs with the overheat cost only.
## 2026-11-12 launch pass: these entries were reworded (행동, 열 한계). The wording of the other
## offered parts is in LAUNCH_PART_TEXT below.
const TUNED_PART_TEXT := {
	"cooling_breech": {"effect": "냉각 직후", "value": "+3", "upside": "냉각 직후 첫 공격탄 타격당 +3", "text": "직접 냉각한 바로 다음 사격에서 첫 공격탄의 타격당 피해 +3. 탄창을 교체할 때 열 −4. 탄창 −1칸."},
	"ember_core": {"value": "피해 +3", "upside": "열이 절반 이상이면 피해 +3", "downside": "열 한계 −1", "text": "발사 직전 열이 한계의 절반 이상이면 타격당 피해 +3. 열 한계 −1."},
	"resonator": {"downside": "", "text": "연타탄의 타격마다 배율이 커집니다. 1타 ×1, 2타 ×2, 3타 ×3. 다른 배율과 곱해집니다."},
	"afterburner": {"downside": ""},
	"lens": {"value": "관통 +2 · 피해 +2", "upside": "관통탄 관통 +2 · 타격당 +2", "text": "관통이 있는 탄(관통·우회탄 등)의 관통 +2, 타격당 피해 +2."},
	"executioner": {"value": "+4 피해", "upside": "체력 30% 이하 적 피해 +4", "text": "체력이 30% 이하인 적에게 직접 피해 +4."},
	"momentum": {"downside": "", "text": "차단탄의 경직 +1행동(적마다 한 번). 충격 밀치기와 탄창당 한도 +2m."},
	"loader": {"value": "−1행동", "upside": "탄창 교체·과열 냉각 −1행동", "text": "탄창 교체 −1행동(최소 2), 과열 강제 냉각 −1행동."},
}

## 2026-11-12 launch pass: what each offered part does and its cost, in the words of the HUD
## (행동, 열 한계, 강화탄). Notes written for older structures (one core only, 재장전 +1턴,
## loading order) are gone because they are not true in new runs. These rules come from the
## other new-run layers (growth structure v2, focus build, magazine build), so the wording is
## applied only when the run has all of them, which every new run does; a state with one layer
## removed (older saves, rule tests) keeps that layer's own text.
const LAUNCH_PART_TEXT := {
	"afterburner": {"text": "증폭이나 배율을 받은 마지막 공격탄이 한 번만 맞히는 탄이면 직접 피해 ×3. 뒤에 지원탄이 있어도 됩니다."},
	"ordinary_chain": {"text": "탄창의 마지막 공격탄이, 앞서 쏜 다른 탄종마다 타격당 피해 +2(최대 +6). 위력이나 강화 여부가 달라도 같은 탄종입니다."},
	"compression_sink": {"value": "열 −2", "upside": "특수탄이 든 탄창의 강화탄(+) 열 −2", "text": "탄창에 강화되지 않은 특수탄이 1발 이상 있으면 그 탄창의 강화탄(+) 열 −2. 열 한계 −1."},
	"chain_sink": {"text": "탄창의 세 번째 탄을 쏘면 과열되기 전에 열 −3. 열 한계 −1."},
	"radiator": {"text": "열 한계 +3."},
	"reclaimer": {"text": "탄으로 적을 처치하면 열 −2. 한 탄에 한 번, 과열되기 전에 적용됩니다."},
	"supply": {"text": "탄창 +1칸."},
	"capacitor": {"text": "전격 전이 피해 +1. 연쇄 구동핵·돌파 구동핵이 피해를 넘기는 적 +1기."},
	"arc_splitter": {"value": "+2 · 대상 +1", "text": "전격 전이 피해 +2, 전이 대상 +1. 모든 직접 피해 −1."},
	"rammer": {"text": "경직 중인 적을 직접 맞히면 타격당 +2. 충격 밀치기와 탄창당 한도 +1m. 차단탄 다음에 주력 탄을 쏘세요."},
	"sequencer": {"text": "증폭이 주는 추가 피해 +3. 배율탄에는 적용되지 않습니다."},
	"duplex": {"text": "연타탄의 타격 수 +2, 열 +1."},
	"reserve": {"text": "탄창마다 빼낼 수 있는 탄이 2발에서 3발로 늘어납니다."},
	"opening": {"text": "탄창에서 처음 쏜 탄의 직접 피해 ×2. 첫 탄이 지원탄이면 효과 없이 지나갑니다. 빼낸 탄은 세지 않습니다."},
	"third_striker": {"text": "탄창의 세 번째 탄 직접 피해 ×3.\n지원탄 포함 · 빼낸 탄 제외.\n냉각: 순서 유지.\n탄창 교체: 순서 초기화."},
	"cooling_breech": {"upside": "냉각 직후 첫 공격탄 타격당 +3 · 교체 때 열 −4"},
	"resonator": {"value": "연타 ×1~×3", "upside": "연타탄 1타 ×1, 2타 ×2, 3타 ×3"},
	"overbore": {"text": "탄창 2칸을 차지하는 공격탄의 타격당 피해 +3, 관통 +2. 탄창 −1칸."},
	"igniter": {"text": "화상 중인 적을 직접 맞히면 피해 +2."},
	"inferno": {"downside": "탄창 교체 +1행동"},
	"breaker": {"text": "타격마다 배리어 1칸 추가 제거."},
}

## A part as this run reads it; 탄환 v3 runs reword the cards it names (ammo_v3.gd PART_WORDS).
static func part_spec(id: String, state: Dictionary) -> Dictionary:
	var spec := _part_spec_base(id, state)
	if not AmmoV3.enabled(state): return spec
	spec = spec.duplicate()
	for key in ["upside", "text"]:
		if spec.has(key): spec[key] = AmmoV3.part_words(str(spec[key]))
	return spec

static func _part_spec_base(id: String, state: Dictionary) -> Dictionary:
	const Ember = preload("res://redesign/conditional_parts.gd")
	if Ember.fire_combo_enabled(state) and id == "tag_fire_add":
		var tags = load("res://redesign/tag_build.gd")
		var fire_spec: Dictionary = PARTS[id].duplicate()
		fire_spec.effect = "화염 연계"
		fire_spec.value = tags.label(id, state)
		fire_spec.upside = "다른 화염 공격탄 뒤 직접 피해 %s" % fire_spec.value
		fire_spec.text = "같은 탄창에서 다른 화염 탄종을 연속 발사하면 직접 피해 %s.\n대상: 소이·기폭탄. 압축형은 같은 탄종.\n화상·불길·기폭 피해 제외." % fire_spec.value
		return fire_spec
	if Ember.shared_ammo_enabled(state) and id == "tag_single_add":
		var tags = load("res://redesign/tag_build.gd")
		var spec: Dictionary = PARTS[id].duplicate()
		spec.effect = "단타 공격"
		spec.value = tags.label(id, state)
		spec.upside = "단타 특수탄 직접 피해 %s" % spec.value
		spec.text = "한 번 타격하는 특수 공격탄의 직접 피해 %s. 관통과 우회탄처럼 탄종이 달라도 적용됩니다." % spec.value
		return spec
	if id == Ember.PART and Ember.enabled(state):
		var ember_spec: Dictionary = PARTS[id].duplicate()
		ember_spec.effect = "화상 후속 사격"
		ember_spec.value = Ember.LABEL
		ember_spec.upside = "화상 중 첫 특수 공격탄 ×%d" % Ember.FACTOR
		ember_spec.text = "화상 중인 적에게 처음 적중한 특수 공격탄의 직접 피해 ×%d. 그 적의 화상이 끝나면 다시 발동할 수 있습니다. 일반탄과 화상 피해에는 적용되지 않습니다." % Ember.FACTOR
		return ember_spec
	if Ember.expanded(state) and id in [Ember.CONTROL, Ember.HEAT]:
		var conditional_spec: Dictionary = PARTS[id].duplicate()
		conditional_spec.value = Ember.label(state, id)
		if id == Ember.CONTROL:
			conditional_spec.upside = "경직 중 첫 특수 공격탄 ×2"
			conditional_spec.text = "감속되거나 특수 행동이 차단된 적에게 처음 적중하는 특수 공격탄의 직접 피해 ×2. 적마다 한 번 발동합니다."
		else:
			conditional_spec.upside = "고열을 유지한 특수 공격탄 ×1.5"
			conditional_spec.text = "열이 한계의 절반 이상일 때, 쏜 뒤에도 과열되지 않는 특수 공격탄의 직접 피해 ×1.5."
		return conditional_spec
	var spec := _version_part_spec(id, state)
	if id == "chain_sink" and collectible_drives(state):
		spec = spec.duplicate()
		spec.effect = "연속 사격 차폐 제거"
		spec.value = "2·3발째 차폐 −1 추가"
		spec.upside = "2·3발째 차폐 추가 제거 · 3발째 열 −3"
		spec.text = "같은 탄창의 두 번째와 세 번째 탄의 첫 타격이 일반 차폐에 막히면 차폐를 한 칸 더 걷습니다. 세 번째 탄은 과열되기 전에 열을 최대 3 줄입니다. 열 한계 −1."
	# 11-11 fixes (part_tuning.gd) on top of the version layers.
	var tuned: bool = preload("res://redesign/part_tuning.gd").enabled(state)
	if TUNED_PART_TEXT.has(id) and tuned:
		spec = spec.duplicate()
		spec.merge(TUNED_PART_TEXT[id], true)
	var current: bool = tuned and int(state.get("growth_structure_version", 0)) > 0 and int(state.get("focus_build_version", 0)) == 1 and int(state.get("magazine_build_version", 0)) >= 1
	# The 11-15 연쇄 방열기 (차폐 추가 제거, above) keeps its own text in collectible-drive runs.
	if LAUNCH_PART_TEXT.has(id) and current and not (id == "chain_sink" and collectible_drives(state)):
		spec = spec.duplicate()
		spec.merge(LAUNCH_PART_TEXT[id], true)
	# Fire parts carry run numbers, so their short wording is built here (launch pass 2026-11-12).
	# Text review 2026-11-15 (docs/qa/reports/ammo_part_text_2026-11-14.md): 행동 instead of 턴,
	# 화상 기간 and 화상 피해 told apart, the main effect first and the rest under 세부.
	if current and Roles.builds(state) and id in ["inferno", "coil"]:
		spec = spec.duplicate()
		if id == "inferno":
			var burn := Roles.burn_growth(state, [id])
			var duration := Roles.fire_duration([id], state)
			spec.value = "화상 피해 +%d · 범위 +1m" % burn
			spec.upside = "화상 피해 +%d · 불길 %d행동 · 앞뒤 3m" % [burn, duration]
			spec.text = "화상·불길의 행동당 피해 +%d · 탄창 교체 +1행동.\n소이 화상 +2행동(최대 6행동). 불씨탄 이동 한도 +2행동.\n착탄 지점 앞뒤 3m에 불길 %d행동." % [burn, duration]
			if Roles.specialists(state): spec.text += ("\n연동: 열압 구동핵 ★마다 화상 피해 +1." if PartsV3.enabled(state) else "\n연동: 열압 구동핵이 %d번 자랄 때마다 화상 피해 +1." % Roles.burn_growth_step(state))
		else:
			var ground := Roles.coil_ground_bonus(state)
			spec.value = "화상 +1행동"
			spec.upside = "화상 기간 +1행동 · 불길 피해 +%d" % ground
			spec.text = "소이 화상 기간 +1행동(최대 6행동), 불씨탄이 옮기는 한도 +1행동. 불길의 행동당 피해 +%d." % ground
	# Collectible drives use the usual slot and carry their own tradeoffs.
	if current and Roles.enabled(state) and id in ["volley_drive", "siege_drive", "thermal_drive"]:
		spec = spec.duplicate()
		var reach := Roles.relay_limit(state, equipped_parts(state))
		# 성장 is spelled out with the drive's own rule (damage_engines.gd) instead of "자랍니다".
		var engines = load("res://redesign/damage_engines.gd")
		var growth := "\n성장: " + str(engines.growth_rule(state, id)).replace("화상 +1", "화상 피해 +1") + ("." if PartsV3.enabled(state) else ". 이번 원정 동안 유지됩니다.")
		match id:
			"volley_drive":
				spec.value = str(engines.value(state, id)).replace("타격 +", "타격당 +") + " · 남은 타격 이어감"
				spec.text = "직접 타격마다 피해 +1 · 다회 타격탄 열 +1.\n세부: 표적이 쓰러지면 남은 타격이 가까운 적 %d기까지 이어집니다." % reach + growth
			"siege_drive":
				var rate: int = engines.SIEGE_OVERFLOW_PERCENT if collectible_drives(state) else 100
				var carry := "넘친 피해 %d%% 전달" % rate if rate < 100 else "넘친 피해 이어감"
				var rounding := " 소수점은 올림합니다." if rate < 100 else ""
				spec.value = str(engines.value(state, id)) + " · " + carry
				spec.upside = "단타 피해 ×2 · " + carry
				# 스파이크 (파츠 등급 v3): a single-shot gun pays no slot (part_grades_v3.gd siege_slot_cost).
				var slot_cost := "탄창 −1칸" if PartsV3.siege_slot_cost(state) else "탄창 대가 없음(한 발씩 쏘는 총)"
				if not PartsV3.siege_slot_cost(state): spec.downside = "없음 · 한 발씩 쏘는 총"
				spec.text = "한 번만 맞히는 공격탄(단타)의 직접 피해 ×2 · " + slot_cost + ".\n세부: 처치 후 넘친 피해의 %d%%를 가까운 적 %d기까지 전달합니다. 장갑과 차폐를 적용합니다." % [rate, reach] + rounding + growth
			"thermal_drive":
				spec.value = str(engines.value(state, id))
				spec.upside = "고열 직접 피해 ×1.5 · 열 한계에서 충격파"
				spec.text = "발사 직전 열이 한계의 절반 이상: 직접 피해 ×1.5 · 열 한계 −2.\n해당 공격으로 열 한계 도달 시 나머지 적에게 절반 피해의 충격파." + growth
	# Apply the shop-adjusted values to the final version-specific wording.
	if id != "third_striker" and Tuning.shop_upgraded(state, id):
		spec = spec.duplicate()
		spec.name += "+"
		match id:
			"lens":
				spec.value = "관통 +2 · 피해 +3"
				spec.upside = "관통탄 관통 +2 · 타격당 +3"
				spec.text = "원래 관통이 있는 탄의 관통 +2 및 타격당 피해 +3."
			"coil":
				spec.value = "화상 +2행동"
				spec.upside = str(spec.upside).replace("기간 +1행동", "기간 +2행동")
				spec.text = str(spec.text).replace("+1행동", "+2행동")
			"support_link":
				spec.value = "피해 +2"
				spec.upside = str(spec.upside).replace("+1", "+2")
				spec.text = str(spec.text).replace("+1", "+2")
			"magazine_tail":
				spec.value = "피해 +3"
				spec.upside = str(spec.upside).replace("+2", "+3")
				spec.text = str(spec.text).replace("+2", "+3")
	# 에픽 보강 (2026-11-23, part_grades_v3.gd epic_relief): 분기 전이기·열폭주 노심 start without their cost.
	if PartsV3.relieved(state, id):
		spec = spec.duplicate()
		spec.downside = ""
		spec.text = str(spec.get("text", "")).replace(str(PartsV3.RELIEF_COSTS[id][0]), str(PartsV3.RELIEF_COSTS[id][1]))
	# 파츠 등급 v3 ★ (batch A): the card value and details show the ★ number.
	if PartsV3.enabled(state) and PartsV3.STARS.has(id) and Tuning.shop_upgraded(state, id):
		spec = spec.duplicate()
		var star_now := Tuning.star(state, id)
		spec.value = PartsV3.star_value(id, star_now)
		for n in range(1, star_now + 1): spec.text = str(spec.get("text", "")) + "\n★%d · " % n + PartsV3.star_line(id, n)
	# 문구 정리 (2026-11-22): new runs name what a card number counts ("+3" → "열 한계 +3").
	if PartsV3.enabled(state) and PartsV3.CARD_VALUES.has(id) and Tuning.star(state, id) == 0:
		spec = spec.duplicate()
		spec.value = str(PartsV3.CARD_VALUES[id])
	if id == "siege_drive" and int(state.get("engine_transfer_version",0)) == 1:
		spec = spec.duplicate()
		var engines = load("res://redesign/damage_engines.gd")
		var direct := str(engines.value(state,id))
		var reach := Roles.relay_limit(state,equipped_parts(state))
		var cost := "탄창 −1칸" if PartsV3.siege_slot_cost(state) else "탄창 대가 없음(한 발씩 쏘는 총)"
		spec.value = direct + " · 뒤쪽으로 전달"
		spec.upside = direct + " · 남은 피해 75% 전달"
		spec.text = direct + " · " + cost + ".\n넘친 피해 75%% → 같은 위치나 뒤쪽 적 최대 %d기.\n전달에도 장갑·차폐·잔해 적용. 소수점 올림.\n발사체 요격에서는 전달 없음. 전달로 요격하지 않습니다.\n성장: 공방·관문에서 ★2까지." % reach
	if id == "third_striker" and preload("res://redesign/samples/opening_build/third_striker_trial.gd").upgraded(state):
		spec = spec.duplicate()
		spec.name += " ★2"
		for key in ["value", "upside", "text"]: spec[key] = str(spec[key]).replace("×3", "×3.5")
	if int(state.get("special_hand_version", 0)) >= 2: spec = hand_build().spec(id, state, spec)
	return spec

static func _version_part_spec(id: String, state: Dictionary) -> Dictionary:
	if id == "triad" and int(state.get("growth_structure_version", 0)) > 0 and int(state.get("magazine_build_version", 0)) >= 1:
		var triad: Dictionary = PARTS[id].duplicate()
		triad.merge(MAGAZINE_BUILD_PARTS[id], true)
		triad.effect = "4종 탄창"; triad.upside = "특수탄 4종 이상 탄창 · 특수 공격탄 피해 +3"
		triad.text = "탄창에 서로 다른 특수탄이 4종 이상이면 그 탄창의 특수 공격탄 피해 +3. 일반탄 피해 −1."
		return triad
	if id == "reserve" and int(state.get("growth_structure_version", 0)) > 0:
		var reserve: Dictionary = PARTS[id].duplicate()
		reserve.effect = "빼내기"; reserve.value = "+1회"; reserve.role = "탄창 순서 통제"; reserve.upside = "탄창당 빼내기 +1회"
		reserve.text = "탄창마다 빼낼 수 있는 탄이 2발에서 3발로 늘어납니다. 특수탄 우선 장전과 함께 원하는 탄을 원하는 순서에 맞추세요."
		return reserve
	if id == "tally" and int(state.get("build_engine_version", 0)) == 1:
		# Build engine growth (build_engine.gd): show the current record on the part.
		var kills := int(state.get("part_growth", {}).get("tally", 0))
		var tally: Dictionary = PARTS[id].duplicate()
		var bonus := mini(6, kills / 3)
		tally.value = "현재 +%d / 최대 +6" % bonus
		tally.text += "\n기록: 처치 %d회 · 연타 타격당 +%d" % [kills, bonus]
		return tally
	var magazine_build: bool = int(state.get("magazine_build_version", 0)) >= 1 and MAGAZINE_BUILD_PARTS.has(id)
	var focus: bool = int(state.get("focus_build_version", 0)) == 1 and FOCUS_PARTS.has(id)
	var role_part: bool=(Roles.enabled(state) and id in ["volley_drive","siege_drive","arc_splitter","inferno","coil","thermal_drive"]) or (Roles.builds(state) and BUILD_ROLE_PARTS.has(id))
	if not role_part and (not revised_combat(state) or not REVISED_PARTS.has(id)) and not magazine_build and not focus: return PARTS[id]
	var result: Dictionary = PARTS[id].duplicate()
	if revised_combat(state) and REVISED_PARTS.has(id): result.merge(REVISED_PARTS[id], true)
	if magazine_build: result.merge(MAGAZINE_BUILD_PARTS[id], true)
	if focus: result.merge(FOCUS_PARTS[id], true)
	if role_part:
		if id in ["volley_drive","siege_drive"]:
			result.text+="\n처치 후 전이: 주 대상 외 최대 %d기. 관문 전이 회로/%s로 대상을 늘립니다."%[Roles.relay_limit(state,equipped_parts(state)),"전이 축전기" if Roles.builds(state) else "분배 파츠"]
			result.value+=" · 추가 %d기"%Roles.relay_limit(state,equipped_parts(state))
		elif id=="arc_splitter":result.text+="\n연쇄·돌파 코어의 처치 후 전이 대상도 +1기.";result.upside+=" · 처치 전이 +1기"
		elif id=="inferno":result.text+="\n착발 지점의 불길도 2 → 4적 행동 지속.";result.upside+=" · 불길 4행동"
		elif id=="coil":
			var bonus:=Roles.coil_ground_bonus(state)
			result.text+="\n착발 지점 불길의 행동당 피해 +%d."%bonus;result.upside+=" · 불길 피해 +%d"%bonus
		elif id=="thermal_drive" and int(state.get("combat_roles_version",0))>=2:
			result.text+="\n성장 %d회마다 화상·지역 불길의 행동당 피해 +1. 기폭도 성장한 화상 피해를 사용합니다. 지속 피해에는 증폭·위치·고열 배율을 곱하지 않습니다."%Roles.burn_growth_step(state)
			result.upside+=" · 성장 %d회마다 화상 +1"%Roles.burn_growth_step(state)
	if Roles.builds(state) and BUILD_ROLE_PARTS.has(id):result.merge(BUILD_ROLE_PARTS[id],true)
	if id=="inferno" and Roles.specialists(state):
		var burn:=Roles.burn_growth(state,[id])
		result.value="화상 +%d · 범위 +1m"%burn
		result.upside="화상 +%d · 불길 4행동 / 앞뒤 3m"%burn
		result.text="화상과 지역 불길의 행동당 피해 +2에, 열압 구동핵의 누적 성장 %d회당 +1을 더합니다(현재 총 +%d). 열압의 고열 직접 피해 배율과 충격파는 이어받지 않습니다. 노심을 장착한 동안 열압 성장은 멈추며, 기록은 보존됩니다. 소이 화상 기간 +2(최대 6), 불씨 이동 한도 +2. 착발 지점 앞뒤 3m의 불길이 %d적 행동 지속됩니다. 화상/불길 중첩 합산 없음. 재장전 +1행동. 코어는 1개만 장착합니다."%[Roles.burn_growth_step(state),burn,Roles.fire_duration([id],state)]
	if id=="inferno" and Roles.Balance.enabled(state):
		var duration:=Roles.fire_duration([id],state)
		result.text=result.text.replace("4적 행동","%d적 행동"%duration)
		result.upside=result.upside.replace("4행동","%d행동"%duration)
	return result

static func sequencer_bonus(state: Dictionary) -> int:
	return (3 if revised_combat(state) else 1) + Tuning.star(state, "sequencer")

static func duplex_bonus(state: Dictionary) -> int:
	return 2 if revised_combat(state) else 1
const BASE_AMMO := {
	"prepare": {"heat": 2, "name": "예약탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "prepare", "value": 1, "text": "뒤의 탄환 1발을 다음 재장전 패로 예약합니다. 현장 압축탄은 제외하며 예약은 최대 3장. 탄을 복제하지 않습니다."},
	"disrupt": {"heat": 2, "name": "차단탄", "dmg": 0, "pen": 0, "attribute": "electric", "effect": "disrupt", "value": 1, "text": "생존 표적의 발사 준비·충전을 1턴 멈춥니다. 이동과 이미 발사된 발사체에는 영향이 없으며, 적마다 한 번만 차단할 수 있습니다."},
	"spread": {"heat": 2, "name": "불씨탄", "dmg": 0, "pen": 0, "attribute": "fire", "effect": "spread", "value": 2, "text": "표적의 화상 최대 2를 표적 뒤의 가장 가까운 생존 적에게 옮깁니다. 원래 표적의 화상은 옮긴 만큼 줄어듭니다. 발사체는 제외합니다."},
	"sequence": {"heat": 3, "name": "연계탄", "dmg": 1, "pen": 1, "attribute": "physical", "effect": "sequence", "value": 2, "text": "이번 탄창에서 앞서 발사한 다른 탄종 하나마다 피해 +2, 최대 3종. 같은 탄과 그 압축형은 한 종류로 셉니다."},
	"vent": {"heat": 0, "name": "열방출탄", "dmg": 1, "pen": 1, "attribute": "physical", "effect": "vent", "value": 2, "heat_spend": 4, "anchor": "last", "text": "가장 먼저 장전하며 마지막에 발사합니다. 발사 직전 열을 최대 4 소모하고, 소모한 열 1마다 직접 피해 +2. 앞에서 과열되면 발사되지 않습니다."},
	"basic": {"heat": 1, "name": "일반탄", "dmg": 2, "pen": 0, "attribute": "physical", "effect": "", "value": 0, "text": "발열 1의 물리 탄환. 덱에서 한 장씩 뽑고, 사용 후 버린 더미로 이동합니다."},
	"pierce": {"heat": 3, "name": "관통", "dmg": 2, "pen": 3, "attribute": "physical", "effect": "", "value": 0, "text": "높은 관통으로 장갑을 곧바로 뚫는 물리탄입니다."},
	"push": {"heat": 2, "name": "충격", "dmg": 1, "pen": 0, "attribute": "physical", "effect": "push", "value": 2, "text": "적을 2m 밀어 거리를 벌리고 다음 표적을 바꿉니다. 탄창당 총 2m까지 밀 수 있습니다."},
	"bore": {"heat": 4, "name": "소이", "dmg": 1, "pen": 1, "attribute": "fire", "effect": "burn", "value": 3, "text": "보호막에 막혀도 화상을 3턴 더합니다(최대 6턴). 매 적 행동 직전 HP에 2피해, 보호막·장갑 무시. 재장전 중에도 진행. 무기 발열 +4."},
	"charge": {"heat": 3, "name": "증폭", "art": "v3_amp", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "boost", "value": 3, "boost_rounds": 1, "text": "다음 공격탄 1발의 타격당 피해 +3. 지원탄은 소비하지 않습니다. 일반·잔열 증폭은 마지막 효과로 교체됩니다. 연타의 각 타격에 적용됩니다."},
	"charge_heat": {"heat": 1, "name": "잔열 증폭탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "boost", "value": 6, "boost_rounds": 1, "boost_hot": true, "text": "다음 공격 직전 열이 무기 한계의 절반 이상이면 타격당 피해 +6. 낮으면 강화 없이 소비합니다. 공격 자체의 발열은 조건에서 제외. 일반 증폭과 교체되며 냉각 순서에 주의."},
	"charge_hot": {"heat": 5, "name": "배율탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "boost", "value": 0, "boost_factor": 2, "boost_rounds": 1, "boost_heat": 3, "text": "다음 공격탄의 타격당 피해 ×2. 증폭을 더한 뒤 배율을 적용하고 장갑을 차감합니다. 강화받은 공격은 추가 발열 +3. 같은 배율은 중첩되지 않습니다. 준비 발열 5."},
	"precise": {"heat": 4, "name": "연타탄", "dmg": 2, "pen": 0, "attribute": "physical", "effect": "double", "value": 2, "text": "같은 적을 2회 타격합니다. 증폭 피해도 두 타격에 각각 적용됩니다."},
	"arc": {"heat": 3, "name": "전격", "dmg": 2, "pen": 1, "attribute": "electric", "effect": "arc", "value": 2, "text": "주 표적을 공격한 뒤 표적 뒤의 가장 가까운 생존 적에게 고정 2피해를 전이합니다."},
	"shatter": {"heat": 1, "name": "파쇄탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "shatter", "value": 3, "text": "직접 피해 없이 장갑을 3 낮춥니다. 배리어를 소모하지 않고 장갑에 적용됩니다. 후속 탄환 모두가 낮아진 장갑을 공격합니다."},
	"detonate": {"heat": 3, "name": "기폭탄", "dmg": 0, "pen": 0, "attribute": "fire", "effect": "detonate", "value": 1, "text": "타격 후 남은 화상의 총 피해를 즉시 입히고 화상을 없앱니다. 기폭 피해는 장갑과 배리어를 무시합니다. 먼저 소이로 불을 붙이세요."},
	"chase": {"heat": 3, "name": "추격탄", "dmg": 1, "pen": 1, "attribute": "physical", "effect": "chase", "value": 4, "text": "이 탄창의 직전 탄환이 적을 처치했다면 피해 +4. 전이 처치도 인정하며, 발사체 요격과 턴 종료 화상 처치는 인정하지 않습니다."},
	"bypass": {"heat": 2, "name": "우회탄", "dmg": 2, "pen": 1, "attribute": "physical", "effect": "bypass", "value": 1, "text": "가장 앞선 적을 건너뛰고 두 번째 적을 공격합니다. 스플린터는 앞 적을 제외한 적 중 무작위. 적이 하나면 그 적을 공격하고, 최근접 발사체는 먼저 요격합니다."},
	# 탄환 v3 장약 (docs/direction/ammo-v3-design.md; 2026-11-28 정식, ammo_v3.gd): they do not fire; the
	# next attack round carries them (model.gd fire, ammo_v3). Art borrows a related round. 조준 stays
	# for the comparison and older saves only — v3 offers never show it.
	"twin": {"heat": 1, "name": "연타", "kind_label": "장약", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "twin", "value": 2, "growth_cap": 2, "art": "v3_twin", "text": "쏘지 않습니다. 다음 공격탄이 같은 적을 한 번 더 맞힙니다. 장약을 연달아 놓으면 모두 같은 공격탄에 실립니다."},
	"aim": {"heat": 1, "name": "조준", "kind_label": "장약", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "aim", "value": 2, "growth_cap": 1, "art": "bypass", "text": "쏘지 않습니다. 다음 공격탄이 맨 앞 적 대신 두 번째 적을 노립니다. 장약을 연달아 놓으면 모두 같은 공격탄에 실립니다."},
	"brake": {"heat": 1, "name": "감속", "kind_label": "장약", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "brake", "value": 2, "growth_cap": 2, "art": "v3_brake", "text": "쏘지 않습니다. 다음 공격탄에 맞은 적이 2행동 동안 절반 속도로 다가옵니다(적마다 한 번). 장약을 연달아 놓으면 모두 같은 공격탄에 실립니다."},
	"jam": {"heat": 1, "name": "차단", "kind_label": "장약", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "jam", "value": 2, "growth_cap": 2, "art": "v3_jam", "text": "쏘지 않습니다. 다음 공격탄에 맞은 적의 충전·준비·지원 같은 특수 행동을 2행동 막습니다(적마다 한 번). 장약을 연달아 놓으면 모두 같은 공격탄에 실립니다."},
	# 탄환 v3 희귀 카드 (2026-11-28, ammo_v3.gd RARE): boss and elite rewards only; they do not grow.
	"v3_detonate": {"heat": 3, "name": "기폭", "kind_label": "희귀 탄두", "rare": true, "dmg": 1, "pen": 0, "attribute": "fire", "effect": "detonate", "value": 1, "detonate_scale": 2, "growth_cap": 0, "art": "v3_detonate", "text": "맞힌 적의 남은 화상 피해를 두 배로 한 번에 터뜨리고 화상을 없앱니다. 터진 피해는 장갑·차폐를 무시합니다. 먼저 소이로 불을 붙이세요."},
	"v3_chase": {"heat": 3, "name": "추격", "kind_label": "희귀 탄두", "rare": true, "dmg": 2, "pen": 1, "attribute": "physical", "effect": "chase", "value": 4, "growth_cap": 0, "art": "v3_chase", "text": "바로 앞 공격탄이 적을 쓰러뜨렸다면 피해 +4. 사이에 놓은 장약은 건너뛰고 앞 공격탄을 봅니다."},
	"v3_echo": {"heat": 1, "name": "연발", "kind_label": "희귀 장약", "rare": true, "dmg": 0, "pen": 0, "attribute": "physical", "effect": "echo", "value": 1, "growth_cap": 0, "art": "v3_echo", "text": "쏘지 않습니다. 다음 공격탄이 한 번 더 발사됩니다(앞 적이 쓰러지면 다음 적에게). 다시 쏜 탄도 열이 듭니다. 장약을 연달아 놓으면 모두 같은 공격탄에 실립니다."},
	"v3_mark": {"heat": 1, "name": "표식", "kind_label": "희귀 장약", "rare": true, "dmg": 0, "pen": 0, "attribute": "physical", "effect": "mark", "value": 2, "growth_cap": 0, "art": "v3_mark", "text": "쏘지 않습니다. 다음 공격탄에 맞은 적에게 표식을 남깁니다. 이번 탄창이 끝날 때까지 그 적은 타격마다 피해를 2 더 받습니다. 장약을 연달아 놓으면 모두 같은 공격탄에 실립니다."},
	"cool": {"heat": 0, "name": "냉각탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "cool", "value": 3, "text": "현재 열을 3 낮춥니다. 직접 피해가 없고 강화 효과를 소비하지 않습니다. 과열에 도달하기 전에 배치하세요. 열은 0 아래로 내려가지 않습니다."},
	# Compressed rounds keep the family name. Their silhouette and magazine fit
	# communicate the variant in combat; prose lives only in inspection surfaces.
	"pierce_c": {"heat": 5, "name": "관통", "dmg": 5, "pen": 6, "attribute": "physical", "effect": "", "value": 0, "compressed": true, "source": "pierce", "slot_cost": 2, "anchor": "", "text": "관통 두 장을 한 발에 집약합니다. 탄창 2칸을 차지하지만 높은 장갑을 한 번에 관통합니다."},
	"push_c": {"heat": 4, "name": "충격", "dmg": 2, "pen": 0, "attribute": "physical", "effect": "push", "value": 3, "push_budget_bonus": 1, "compressed": true, "source": "push", "slot_cost": 1, "anchor": "last", "text": "가장 먼저 장전하며 마지막에 발사합니다. 강한 충격으로 적의 다음 접근 거리를 벌립니다."},
	"bore_c": {"heat": 7, "name": "소이", "dmg": 1, "pen": 1, "attribute": "fire", "effect": "burn", "value": 6, "compressed": true, "source": "bore", "slot_cost": 1, "anchor": "", "text": "보호막에 막혀도 화상 최대 6턴. 매 적 행동 직전 HP에 2피해, 보호막·장갑 무시. 탄창 1칸에 집약하는 대신 발열 +7."},
	"charge_c": {"heat": 5, "name": "증폭", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "boost", "value": 4, "boost_rounds": 2, "compressed": true, "source": "charge", "slot_cost": 1, "anchor": "last", "text": "가장 먼저 장전하며 마지막에 발사합니다. 남긴 증폭은 다음 탄창의 첫 공격탄 두 발로 이어집니다. 지원탄은 소비하지 않으며 다른 증폭과 더해집니다."},
	"precise_c": {"heat": 6, "name": "연타탄", "dmg": 3, "pen": 0, "attribute": "physical", "effect": "double", "value": 3, "hits": 3, "compressed": true, "source": "precise", "slot_cost": 1, "anchor": "first", "text": "가장 마지막에 장전하며 첫 발로 같은 적을 3회 타격합니다."},
	"arc_c": {"heat": 6, "name": "전격", "dmg": 4, "pen": 1, "attribute": "electric", "effect": "arc", "value": 2, "arc_targets": 99, "compressed": true, "source": "arc", "slot_cost": 1, "anchor": "first", "text": "가장 마지막에 장전하며 첫 발로 주 표적 뒤의 모든 생존 적에게 전이합니다."},
	# Field-compressed rounds are encounter-only mirrors. They use the same combat
	# profile and fittings as permanent compression, then split back into the two
	# source rounds when fired or discarded.
	"pierce_f": {"heat": 5, "name": "관통", "dmg": 5, "pen": 6, "attribute": "physical", "effect": "", "value": 0, "compressed": true, "temporary": true, "source": "pierce", "slot_cost": 2, "anchor": "", "text": "이번 교전에서 관통 두 장을 한 발에 임시 집약합니다."},
	"push_f": {"heat": 4, "name": "충격", "dmg": 2, "pen": 0, "attribute": "physical", "effect": "push", "value": 3, "push_budget_bonus": 1, "compressed": true, "temporary": true, "source": "push", "slot_cost": 1, "anchor": "last", "text": "이번 교전에서 충격 두 장을 마지막 한 발로 임시 집약합니다."},
	"bore_f": {"heat": 7, "name": "소이", "dmg": 1, "pen": 1, "attribute": "fire", "effect": "burn", "value": 6, "compressed": true, "temporary": true, "source": "bore", "slot_cost": 1, "anchor": "", "text": "임시 압축 · 사용/재장전 시 원본 2장 복원. 보호막에 막혀도 화상 최대 6턴, 매 적 행동 직전 HP에 2피해, 보호막·장갑 무시. 탄창 1칸 · 발열 +7."},
	"charge_f": {"heat": 5, "name": "증폭", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "boost", "value": 4, "boost_rounds": 2, "compressed": true, "temporary": true, "source": "charge", "slot_cost": 1, "anchor": "last", "text": "이번 교전에서 증폭 두 장을 마지막 한 발로 임시 집약합니다."},
	"precise_f": {"heat": 6, "name": "연타탄", "dmg": 3, "pen": 0, "attribute": "physical", "effect": "double", "value": 3, "hits": 3, "compressed": true, "temporary": true, "source": "precise", "slot_cost": 1, "anchor": "first", "text": "이번 교전에서 두 연타탄을 첫 한 발로 임시 집약합니다."},
	"arc_f": {"heat": 6, "name": "전격", "dmg": 4, "pen": 1, "attribute": "electric", "effect": "arc", "value": 2, "arc_targets": 99, "compressed": true, "temporary": true, "source": "arc", "slot_cost": 1, "anchor": "first", "text": "이번 교전에서 전격 두 장을 첫 한 발로 임시 집약합니다. 주 표적 뒤의 모든 생존 적에게 전이합니다."},
	# Advanced profiles preserve each family; field copies use identical rules.
	"prepare_c": {"heat": 3, "name": "예약탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "prepare", "value": 2, "text": "뒤의 전술탄 2발을 다음 패로 예약합니다. 탄창 2칸을 차지하며 총 예약 한도 3장은 유지됩니다.", "slot_cost": 2, "compressed": true, "source": "prepare"},
	"prepare_f": {"heat": 3, "name": "예약탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "prepare", "value": 2, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 뒤의 전술탄 2발을 다음 패로 예약합니다. 탄창 2칸을 차지하며 총 예약 한도 3장은 유지됩니다.", "slot_cost": 2, "compressed": true, "source": "prepare", "temporary": true},
	"disrupt_c": {"heat": 4, "name": "차단탄", "dmg": 0, "pen": 0, "attribute": "electric", "effect": "disrupt", "value": 2, "text": "첫 발 고정. 생존 표적의 발사 준비·충전을 2턴 멈춥니다. 이동과 이미 발사된 탄에는 효과가 없고 적마다 한 번만 적용합니다.", "anchor": "first", "compressed": true, "source": "disrupt"},
	"disrupt_f": {"heat": 4, "name": "차단탄", "dmg": 0, "pen": 0, "attribute": "electric", "effect": "disrupt", "value": 2, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 첫 발 고정. 생존 표적의 발사 준비·충전을 2턴 멈춥니다. 이동과 이미 발사된 탄에는 효과가 없고 적마다 한 번만 적용합니다.", "anchor": "first", "compressed": true, "source": "disrupt", "temporary": true},
	"spread_c": {"heat": 4, "name": "불씨탄", "dmg": 0, "pen": 0, "attribute": "fire", "effect": "spread", "value": 4, "text": "화상 최대 4를 표적 뒤의 가장 가까운 생존 적에게 옮깁니다. 탄창 2칸을 차지하며 원래 적의 화상은 옮긴 만큼 줄어듭니다.", "slot_cost": 2, "compressed": true, "source": "spread"},
	"spread_f": {"heat": 4, "name": "불씨탄", "dmg": 0, "pen": 0, "attribute": "fire", "effect": "spread", "value": 4, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 화상 최대 4를 표적 뒤의 가장 가까운 생존 적에게 옮깁니다. 탄창 2칸을 차지하며 원래 적의 화상은 옮긴 만큼 줄어듭니다.", "slot_cost": 2, "compressed": true, "source": "spread", "temporary": true},
	"sequence_c": {"heat": 5, "name": "연계탄", "dmg": 1, "pen": 1, "attribute": "physical", "effect": "sequence", "value": 3, "text": "마지막 발 고정. 앞서 발사한 다른 탄종마다 피해 +3, 최대 3종. 높은 발열을 감당할 공간을 남겨야 합니다.", "anchor": "last", "compressed": true, "source": "sequence"},
	"sequence_f": {"heat": 5, "name": "연계탄", "dmg": 1, "pen": 1, "attribute": "physical", "effect": "sequence", "value": 3, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 마지막 발 고정. 앞서 발사한 다른 탄종마다 피해 +3, 최대 3종. 높은 발열을 감당할 공간을 남겨야 합니다.", "anchor": "last", "compressed": true, "source": "sequence", "temporary": true},
	"vent_c": {"heat": 0, "name": "열방출탄", "dmg": 1, "pen": 1, "attribute": "physical", "effect": "vent", "value": 3, "heat_spend": 6, "anchor": "last", "text": "마지막 발 고정·탄창 2칸. 발사 직전 열을 최대 6 소모하고 열 1마다 피해 +3. 앞에서 과열되면 발사할 수 없습니다.", "slot_cost": 2, "compressed": true, "source": "vent"},
	"vent_f": {"heat": 0, "name": "열방출탄", "dmg": 1, "pen": 1, "attribute": "physical", "effect": "vent", "value": 3, "heat_spend": 6, "anchor": "last", "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 마지막 발 고정·탄창 2칸. 발사 직전 열을 최대 6 소모하고 열 1마다 피해 +3. 앞에서 과열되면 발사할 수 없습니다.", "slot_cost": 2, "compressed": true, "source": "vent", "temporary": true},
	"shatter_c": {"heat": 3, "name": "파쇄탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "shatter", "value": 5, "text": "첫 발 고정. 직접 피해 없이 장갑을 5 낮춥니다. 배리어를 소모하지 않고 장갑에 적용됩니다.", "anchor": "first", "compressed": true, "source": "shatter"},
	"shatter_f": {"heat": 3, "name": "파쇄탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "shatter", "value": 5, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 첫 발 고정. 직접 피해 없이 장갑을 5 낮춥니다. 배리어를 소모하지 않고 장갑에 적용됩니다.", "anchor": "first", "compressed": true, "source": "shatter", "temporary": true},
	"detonate_c": {"heat": 5, "name": "기폭탄", "dmg": 0, "pen": 0, "attribute": "fire", "effect": "detonate", "value": 1, "text": "마지막 발 고정. 남은 화상의 총 피해를 두 배로 기폭하고 화상을 없앱니다. 장갑·배리어를 무시하지만 화상이 없으면 기폭 피해도 없습니다.", "detonate_scale": 2, "anchor": "last", "compressed": true, "source": "detonate"},
	"detonate_f": {"heat": 5, "name": "기폭탄", "dmg": 0, "pen": 0, "attribute": "fire", "effect": "detonate", "value": 1, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 마지막 발 고정. 남은 화상의 총 피해를 두 배로 기폭하고 화상을 없앱니다. 장갑·배리어를 무시하지만 화상이 없으면 기폭 피해도 없습니다.", "detonate_scale": 2, "anchor": "last", "compressed": true, "source": "detonate", "temporary": true},
	"chase_c": {"heat": 5, "name": "추격탄", "dmg": 2, "pen": 1, "attribute": "physical", "effect": "chase", "value": 7, "text": "직전 탄환이 적을 처치했다면 피해 +7. 발열 5. 전이 처치는 인정하며 요격·턴 종료 화상 처치는 제외합니다.", "compressed": true, "source": "chase"},
	"chase_f": {"heat": 5, "name": "추격탄", "dmg": 2, "pen": 1, "attribute": "physical", "effect": "chase", "value": 7, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 직전 탄환이 적을 처치했다면 피해 +7. 발열 5. 전이 처치는 인정하며 요격·턴 종료 화상 처치는 제외합니다.", "compressed": true, "source": "chase", "temporary": true},
	"bypass_c": {"heat": 4, "name": "우회탄", "dmg": 4, "pen": 2, "attribute": "physical", "effect": "bypass", "value": 1, "text": "첫 발 고정. 앞 적을 건너뛰어 두 번째 적을 공격합니다. 발열 4. 스플린터는 앞 적을 제외한 무작위 표적, 최근접 발사체 요격은 우선합니다.", "anchor": "first", "compressed": true, "source": "bypass"},
	"bypass_f": {"heat": 4, "name": "우회탄", "dmg": 4, "pen": 2, "attribute": "physical", "effect": "bypass", "value": 1, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 첫 발 고정. 앞 적을 건너뛰어 두 번째 적을 공격합니다. 발열 4. 스플린터는 앞 적을 제외한 무작위 표적, 최근접 발사체 요격은 우선합니다.", "anchor": "first", "compressed": true, "source": "bypass", "temporary": true},
	"cool_c": {"heat": 0, "name": "냉각탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "cool", "value": 5, "text": "첫 발 고정. 현재 열을 5 낮춥니다. 중간 발열을 식히는 용도로 배치할 수 없고 직접 피해가 없고 강화 효과를 소비하지 않습니다.", "anchor": "first", "compressed": true, "source": "cool"},
	"cool_f": {"heat": 0, "name": "냉각탄", "dmg": 0, "pen": 0, "attribute": "physical", "effect": "cool", "value": 5, "text": "임시 고급 · 발사 또는 재장전 시 원본 두 장으로 복원. 첫 발 고정. 현재 열을 5 낮춥니다. 중간 발열을 식히는 용도로 배치할 수 없고 직접 피해가 없고 강화 효과를 소비하지 않습니다.", "anchor": "first", "compressed": true, "source": "cool", "temporary": true},
}

const BASE_COMPRESSIONS := {
	"bore_starter": "bore_starter_c",
	"arc_starter": "arc_starter_c",
	"prepare": "prepare_c",
	"disrupt": "disrupt_c",
	"spread": "spread_c",
	"sequence": "sequence_c",
	"vent": "vent_c",
	"shatter": "shatter_c",
	"detonate": "detonate_c",
	"chase": "chase_c",
	"bypass": "bypass_c",
	"cool": "cool_c",

	"pierce": "pierce_c",
	"push": "push_c",
	"bore": "bore_c",
	"charge": "charge_c",
	"precise": "precise_c",
	"arc": "arc_c",
}

const BASE_FIELD_COMPRESSIONS := {
	"bore_starter": "bore_starter_f",
	"arc_starter": "arc_starter_f",
	"prepare": "prepare_f",
	"disrupt": "disrupt_f",
	"spread": "spread_f",
	"sequence": "sequence_f",
	"vent": "vent_f",
	"shatter": "shatter_f",
	"detonate": "detonate_f",
	"chase": "chase_f",
	"bypass": "bypass_f",
	"cool": "cool_f",

	"pierce": "pierce_f",
	"push": "push_f",
	"bore": "bore_f",
	"charge": "charge_f",
	"precise": "precise_f",
	"arc": "arc_f",
}

static var AMMO: Dictionary = _marked(Growth.build(Variants.build(_starter_definitions(Merge.definitions(BASE_AMMO)))))

static func _starter_definitions(base: Dictionary) -> Dictionary:
	var profiles := {
		"bore": {"dmg": 1, "value": 2, "text": "착탄한 적에게 화상 2행동. 장갑을 무시합니다."},
		"arc": {"dmg": 1, "value": 1, "text": "직격 후 표적 뒤의 적 한 기에 1피해를 전이합니다."},
	}
	for family in profiles:
		var id: String = family + "_starter"
		var spec: Dictionary = base[family].duplicate(true)
		spec.merge(profiles[family], true)
		spec.source = family
		base[id] = spec
		for suffix in ["_c", "_f"]:
			var improved: Dictionary = base[family + suffix].duplicate(true)
			improved.compression_source = id
			base[id + suffix] = improved
	return base

## Compressed rounds carry a short mark in their name on every screen (2026-11-12, ammo-naming.md 1):
## 관통 and 압축 관통 (2 → 5 damage) both read 관통 on cards before; the shop alone said 압축.
## A short mark, because the magazine card has room for about four characters.
static func _marked(definitions: Dictionary) -> Dictionary:
	for id in definitions:
		var spec: Dictionary = definitions[id]
		if bool(spec.get("compressed", false)) and not str(spec.get("name", "")).ends_with("+"): spec.name = str(spec.name) + "+"
	return definitions

## A word with its particle (2026-11-28, short v3 names): josa("소이", "로", "으로") → "소이로",
## josa("관통+", "를", "을") → "관통+을". `plain` follows an open syllable (and ㄹ for 로).
static func josa(word: String, plain: String, after_final: String) -> String:
	var bare := word.trim_suffix("+")
	if bare.is_empty(): return word + after_final
	var code := bare.unicode_at(bare.length() - 1)
	if code < 0xAC00 or code > 0xD7A3: return word + after_final
	var final := (code - 0xAC00) % 28
	return word + (plain if final == 0 or (final == 8 and plain == "로") else after_final)
static var COMPRESSIONS: Dictionary = Variants.compressions(BASE_COMPRESSIONS)
static var FIELD_COMPRESSIONS: Dictionary = Variants.compressions(BASE_FIELD_COMPRESSIONS, true)

const GUNS := {
	"single": {"reload_cooling": 8, "heat_limit": 12, "name": "리벳", "role": "특수탄 조합 입문", "capacity": 4, "reload": 1, "bonus": 1, "basic_bonus": 1, "mode": "chain", "identity": "공격탄 피해 +1", "recommendation": "약점탄과 증폭 연계를 섞는 안정형", "text": "전탄 연쇄 · 공격탄 피해 +1 / 일반탄 +1 · 증폭·파쇄·냉각 제외 · 재장전 1턴"},
	"burst": {"reload_cooling": 9, "heat_limit": 14, "name": "래칫", "role": "집중 적중", "capacity": 4, "reload": 2, "bonus": 0, "mode": "chain", "identity": "같은 적 3회 적중마다 추가 피해 4", "recommendation": "증폭 → 연타 · 3번째 타격 계산", "text": "전탄 연쇄 · 주 타격 3회마다 고정 추가 피해 4 · 재장전 2턴"},
	"scatter": {"reload_cooling": 12, "heat_limit": 16, "name": "스플린터", "role": "무작위 분산", "capacity": 5, "reload": 2, "bonus": 0, "mode": "chain", "identity": "탄환마다 무작위 표적 · 넉넉한 탄창", "recommendation": "표적별 확률 · 분산 피해와 전격", "text": "전탄 연쇄 · 생존 적 중 균등 무작위 표적 · 탄창 5칸 / 재장전 2턴"},
	"heavy": {"reload_cooling": 8, "heat_limit": 14, "name": "리액터", "role": "과부하 연사", "capacity": 6, "reload": 2, "bonus": 0, "mode": "chain", "identity": "과열 후 1발 강행 · 냉각 +2행동", "recommendation": "마지막 추가탄으로 화력 또는 냉각 선택", "text": "전탄 연쇄 · 과열 후 남은 탄 1발 추가 사격 후 중단 · 강행 후에도 과열이면 기본 재장전 +냉각 2턴 · 탄창 6칸 / 기본 재장전 2턴"},
	"amplifier": {"reload_cooling": 7, "heat_limit": 10, "name": "스파이크", "role": "한 발 효과 강화", "capacity": 3, "reload": 1, "bonus": 0, "mode": "single", "identity": "단발 2배 · 처치 시 연속", "recommendation": "증폭 +6 · 연타 4×2 · 충격 4m", "text": "1발 발사 · 주 표적 처치 시 계속 · 기본 피해/관통과 효과 강도 2배 · 타격 수/지속 기간 유지 · 재장전 1턴"},
	"rewinder": {"reload_cooling":9,"heat_limit":14,"name":"리와인더","role":"순서 제어","capacity":4,"reload":2,"bonus":0,"mode":"chain","identity":"냉각 때 잔탄 역순","recommendation":"위치 파츠 · 지원탄과 주력 탄의 순서 전환","text":"탄창당 첫 수동 냉각에 고정탄을 제외한 남은 탄 순서를 뒤집습니다. 냉각은 적 1행동, 열 0. 강제 냉각·냉각탄은 반전하지 않습니다."},
	"deadbolt": {"reload_cooling":9,"heat_limit":14,"name":"데드볼트","role":"봉인탄 ×3","capacity":4,"reload":2,"bonus":0,"mode":"chain","identity":"무작위 1발 ×3·봉인","recommendation":"공개된 강화탄을 지원·위치 파츠로 연결","text":"장전 시 무작위 공격탄 1발의 이번 탄창 직접 피해 ×3. 그 탄은 빼낼 수 없고, 발사 전 탄창 교체가 잠깁니다. 냉각·다른 탄 빼내기는 유지합니다."},
}

# Equipment rules stay independent from visual outfit assets.
const MAX_BAG_CAPACITY := 10
const BAG_VERSION := 2
const LEGACY_OUTFIT_HAND := {"work": 6, "carrier": 7, "scout": 5}
const OUTFITS := {
	"work": {"name": "해진 작업복", "hand": 5, "exchange": 1, "role": "균형 있는 준비", "text": "5장 중 고르고, 필요 없는 탄을 1회 교환합니다."},
	"carrier": {"name": "운반용 외투", "hand": 6, "exchange": 0, "role": "넓은 선택 · 교환 없음", "text": "6장을 한 번에 확인합니다. 복장 기본 패 교환은 없습니다."},
	"scout": {"name": "정찰용 작업복", "hand": 4, "exchange": 2, "role": "작은 가방 · 빠른 탐색", "text": "4장 중 고르고, 필요 없는 탄을 최대 2회 교환합니다."},
	"heatworker": {"name": "배관공 방열복", "hand": 7, "exchange": 0, "role": "넓은 수납 · 교환 없음", "text": "7장을 한 번에 확인합니다. 복장 기본 패 교환은 없습니다."},
	"hoist": {"name": "승강로 인양 장구", "hand": 8, "exchange": 0, "role": "넓은 수납 · 교환 없음", "text": "8장을 한 번에 확인합니다. 복장 기본 패 교환은 없습니다."},
	"recovery": {"name": "봉쇄구역 회수 장구", "hand": 9, "exchange": 0, "role": "넓은 수납 · 교환 없음", "text": "9장을 한 번에 확인합니다. 복장 기본 패 교환은 없습니다."},
	"expedition": {"name": "밀폐형 원정복", "hand": 10, "exchange": 0, "role": "넓은 수납 · 교환 없음", "text": "10장을 한 번에 확인합니다. 복장 기본 패 교환은 없습니다."},
}

static func valid_bag_state(state: Dictionary) -> bool:
	if not state.has("bag_version"): return not state.has("bag_upgrades")
	if not state.bag_version is int and not state.bag_version is float: return false
	if state.bag_version != BAG_VERSION or not OUTFITS.has(state.get("outfit", "")): return false
	var upgrades = state.get("bag_upgrades", -1)
	if not upgrades is int and not upgrades is float: return false
	return upgrades == int(upgrades) and upgrades >= 0 and upgrades <= (Roles.BAG_STEPS if Roles.enabled(state) else MAX_BAG_CAPACITY - int(OUTFITS[state.outfit].hand))

static func outfit_name(state: Dictionary) -> String:
	return str(OUTFITS[state.outfit].name) if OUTFITS.has(state.get("outfit", "")) else "기존 가방"

const PARTS := {
	"support_link": {"grade": 0, "name": "보조 연동기", "kind": "module", "effect": "지원탄 다음", "value": "피해 +1", "role": "지원탄과 공격 연결", "upside": "지원탄 바로 다음 공격의 타격당 피해 +1", "downside": "", "text": "같은 탄창에서 지원탄 바로 다음에 쏜 공격탄의 직접 피해가 타격당 +1. 일반탄에도 적용됩니다."},
	"reload_vent": {"grade": 0, "name": "급탄 배기판", "kind": "module", "effect": "교체 후 첫 공격", "value": "발열 −1", "role": "탄창 교체 후 열 관리", "upside": "탄창 교체 후 첫 공격에서 발생 열 −1", "downside": "", "text": "탄창 교체나 비상 보급 뒤 첫 공격탄의 발생 열 −1(최소 0). 앞의 지원탄은 이 효과를 사용하지 않습니다."},
	"magazine_tail": {"grade": 0, "name": "후미 지지대", "kind": "module", "effect": "마지막 공격탄", "value": "피해 +2", "role": "탄창 끝의 탄 활용", "upside": "탄창 마지막 공격탄의 첫 타격 피해 +2", "downside": "", "text": "탄창에 남은 마지막 공격탄의 첫 타격에 직접 피해 +2. 일반탄도 적용되며, 뒤에 지원탄이 남아 있어도 발동합니다."},
	"volley_drive": {"grade": 1, "name": "연쇄 구동핵", "kind": "core", "effect": "타격 성장", "value": "타격 +1 · 잔타 연결", "role": "여러 타격을 전열로", "upside": "타격당 피해 +1 · 남은 타격은 최근접 적으로", "downside": "다회 타격탄 열 +1", "text": "초기 보너스는 직접 타격당 피해 +1. 표적 처치 후 남은 타격은 최근접 표적으로 이어집니다(대상의 장갑·배리어 적용, 속성 효과 재발동 없음). 다회 타격탄 열 +1. 한 전투에서 피해 타격 3회 후 승리하면 추가 피해 +1 성장, 최대 +9. 이번 원정에 유지."},
	"thermal_drive": {"grade": 1, "name": "열압 구동핵", "kind": "core", "effect": "고열 배율 성장", "value": "고열 ×1.50", "heat_limit": -2, "role": "잔열을 큰 화력으로", "upside": "고열 직접 피해 ×1.50 · 열 한계에서 충격파", "downside": "열 한계 −2", "text": "발사 직전 열이 한계의 절반 이상이면 직접 타격 피해를 초기 ×1.50(장갑 차감 전, 소수점 버림)로 강화합니다. 고열 직접 피해를 주고 승리하면 배율 +0.25 성장, 최대 ×3.50. 전투당 1회 성장, 이번 원정 유지. 자신의 발열로 고열 조건을 채우지 않습니다. 고열 공격이 열 한계에 도달해 직접 피해를 주면, 나머지 전열에 장갑 차감 전 1회 타격 피해의 절반을 충격파로 전달합니다. 충격파는 각 대상의 장갑을 적용하고 배리어에 막힙니다. 열 한계 −2."},
	"siege_drive": {"grade": 1, "name": "돌파 구동핵", "kind": "core", "effect": "단타 배율 성장", "value": "단타 ×2.00 · 관통 잔량", "capacity": -1, "role": "큰 한 발로 전열 돌파", "upside": "1회 타격 탄 피해 ×2 · 초과 피해 전달", "downside": "탄창 −1칸", "text": "1회 타격 공격탄의 초기 직접 피해 배율 ×2.00. 처치한 적의 초과 피해를 최근접 표적으로 전달하며 장갑을 다시 차감합니다. 배리어는 잔량을 막습니다. 한 탄의 직접 피해(전달 포함) 8 이상 후 승리하면 배율 +0.25, 최대 ×4.00. 전투당 1회 성장, 이번 원정 유지. 탄창 −1칸. 기폭·전이 피해는 배율/전달 제외."},
	"ordinary_chain": {"grade": 1, "name": "다종 급탄기", "kind": "module", "effect": "마지막 공격 강화", "value": "최대 +6", "role": "탄종 집약", "upside": "마지막 공격탄: 앞선 다른 탄종마다 피해 +2", "downside": "", "text": "탄창의 마지막 공격탄에 앞서 발사한 다른 탄종마다 타격당 피해 +2, 최대 +6. 위력·개조·압축이 달라도 같은 탄종으로 셉니다. 뒤의 지원탄은 마지막 공격 판정에 영향을 주지 않습니다."},
	"compression_sink": {"grade": 1, "name": "압축 안정기", "kind": "module", "effect": "특수탄 다음 압축", "value": "발열 −2", "heat_limit": -1, "role": "압축탄 준비", "upside": "특수탄 직후 압축탄 발열 −2", "downside": "열 한계 −1", "text": "같은 탄창에서 강화되지 않은 특수탄 바로 다음에 쏘는 영구·임시 압축탄의 발생 열 −2(최소 0). 일반탄은 준비에 포함하지 않습니다. 열 한계 −1, 점유 칸·첫/마지막 발 제약은 유지합니다."},
	"cooling_breech": {"grade": 1, "name": "냉각 약실", "kind": "core", "effect": "재장전 냉각", "value": "+4", "capacity": -1, "reload_cooling": 4, "role": "짧은 탄창 순환", "upside": "재장전 냉각 +4", "downside": "탄창 −1칸", "text": "탄창 −1칸, 일반 재장전 냉각 +4. 무기의 재장전 턴은 그대로이며 짧은 사격을 자주 순환하는 구성입니다."},
	"chain_sink": {"grade": 1, "name": "연쇄 방열기", "kind": "module", "effect": "세 번째 발 냉각", "value": "열 −3", "heat_limit": -1, "third_cooling": 3, "role": "긴 탄창의 연결점", "upside": "탄창 세 번째 탄 열 −3", "downside": "열 한계 −1", "text": "탄창의 세 번째 탄이 발사되면 과열 판정 전에 열 −3. 대신 열 한계 −1. 세 번째 발에 도달하지 못하면 냉각되지 않습니다."},
	"indexer": {"grade": 1, "name": "예약 급탄기", "kind": "module", "effect": "예약탄", "value": "예약 +1장", "prepare_bonus": 1, "role": "다음 패 조합", "upside": "예약탄이 예약하는 탄 +1장", "downside": "", "text": "예약탄 뒤에서 다음 패로 예약할 전술탄 +1장. 예약탄 뒤에 실제로 장전한 탄만 대상으로 하며 총 예약은 최대 3장입니다."},
	"radiator": {"grade": 0, "name": "확장 방열판", "kind": "module", "effect": "열 한계", "value": "+3", "heat_limit": 3, "role": "안정적인 연쇄", "upside": "열 한계 +3", "downside": "", "text": "열 한계 +3."},
	"reclaimer": {"grade": 1, "name": "회수 순환펌프", "kind": "module", "effect": "처치 냉각", "value": "열 −2", "cool_on_kill": 2, "role": "처치로 연쇄 유지", "upside": "처치한 탄 열 −2", "downside": "", "text": "탄환의 직접 타격·기폭·전이로 적을 처치하면 열 −2. 한 탄에 한 번, 과열 판정 전에 적용합니다. 요격과 턴 경과 화상은 제외합니다."},
	"ember_core": {"grade": 2, "name": "잔열 노심", "kind": "core", "effect": "고열 화력", "value": "피해 +2", "heat_limit": -2, "hot_damage": 2, "role": "한계 직전의 화력", "upside": "절반 열 이상에서 피해 +2", "downside": "열 한계 −2", "text": "발사 직전 열이 최종 열 한계의 절반 이상이면 타격당 피해 +2. 대신 열 한계 −2. 자신의 발열로 조건을 채우지 못합니다."},
	"none": {"grade": -1, "name": "빈 파츠 슬롯", "kind": "empty", "effect": "장착", "value": "0 / 5", "role": "전투 사이 무료 교체", "upside": "", "downside": "", "text": "파츠를 최대 5개 장착할 수 있습니다. 코어 파츠는 한 개만 장착합니다."},
	"lens": {"grade": 0, "name": "가속 총열", "kind": "module", "effect": "관통탄 강화", "value": "관통 +2", "role": "관통탄 특화", "upside": "원래 관통이 있는 탄 관통 +2", "downside": "", "text": "기본 관통 1 이상인 탄의 관통 +2. 관통 없는 탄에는 효과 없음."},
	"loader": {"grade": 1, "name": "회수 가속기", "kind": "module", "effect": "재장전", "value": "−1턴", "role": "빠른 순환", "upside": "재장전 −1턴", "downside": "", "text": "재장전 비용 −1턴 (최소 1턴)."},
	"supply": {"grade": 1, "name": "확장 탄창", "kind": "module", "effect": "탄창", "value": "+1칸", "role": "긴 연쇄", "upside": "탄창 +1칸", "downside": "", "text": "탄창 +1칸. 탄약 보유 상한은 유지."},
	"coil": {"grade": 0, "name": "열축전 코일", "kind": "module", "effect": "화상 기간", "value": "+1턴", "role": "지속 피해", "upside": "화상 기간 +1턴", "downside": "", "text": "소이의 화상 기간 +1턴(최대 6턴). 불씨탄으로 옮기는 기간 한도 +1턴."},
	"capacitor": {"grade": 0, "name": "전이 축전기", "kind": "module", "effect": "전이", "value": "+1 피해", "role": "다수전 전이", "upside": "전이 피해 +1", "downside": "", "text": "전격 전이 피해 +1."},
	"rammer": {"grade": 0, "name": "충격 가이드", "kind": "module", "effect": "밀치기", "value": "+1m", "role": "거리 제어", "upside": "밀치기·한도 +1m", "downside": "", "text": "충격 밀치기와 탄창당 밀치기 한도 +1m."},
	"sequencer": {"grade": 1, "name": "증폭 시퀀서", "kind": "module", "effect": "증폭", "value": "증폭 +1", "role": "순서 증폭", "upside": "증폭 피해 +1", "downside": "", "text": "증폭의 타격당 추가 피해 +1. 적용 발수는 탄환을 따릅니다."},
	"duplex": {"grade": 1, "name": "복열 노리쇠", "kind": "module", "effect": "연타", "value": "+1 타격", "role": "배리어 · 집중", "upside": "연타 타격 +1", "downside": "", "text": "연타탄 타격 +1."},
	"igniter": {"grade": 1, "name": "점화 약실", "kind": "module", "effect": "점화 추격", "value": "+2 피해", "role": "소이 후속", "upside": "화상 중인 적 피해 +2", "downside": "", "text": "화상 중인 적을 직접 타격할 때 피해 +2."},
	"breaker": {"grade": 0, "name": "배리어 파쇄기", "kind": "module", "effect": "배리어", "value": "+1 파쇄", "role": "다중 타격", "upside": "타격당 배리어 1칸 추가 제거", "downside": "", "text": "타격마다 배리어 1칸 추가 제거."},
	"executioner": {"grade": 0, "name": "처형 조준기", "kind": "module", "effect": "마무리", "value": "+2 피해", "role": "처치선 보정", "upside": "HP 5 이하 적 피해 +2", "downside": "", "text": "발사 직전 HP가 5 이하인 적에게 직접 피해 +2."},
	"reserve": {"grade": 0, "name": "예비 급탄기", "kind": "module", "effect": "패 교환", "value": "+1회", "role": "조합 탐색", "upside": "패 교환 +1회", "downside": "", "text": "교전 시작과 재장전마다 복장의 패 교환 횟수 +1회. 운반용 외투도 1회 교환할 수 있습니다."},
	"opening": {"grade": 1, "name": "선두 격발기", "kind": "module", "effect": "첫 발", "value": "+2 피해", "role": "선두 설계", "upside": "탄창 첫 발 피해 +2", "downside": "", "text": "탄창 첫 발 직접 피해 +2."},
	"third_striker": {"grade":1,"name":"제3 격발기","kind":"module","effect":"세 번째 발","value":"3번째 ×3","role":"주력 탄 타이밍","upside":"탄창의 세 번째 탄 직접 피해 ×3","downside":"","text":"탄창의 세 번째 탄 직접 피해 ×3.\n지원탄 포함 · 연타탄은 1발 · 빼낸 탄 제외.\n냉각: 순서 유지.\n탄창 교체: 순서 초기화.\n화상·기폭·전이 피해 제외."},
	# Tag parts (2026-11-10, tag_build.gd): offered only in tag-build runs (원정 설정).
	"tag_fire_add": {"grade": 0, "name": "화염 점화기", "kind": "module", "effect": "화염 태그", "value": "+2", "role": "화염 가산", "upside": "화염 탄 타격당 +2", "downside": "", "text": "화염 태그가 붙은 공격탄(소이·기폭)의 타격당 피해 +2."},
	"tag_shock_add": {"grade": 0, "name": "전기 증폭 코일", "kind": "module", "effect": "전기 태그", "value": "+2", "role": "전기 가산", "upside": "전기 탄 타격당 +2", "downside": "", "text": "전기 태그가 붙은 공격탄(전격)의 타격당 피해 +2."},
	"tag_multi_add": {"grade": 0, "name": "다회 가속기", "kind": "module", "effect": "다회 태그", "value": "+1", "role": "다회 가산", "upside": "다회 탄 타격당 +1", "downside": "", "text": "두 번 이상 때리는 공격탄의 타격당 피해 +1."},
	"tag_single_add": {"grade": 0, "name": "단타 조준경", "kind": "module", "effect": "단타 태그", "value": "+2", "role": "단타 가산", "upside": "단타 탄 +2", "downside": "", "text": "한 번 때리는 특수 공격탄의 피해 +2."},
	"tag_finisher_add": {"grade": 0, "name": "마무리 조준기", "kind": "module", "effect": "마무리 태그", "value": "+3", "role": "마무리 가산", "upside": "마무리 탄 타격당 +3", "downside": "", "text": "마무리 태그가 붙은 공격탄(추격·기폭)의 타격당 피해 +3."},
	"tag_single_mult": {"grade": 1, "name": "단타 배율기", "kind": "module", "effect": "단타 배율", "value": "×1.5", "role": "단타 배율", "upside": "단타 탄 ×1.5", "downside": "", "text": "한 번 때리는 특수 공격탄의 피해 ×1.5."},
	"tag_hot_mult": {"grade": 1, "name": "고열 배율기", "kind": "module", "effect": "고열 배율", "value": "×1.5", "role": "고열 배율", "upside": "고열일 때 공격 ×1.5", "downside": "", "text": "발사 직전 열이 무기 한계의 절반 이상이면 특수 공격탄 피해 ×1.5."},
	"tag_low_mult": {"grade": 1, "name": "처형 회로", "kind": "module", "effect": "약한 적 배율", "value": "×2", "role": "마무리 배율", "upside": "체력 절반 이하 적 ×2", "downside": "", "text": "체력이 절반 이하인 적에게 특수 공격탄 피해 ×2."},
	"tag_control_mult": {"grade": 1, "name": "경직 추격기", "kind": "module", "effect": "제어된 적 배율", "value": "×2", "role": "제어 배율", "upside": "감속·차단된 적 ×2", "downside": "", "text": "감속되었거나 특수 행동이 차단된 적에게 특수 공격탄 피해 ×2."},
	"tag_fire_deck": {"grade": 1, "name": "화염 탄약고", "kind": "module", "effect": "덱 구성", "value": "×1.5", "role": "화염 덱", "upside": "덱에 화염 탄 6장 이상이면 화염 ×1.5", "downside": "", "text": "덱에 화염 태그 탄(소이·기폭·불씨)이 6장 이상이면 화염 공격탄 피해 ×1.5."},
	"tag_variety": {"grade": 1, "name": "혼합 탄띠", "kind": "module", "effect": "탄창 구성", "value": "+3", "role": "혼합 탄창", "upside": "탄창에 태그 4종 이상이면 +3", "downside": "", "text": "장전된 탄창의 특수탄 태그가 4종 이상이면 특수 공격탄 타격당 피해 +3."},
	"tag_fire_growth": {"grade": 1, "name": "화염 기록기", "kind": "module", "effect": "처치 기록", "value": "최대 +6", "role": "화염 성장", "upside": "화염 처치 3회마다 화염 탄 +1", "downside": "", "text": "장착한 동안 화염 탄으로 3번 처치할 때마다 이번 원정에서 화염 탄 타격당 피해 +1(최대 +6). 분해하면 기록이 사라집니다."},
	"tag_fire_burn": {"grade": 0, "name": "화염 연소기", "kind": "module", "effect": "화염 화상", "value": "+1턴", "role": "화상 지속", "upside": "화염 탄 화상 +1턴", "downside": "", "text": "화염 태그 탄(소이)이 거는 화상 +1턴(최대 6턴). 복제 기판으로 한 번 더 늘릴 수 있습니다."},
	"tag_burning_mult": {"grade": 1, "name": "잔불 추격기", "kind": "module", "effect": "화상 중인 적 배율", "value": "×2", "role": "화상 배율", "upside": "화상 중인 적 ×2", "downside": "", "text": "화상 중인 적에게 특수 공격탄 피해 ×2."},
	"tag_copy": {"grade": 2, "name": "복제 기판", "kind": "module", "effect": "복제", "value": "왼쪽 칸", "role": "효과 복제", "upside": "왼쪽에서 가장 가까운 태그 파츠 효과를 한 번 더", "downside": "", "text": "장착대에서 왼쪽으로 가장 가까운 태그 파츠(가산·배율·구성·성장·화상)의 효과를 한 번 더 적용합니다. 사이의 일반 파츠는 건너뜁니다. 마지막에 장착하면 직전 태그 파츠를 복제합니다."},
	# Build engine trial (2026-11-08, build_engine.gd): offered only in runs with build_engine_version.
	"resonator": {"grade": 2, "name": "연타 공명기", "kind": "module", "effect": "연타 공명", "value": "타격마다 ×1·×2·×3", "role": "연타 결정타", "upside": "연타탄의 n번째 타격 피해 ×n", "downside": "연타탄 열 +1", "text": "연타탄이 같은 적을 때리는 동안 타격마다 배율이 커집니다. 1타 ×1, 2타 ×2, 3타 ×3. 증폭·기록·위치 배율이 모두 곱해집니다. 연타탄 열 +1."},
	"tally": {"grade": 1, "name": "타격 기록기", "kind": "module", "effect": "처치 기록", "value": "최대 +6", "role": "원정 성장", "upside": "연타 처치 3회마다 연타 타격당 +1", "downside": "분해하면 기록 소멸", "text": "장착한 동안 연타탄으로 적을 3번 처치할 때마다 이번 원정에서 연타탄 타격당 피해 +1(최대 +6). 해제해도 기록은 남고, 분해하면 사라집니다."},
	"afterburner": {"grade": 1, "name": "후미 점화기", "kind": "module", "effect": "마지막 발", "value": "+3 피해", "role": "후미 결산", "upside": "탄창 마지막 발 피해 +3", "downside": "재장전 +1턴", "text": "탄창 마지막 발 직접 피해 +3. 재장전 비용이 1턴 증가합니다."},
	"field_press": {"grade": 2, "name": "야전 압축기", "kind": "core", "effect": "현장 압축", "value": "+1회", "role": "압축 빌드", "upside": "교전마다 현장 압축 +1회", "downside": "탄창 −2칸", "text": "교전 시작마다 현장 압축 기회 +1. 대신 탄창 슬롯을 2칸 잃습니다."},
	"overbore": {"grade": 2, "name": "과구경 총열", "kind": "core", "effect": "2칸 공격탄", "value": "피해 +3 · 관통 +2", "role": "중량 압축탄", "upside": "2칸 공격탄 피해 +3 · 관통 +2", "downside": "탄창 −1칸", "text": "2칸을 차지하고 기본 피해가 있는 탄의 타격당 피해 +3·관통 +2. 탄창 −1칸. 1칸 탄과 기본 피해 0인 예약탄 등은 강화하지 않습니다."},
	"inferno": {"grade": 2, "name": "열폭주 노심", "kind": "core", "effect": "화상 기간", "value": "+2턴", "role": "고열 소이", "upside": "화상 기간 +2턴", "downside": "재장전 +1턴", "text": "소이의 화상 기간 +2턴(최대 6턴), 불씨탄으로 옮기는 기간 한도 +2턴. 재장전 비용 +1턴."},
	"arc_splitter": {"grade": 2, "name": "분기 전이기", "kind": "core", "effect": "전이", "value": "+2 · 대상+1", "role": "물량 정리", "upside": "전이 피해 +2 · 대상 +1", "downside": "직접 피해 −1", "text": "전격 전이 피해 +2, 전이 대상 +1. 대신 모든 직접 피해 −1."},
	"momentum": {"grade": 2, "name": "충격 피스톤", "kind": "core", "effect": "밀치기", "value": "+2m", "role": "극단 거리 제어", "upside": "밀치기·한도 +2m", "downside": "직접 피해 −1", "text": "충격 밀치기와 탄창당 한도 +2m. 대신 모든 직접 피해 −1."},
	"triad": {"grade": 2, "name": "삼중 시퀀서", "kind": "core", "effect": "서로 다른 3발", "value": "+5 피해", "role": "혼합 순서", "upside": "서로 다른 3번째 탄 피해 +5", "downside": "일반탄 피해 −1", "text": "직전 두 발과 서로 다른 탄종을 세 번째로 발사하면 직접 피해 +5. 일반탄 직접 피해 −1."},
}

const MAX_EQUIPPED_PARTS := 5

const TACTICAL_AMMO := ["charge", "precise", "pierce", "bore", "push", "arc", "shatter", "detonate", "chase", "bypass", "cool", "charge_hot", "vent", "prepare", "disrupt", "spread", "sequence", "charge_heat"]
const START_DECK := ["charge", "precise", "pierce", "push", "charge", "precise", "pierce", "push", "charge", "precise"]
const GUN_DECKS := {
	"burst": ["charge", "precise", "pierce", "charge", "precise", "pierce", "charge", "precise", "pierce", "precise"],
	"scatter": ["charge", "precise", "arc", "pierce", "charge", "precise", "arc", "pierce", "arc", "precise"],
	"heavy": ["bore", "arc", "push", "pierce", "bore", "arc", "push", "pierce", "bore", "arc"],
	"amplifier": ["charge", "precise", "push", "pierce", "charge", "precise", "push", "pierce", "charge", "pierce"],
}

const ENEMY_NAMES := {
	"spitter": "압력두꺼비",
	"runner": "운반 사족체",
	"wall": "융합 장갑벽",
	"evader": "전도 선체",
	"caster": "신경 교란 부유체",
	"absorber": "흡수 장갑 구체",
	"stance": "태세 교란 드론",
}
const ENEMY_RULES := {
	"runner": "빠른 접근 · 충격으로 시간을 벌 수 있습니다.",
	"wall": "높은 장갑 · 관통이 남는 장갑만큼 피해 감소를 줄입니다.",
	"evader": "전도 선체 · 전기 속성의 주 타격에 추가 피해 2를 받습니다.",
	"caster": "3턴 충전 · 완료 시 자신을 제외한 모든 적을 2m 끌어당깁니다.",
	"absorber": "배리어 · 직접 타격을 수치와 관계없이 먼저 흡수합니다. 화상과 전이는 통과합니다.",
	"stance": "교대 장갑 · 적 전진 뒤 장갑이 4와 0 사이를 오갑니다.",
}
const ENCOUNTERS := [
	{"name": "01 / 폐기물 승강장", "text": "증폭을 마지막에 넣어 먼저 발사하고, 바로 다음 탄을 증폭할까?"},
	{"name": "02 / 장갑 검문", "text": "장갑은 피해를 줄인다. 관통 탄두로 남는 장갑을 없애세요."},
	{"name": "03 / 열처리 통로", "text": "소이의 화상은 재장전 중에도 피해를 줍니다. 접근하는 적과 발열을 함께 살피세요."},
	{"name": "04 / 압축 운반로", "text": "증폭 뒤 연타탄은 증폭 피해를 두 번 적용합니다."},
	{"name": "05 / 무인 정비층", "text": "충격으로 거리를 벌리고 다음 표적 순서를 바꾸세요."},
	{"name": "06 / 전도 경계", "text": "전격은 맞은 적 뒤의 가장 가까운 적에게 피해를 전이합니다."},
	{"name": "07 / 배정되지 않은 자리", "text": "문은 열린다. 그 너머에는 인간의 자리가 배정되어 있지 않다."},
]

# kind, HP, armor, speed, distance. Three formations per floor.
const FORMATIONS := [
	[[["wall", 12, 2, 1, 18]], [["runner", 13, 1, 2, 20]], [["evader", 11, 0, 2, 22]]],
	[[["wall", 17, 3, 1, 20]], [["wall", 12, 2, 1, 20], ["runner", 6, 0, 2, 24]], [["wall", 16, 3, 2, 24]]],
	[[["evader", 15, 1, 2, 24]], [["evader", 10, 1, 2, 22], ["runner", 7, 0, 2, 26]], [["evader", 16, 0, 2, 24]]],
	[[["runner", 11, 1, 2, 22], ["wall", 16, 3, 1, 23]], [["wall", 14, 3, 1, 22], ["evader", 11, 1, 2, 24]], [["runner", 12, 0, 3, 26], ["runner", 14, 1, 2, 28]]],
	[[["runner", 10, 2, 3, 12], ["wall", 17, 3, 2, 23]], [["runner", 13, 1, 4, 16], ["evader", 14, 1, 2, 24]], [["wall", 19, 3, 1, 21], ["runner", 12, 0, 4, 18]]],
	[[["runner", 8, 0, 3, 16], ["evader", 5, 0, 2, 18], ["wall", 14, 3, 1, 23]], [["runner", 10, 1, 3, 17], ["wall", 15, 3, 2, 21], ["evader", 5, 0, 2, 19]], [["evader", 8, 1, 2, 16], ["runner", 6, 0, 3, 18], ["wall", 16, 3, 1, 23]]],
	[[["runner", 12, 1, 3, 27], ["wall", 22, 3, 2, 29], ["evader", 14, 1, 2, 31]], [["wall", 20, 3, 2, 26], ["runner", 13, 0, 3, 29], ["evader", 15, 1, 2, 31]], [["evader", 14, 1, 2, 26], ["wall", 22, 3, 2, 29], ["runner", 14, 1, 3, 31]]],
]

const COURSE_GRANTS := [["charge", "charge"], ["pierce"], ["bore"], ["precise"], ["push"], ["arc"], []]
const LESSONS := [
	"피해 → HP · 증폭 바로 뒤의 한 발이 강해집니다",
	"관통 → 장갑 · 관통 탄두는 장갑 감소를 줄입니다",
	"화상은 보호막을 무시하고 적 행동 직전에 피해를 줍니다",
	"연타탄은 두 번 공격 · 증폭도 두 번 적용됩니다",
	"충격은 2m 밀어 거리와 다음 표적을 바꿉니다",
	"전격은 맞은 적 뒤의 가장 가까운 적에게 2피해를 전이합니다",
	"마지막 교전 · 피해·거리·속성을 한 순서로 설계하세요",
]

static func lesson(state: Dictionary) -> String:
	match int(state.floor):
		2: return "화상은 전진 직전에 턴당 %d피해를 줍니다" % burn_damage(state)
		4: return "충격은 %dm 밀어 거리를 벌립니다" % effect_value("push", state)
		5: return "전격은 맞은 적 뒤의 생존 적에게 %d피해를 전이합니다" % effect_value("arc", state)
	return LESSONS[int(state.floor)]

static func enemy_rule(enemy: Dictionary, state: Dictionary = {}) -> String:
	var rule := _enemy_rule(enemy)
	var factions = preload("res://redesign/faction_combat.gd")
	var faction_rule: String = factions.detail(enemy)
	if not faction_rule.is_empty():
		rule = faction_rule if factions.supporter(enemy) else rule+"\n"+faction_rule
	if int(enemy.get("slow_left",0))>0:rule+="\n경직 %d행동 · 접근량 절반(올림), 이동 시 최소 1"%int(enemy.slow_left)
	if pressure_combat(state) and maxi(int(enemy.get("def",0)),int(enemy.get("guard_armor",0)))>0:
		rule += "\n장갑 1마다 직접 피해 −10%(최대 −80%). 관통과 파쇄로 줄이고, 화상·전이는 장갑을 무시합니다."
	return rule

static func _enemy_rule(enemy: Dictionary) -> String:
	if preload("res://redesign/noble_house.gd").active(enemy): return preload("res://redesign/noble_house.gd").detail(enemy)
	if preload("res://redesign/central_guard.gd").active(enemy): return preload("res://redesign/central_guard.gd").detail(enemy)
	var kind := str(enemy.get("kind", ""))
	var parts: PackedStringArray = []
	if int(enemy.get("jammed", 0)) > 0: parts.append("특수 행동 차단 %d턴" % int(enemy.jammed))
	elif bool(enemy.get("disrupted", false)): parts.append("차단 소진")
	if preload("res://redesign/garden_hunters.gd").pursuer(enemy):
		parts.append(preload("res://redesign/garden_hunters.gd").rule(enemy))
	if preload("res://redesign/garden_hunters.gd").active(enemy):
		parts.append(preload("res://redesign/garden_hunters.gd").intent(enemy))
		parts.append(preload("res://redesign/garden_hunters.gd").rule(enemy))
		match preload("res://redesign/boss_skills.gd").call_status(enemy):
			"preparing": parts.append("증원 호출 준비 중")
			"blocked": parts.append("증원 호출 일시 중단")
			"called": parts.append("증원 호출 완료")
		if preload("res://redesign/boss_skills.gd").caller(enemy): parts.append("호출 준비를 마치면 대기 중인 2기가 빈 전열에 투입됩니다. 호출은 전투당 1회이며 차단탄으로 늦출 수 있습니다. 호출된 적은 등장 행동에 이동하지 않습니다.")
		return " · ".join(parts)
	if preload("res://redesign/foundry_workers.gd").winding(enemy):
		parts.append(preload("res://redesign/foundry_workers.gd").intent(enemy))
		parts.append("축압 중 매 행동 %dm 접근 · %d번째 행동 %dm 전진 → 다음 행동 정지. 호위는 당기지 않습니다." % [int(enemy.speed),int(enemy.windup_max),int(enemy.speed)+int(enemy.surge)])
		if int(enemy.get("foundry_version", 0)) == 3:
			parts.append("돌진 직후 장갑이 열립니다. 다음 적 행동까지 장갑 0이며, 정지 행동이 끝나면 남은 장갑 %d로 닫힙니다. 파쇄로 깎은 장갑은 복구되지 않습니다. 재장전은 여러 적 행동을 진행할 수 있습니다." % int(enemy.shell_armor))
		return " · ".join(parts)
	if preload("res://redesign/ranged.gd").is_gatekeeper(enemy):
		if preload("res://redesign/boss_skills.gd").salvo(enemy):
			parts.append("문판 장갑 %d · 방어 2턴 → 개방 준비 2턴 → 발사체 2연발. 두 탄은 한 적 행동 간격으로 발사되며 각각 HP 1, 매 적 행동 6m 접근합니다. 생성 행동에는 이동하지 않습니다. 두 탄이 모두 사라진 뒤 열린 채 2행동 회복합니다. 발사 중 차단으로 다음 탄을 늦출 수 있고, 본체를 처치하면 남은 발사를 막습니다. 이미 발사된 탄은 남습니다. 파쇄로 깎은 문판 장갑은 복구되지 않습니다." % int(enemy.guard_armor))
			return " · ".join(parts)
		parts.append("문판 장갑 %d · 방어 2턴 → 개방·발사 준비 2턴. 열린 동안 장갑 0. 파쇄로 깎은 장갑은 다시 닫아도 회복되지 않습니다. 발사체는 HP 1, 매 턴 6m 접근하며 요격할 수 있습니다. 탄 소멸 후 2턴 회복하고 다시 닫습니다." % int(enemy.guard_armor))
		return " · ".join(parts)
	if kind == "spitter":
		var rule := "제자리에서 2행동 준비 후 발사체 발사 · 발사체는 HP 1, 적 행동마다 6m 접근. 발사한 행동에는 이동하지 않으며 가장 가까우면 다음 탄으로 요격합니다."
		rule += " 탄 소멸 후 1행동 회복, 다음 발사까지 %d행동 준비." % int(enemy.ranged_rearm) if enemy.has("ranged_rearm") else " 탄 소멸 후 1행동 회복."
		parts.append(rule)
		return " · ".join(parts)
	if int(enemy.get("barrier_max", 0)) > 0:
		parts.append("배리어 %d/%d" % [int(enemy.get("barrier", 0)), int(enemy.barrier_max)])
	if int(enemy.get("charge_max", 0)) > 0:
		parts.append("%s %d/%d · 완료 시 다른 적 −%dm" % ["지휘 준비" if str(enemy.get("species",""))=="slum_leader" else "충전",int(enemy.get("charge", 0)), int(enemy.charge_max), int(enemy.get("charge_pull", 2))])
	if bool(enemy.get("stance", false)):
		parts.append("태세 장갑 %d → %d" % [int(enemy.def), 0 if bool(enemy.get("stance_closed", true)) else int(enemy.get("stance_def", 4))])
		if str(enemy.get("species","")) == "slum_plate": parts.append("적이 1행동 할 때마다 장갑이 열리거나 닫힙니다. 열이 0이면 과열 없이 짧게 쏘고, 열이 있으면 냉각해 장갑을 열 수 있습니다. 관통·화상도 유효합니다.")
	if not parts.is_empty():
		return " · ".join(parts)
	var species_rule := preload("res://redesign/slum_roster.gd").rule(enemy)
	if preload("res://redesign/foundry_workers.gd").active(enemy):
		species_rule = {"labor_effigy":"천천히 접근하는 노동 인형 · 높은 체력을 누적 피해로 깎으세요.","mold_worker":"체력이 높은 금형 몸통 · 얇은 장갑을 관통하거나 화상으로 계속 피해를 입히세요.","ash_catcher":"체력이 낮은 작업 호위 · 처치 연쇄와 초과 피해를 연결할 기회입니다."}.get(str(enemy.species),"")
		if int(enemy.get("foundry_version",1))>=2: species_rule=species_rule.replace("얇은 장갑","장갑 3")
	if species_rule.is_empty(): species_rule = preload("res://redesign/residential_roster.gd").rule(enemy)
	return species_rule if not species_rule.is_empty() else str(ENEMY_RULES.get(kind, ""))

static func course_pool(index: int) -> Array:
	var result: Array = []
	for stage in range(index + 1):
		for id in COURSE_GRANTS[stage]:
			if not result.has(id): result.append(id)
	return result

static func axes(state: Dictionary) -> Dictionary:
	return {"armor": not state.get("course", false) or int(state.floor) >= 1}

static func reactor_enabled(state: Dictionary) -> bool:
	return state.get("gun", "") == "heavy" and int(state.get("weapon_version", 0)) >= 1

## 총기별 밸런스 (gun_balance_v3.gd): new runs get their gun's tuned values on top.
static func weapon_spec(state: Dictionary) -> Dictionary:
	return preload("res://redesign/gun_balance_v3.gd").apply(state, _weapon_spec_base(state))

static func _weapon_spec_base(state: Dictionary) -> Dictionary:
	var spec: Dictionary = GUNS[state.get("gun", "single")]
	if WeaponRoles.enabled(state):
		var trial := spec.duplicate()
		trial.name = WeaponRoles.NAMES[WeaponRoles.kind(state)]
		trial.identity = "무작위 1발 강화·봉인" if WeaponRoles.kind(state)=="deadbolt" else "냉각 때 잔탄 역순"
		trial.text = WeaponRoles.TEXT[WeaponRoles.kind(state)]
		return trial
	if pressure_combat(state) and reactor_enabled(state):
		var revised := spec.duplicate()
		revised.identity = "강행 공격 ×2 · 냉각 +2행동"
		revised.text = "전탄 연쇄 · 과열 후 다음 탄 1발 강행 · 강행 공격의 직접 피해 ×2(장갑 적용 전) · 냉각탄으로 한계 아래로 내리면 강제 재장전 없이 종료 · 여전히 과열이면 기본 재장전 +냉각 2턴"
		return revised
	if state.get("gun", "") != "heavy" or reactor_enabled(state): return spec
	var legacy := spec.duplicate()
	legacy.merge({"reload_cooling":6,"heat_limit":13,"capacity":4,"reload":1,"role":"속성 특화 · 이전 원정","identity":"이전 원정 · 화상 피해 4 / 전이 피해 3","text":"이전 원정 규칙 · 소이 화상 피해 4 / 전격 전이 피해 3 · 재장전 1턴"},true)
	return legacy

static func multiplier(state: Dictionary) -> int:
	return 2 if state.get("gun", "single") == "amplifier" else 1

static func equipped_parts(state: Dictionary) -> Array:
	var result: Array = []
	for value in state.get("equipped_parts", []):
		var id := str(value)
		if PARTS.has(id) and id != "none" and not result.has(id): result.append(id)
	var legacy := str(state.get("part", "none"))
	if PARTS.has(legacy) and legacy != "none" and not result.has(legacy): result.append(legacy)
	return result

## Growth structure v2 (2026-11-10): each gun carries the growth drive its first-fight core
## used to provide, so no core is forced mid-run. Climb comparison: removing the first core
## alone failed the 리벳 and 리액터 climbs. Director mapping, before human play.
const GUN_ENGINES := {"single": "siege_drive", "burst": "volley_drive", "heavy": "thermal_drive", "scatter": "volley_drive", "amplifier": "siege_drive", "rewinder": "thermal_drive", "deadbolt": "siege_drive"}

## Ammo overhaul (2026-11-10): support families gain mastery through their effect value
## (boost amount, heat cooled, armor removed, burn moved). Attack families gain per-hit damage
## in growth_structure.gd. 차단·예약 stay out (paused rounds). 배율탄 stays out: a ×2 boost
## carries no flat amount (attack_boosts.gd rejects one).
const SUPPORT_MASTERY_STEPS := {"charge": 1, "charge_heat": 2, "shatter": 1, "cool": 1, "spread": 1}

## Rounds that can be pulled out of one magazine. v2: 예비 급탄기 adds one (its old hand
## exchange has no button in the magazine climb).
static func eject_limit(state: Dictionary) -> int:
	return 2 + (1 + Tuning.star(state, "reserve") if int(state.get("growth_structure_version", 0)) > 0 and has_part(state, "reserve") else 0)

## Launch balance (2026-11-12, launch_balance.gd): 리와인더 carries 돌파 instead of 열압 in new
## runs. Its own trick (rewind by cooling, heat 0) and 열압 (needs heat at half or more) pulled
## against each other; with careful play it lost at the region 2 boss with a fire build and in
## region 4 with a direct build.
const LAUNCH_GUN_ENGINES := {"rewinder": "siege_drive"}
const DRIVE_PARTS := ["volley_drive", "thermal_drive", "siege_drive"]
const STARTER_PARTS := ["support_link", "reload_vent", "magazine_tail"]
const CoreGrowth = preload("res://redesign/core_growth.gd")
## 파츠 등급 v3 (2026-11-19, part_grades_v3.gd): grades by role, one 에픽, ★ growth.
const PartsV3 = preload("res://redesign/part_grades_v3.gd")
## ★ values per part (part_tuning.gd star; 0 before 파츠 등급 v3).
const Tuning = preload("res://redesign/part_tuning.gd")

static func collectible_drives(state: Dictionary) -> bool:
	return int(state.get("growth_structure_version", 0)) >= 2

## The drive a gun carries. launch: true for a new run (or the preparation screen).
static func gun_engine(gun: String, launch: bool) -> String:
	if launch and LAUNCH_GUN_ENGINES.has(gun): return str(LAUNCH_GUN_ENGINES[gun])
	return str(GUN_ENGINES.get(gun, ""))

static func innate_engine(state: Dictionary) -> String:
	if int(state.get("growth_structure_version", 0)) != 1: return ""
	return gun_engine(str(state.get("gun", "")), int(state.get("launch_balance_version", 0)) >= 1)

static func tunable_drive(state: Dictionary) -> String:
	if not collectible_drives(state): return innate_engine(state)
	var cap := PartsV3.drive_limit() if PartsV3.enabled(state) else CoreGrowth.V2_LIMIT
	for id in equipped_parts(state):
		if DRIVE_PARTS.has(id) and int(state.get("engine", {}).get("levels", {}).get(id, 0)) < cap: return id
	return ""

## Equipped parts plus the gun's built-in drive (v2). Use for effects, never for slot limits.
static func active_parts(state: Dictionary) -> Array:
	var result := equipped_parts(state)
	var engine := innate_engine(state)
	if not engine.is_empty() and not result.has(engine): result.append(engine)
	# 손패 빌드 v2 (hand_build.gd): redesigned parts no longer act through their old rule.
	if int(state.get("special_hand_version", 0)) >= 2: result = hand_build().filter_active(state, result)
	return result

static var _hand_build: GDScript = null
## Loaded on first use: hand_build.gd preloads this file.
static func hand_build() -> GDScript:
	if _hand_build == null: _hand_build = load("res://redesign/hand_build.gd")
	return _hand_build

static func has_part(state: Dictionary, id: String) -> bool:
	return active_parts(state).has(id)

# Grade is acquisition rarity/build scope, independent from the core equipment limit.
static func part_grade(id: String, state: Dictionary = {}) -> int:
	if PartsV3.enabled(state) and PARTS.has(id): return PartsV3.grade(id, int(PARTS[id].get("grade", -1)))
	if collectible_drives(state) and DRIVE_PARTS.has(id): return 2
	return int(PARTS.get(id, {}).get("grade", -1))

static func part_grade_name(id: String, state: Dictionary = {}) -> String:
	var value := part_grade(id, state)
	if value < 0: return ""
	return PartsV3.NAMES[value] if PartsV3.enabled(state) else ["일반", "고급", "희귀"][value]

static func part_grade_color(id: String, state: Dictionary = {}) -> Color:
	# 파츠 등급 v3: steel · blue · violet (ui/part_grade_style.gd), shared with the card frames.
	if PartsV3.enabled(state): return preload("res://redesign/ui/part_grade_style.gd").color(maxi(0, part_grade(id, state)))
	return [Color("9aa9a0"), Color("94b7ce"), Color("c7a476")][maxi(0, part_grade(id, state))]

static func part_grade_summary(id: String, state: Dictionary = {}) -> String:
	if part_grade(id) < 0: return "빈 슬롯"
	# Growth structure v2 lifts the one-core limit (growth_structure.gd).
	var core_line := " · 코어" if int(state.get("growth_structure_version", 0)) == 1 else " · 코어 · 최대 1개 장착"
	# Part type by gun component (2026-11-11, part_slots.gd) instead of the generic 모듈.
	var kind := str(preload("res://redesign/part_slots.gd").name_of(id))
	if PartsV3.enabled(state) and part_grade(id, state) >= 0:
		var grade := part_grade(id, state)
		return part_grade_name(id, state) + " · " + kind + (" · 1개만 장착" if grade == PartsV3.EPIC else "")
	return part_grade_name(id, state) + " · " + kind + (core_line if is_core_part(id, state) else "")

static func is_core_part(id: String, state: Dictionary = {}) -> bool:
	return not collectible_drives(state) and PARTS.has(id) and str(PARTS[id].get("kind", "module")) == "core"

## state: the run (model) state. Growth structure v2 (growth_structure.gd) lifts the one-core limit.
static func valid_part_set(gun: String, ids: Array, state: Dictionary = {}) -> bool:
	if ids.size() > MAX_EQUIPPED_PARTS: return false
	var seen: Array = []
	var cores := 0
	for value in ids:
		var id := str(value)
		if id == "none" or seen.has(id) or not accepts_part(gun, id): return false
		seen.append(id)
		if is_core_part(id, state) and int(state.get("growth_structure_version", 0)) == 0: cores += 1
	if PartsV3.enabled(state) and PartsV3.epic_count(state, ids) > PartsV3.EPIC_LIMIT: return false
	return cores <= 1

static func damage(id: String, state: Dictionary) -> int:
	if not is_attack(id): return 0
	var gun: Dictionary = weapon_spec(state)
	var bonus := int(gun.get("basic_bonus", gun.bonus)) if source_id(id) == "basic" else int(gun.bonus)
	if str(AMMO[id].effect) in ["boost", "shatter", "cool", "prepare", "disrupt", "spread"]: bonus = 0
	var result := int(AMMO[id].dmg) * multiplier(state) + bonus
	if AmmoV3.traded(state): result -= AmmoV3.direct_penalty(id, AMMO)
	if has_part(state, "overbore") and heavy_attack(id, state): result += 3 + Tuning.star(state, "overbore")
	if has_part(state, "arc_splitter") and not (PartsV3.epic_relief and PartsV3.enabled(state)): result -= 1 - mini(1, Tuning.star(state, "arc_splitter"))
	if has_part(state, "momentum"): result -= preload("res://redesign/part_tuning.gd").momentum_penalty(state)
	if has_part(state, "lens") and int(AMMO[id].pen) > 0: result += preload("res://redesign/part_tuning.gd").lens_damage(state)
	if source_id(id) == "basic" and has_part(state, "triad"): result -= 1
	return maxi(0, result)

static func penetration(id: String, state: Dictionary) -> int:
	if AmmoV3.traded(state) and AmmoV3.no_penetration(id, AMMO): return 0
	var base := int(AMMO[id].pen) + (2 if revised_combat(state) and source_id(id) == "pierce" else 0)
	return base * multiplier(state) + (2 if has_part(state, "lens") and int(AMMO[id].pen) > 0 else 0) + (2 if has_part(state, "overbore") and heavy_attack(id, state) else 0)

## 과구경 총열's target: a two-slot attack; in 탄환 v3 runs a grown 탄두.
static func heavy_attack(id: String, state: Dictionary) -> bool:
	return is_heavy_attack(id) or (AmmoV3.enabled(state) and AmmoV3.grown_warhead(id, AMMO))

static func is_heavy_attack(id: String) -> bool:
	return slot_cost(id) >= 2 and int(AMMO[id].dmg) > 0

static func ordinary_link(previous: String, current: String) -> bool:
	return AMMO.has(previous) and grade(previous) == 0 and grade(current) == 0 and source_id(previous) != source_id(current) and int(AMMO[current].dmg) > 0

static func compression_link(previous: String, current: String) -> bool:
	return AMMO.has(previous) and grade(previous) == 0 and is_upgraded(current)

static func is_upgraded(id: String) -> bool:
	return is_compressed(id) or Growth.level(id, AMMO) > 0

static func growth_stat(id: String, state: Dictionary) -> Dictionary:
	# 탄환 v3 장약 that grow by reach: how many attack rounds carry them.
	if str(AMMO[id].effect) in ["twin", "aim", "brake", "jam"]:
		return {"label":"실리는 공격탄", "value":AmmoV3.charge_growth_text(id, AMMO)}
	match Growth.axis(AMMO[id]):
		"duration": return {"label":"화상 기간", "value":burn_amount(id, state)}
		"relay": return {"label":"전이 피해", "value":effect_value(id, state)}
		"slow": return {"label":"경직 기간", "value":slow_duration(id, state, equipped_parts(state))}
	return primary_stat(id, state)

static func slow_duration(id: String, state: Dictionary, parts: Array) -> int:
	return mini(4, Roles.slow_duration(state, is_compressed(id), parts) + int(AMMO[id].get("slow_growth", 0)))

static func is_attack(id: String) -> bool:
	return str(AMMO[id].effect) not in ["boost", "shatter", "cool", "prepare", "disrupt", "spread", "twin", "aim", "brake", "jam", "echo", "mark"]

static func has_incendiary_round(state: Dictionary) -> bool:
	return state.get("deck", []).any(func(id): return AMMO.get(id, {}).get("effect") == "burn")

static func ammo_role(id: String) -> String:
	match str(AMMO[id].effect):
		"boost", "echo", "mark": return "강화"
		"shatter", "disrupt", "spread", "burn", "push": return "준비"
		"cool", "prepare": return "관리"
		"detonate", "chase", "vent", "sequence": return "마무리"
	return "공격"

static func boost_factor(id: String, state: Dictionary) -> int:
	var base := int(AMMO[id].get("boost_factor", 1))
	var factor := 1 + (base - 1) * multiplier(state)
	return mini(3, factor) if Growth.level(id, AMMO) > 0 else factor

static func boost_label(id: String, state: Dictionary) -> String:
	return "×%d" % boost_factor(id, state) if boost_factor(id, state) > 1 else "+%d" % effect_value(id, state)

static func primary_stat(id: String, state: Dictionary) -> Dictionary:
	var effect := str(AMMO[id].effect)
	var value := effect_value(id, state)
	match effect:
		"boost": return {"label":"고열 공격" if bool(AMMO[id].get("boost_hot",false)) else "다음 공격", "value":boost_label(id, state)}
		"shatter": return {"label":"장갑", "value":"−%d" % value}
		"cool": return {"label":"냉각", "value":"−%d" % value}
		"prepare": return {"label":"예약", "value":"%d발" % value}
		"disrupt": return {"label":"경직 기간", "value":str(slow_duration(id,state,equipped_parts(state)))} if Roles.enabled(state) else {"label":"차단", "value":"%d턴" % value}
		"spread": return {"label":"화상 옮김", "value":"%d" % value}
		"twin": return {"label":"다음 공격 타격", "value":"×2"}
		"aim": return {"label":"다음 공격 표적", "value":"→2"}
		"brake": return {"label":"다음 공격 감속", "value":"%d행동" % AmmoV3.carry_actions(id, AMMO)}
		"jam": return {"label":"다음 공격 차단", "value":"%d행동" % AmmoV3.carry_actions(id, AMMO)}
		"echo": return {"label":"다음 공격탄", "value":"2발"}
		"mark": return {"label":"표식 타격당", "value":"+%d" % AmmoV3.MARK_BONUS}
		"burn": return {"label":"행동당 화상", "value":str(burn_damage(state))}
		"detonate": return {"label":"화상 폭발", "value":"×%d" % maxi(1, int(AMMO[id].get("detonate_scale", 1)))}
	return {"label":"피해", "value":str(damage(id, state)) + ("×%d" % hit_count(id, state) if effect == "double" else "")}

static func boost_rounds(id: String) -> int:
	return int(AMMO.get(id, {}).get("boost_rounds", 0))

static func effect_value(id: String, state: Dictionary) -> int:
	var effect := str(AMMO[id].effect)
	var value := int(AMMO[id].value) * multiplier(state)
	if effect == "arc" and state.get("gun", "") == "heavy" and not reactor_enabled(state): value = 3
	if effect == "arc" and has_part(state, "capacitor"): value += 1 + Tuning.star(state, "capacitor")
	if effect == "arc" and has_part(state, "arc_splitter"): value += 2 + (Tuning.star(state, "arc_splitter") if PartsV3.epic_relief and PartsV3.enabled(state) else maxi(0, Tuning.star(state, "arc_splitter") - 1))
	if effect == "push" and has_part(state, "rammer"): value += 1 + Tuning.star(state, "rammer")
	if effect == "push" and has_part(state, "momentum"): value += 2 + Tuning.star(state, "momentum")
	if effect == "boost" and int(AMMO[id].get("boost_factor", 1)) == 1 and has_part(state, "sequencer"): value += sequencer_bonus(state)
	if effect == "prepare": value = mini(3, value + (1 + Tuning.star(state, "indexer") if has_part(state, "indexer") else 0))
	if effect == "spread":
		if has_part(state, "coil"): value += preload("res://redesign/part_tuning.gd").coil_duration(state)
		if has_part(state, "inferno"): value += 2
	if int(state.get("growth_structure_version", 0)) > 0: value += int(state.get("mastery", {}).get(source_id(id), 0)) * int(SUPPORT_MASTERY_STEPS.get(source_id(id), 0))
	# 탄환 v3 계열 숙련: 전격 과전류 +2, 충격 밀어내기 +1m, 증폭 증강 +2 per level.
	if AmmoV3.enabled(state):
		match effect:
			"arc": value += 2 * AmmoV3.mastery_level(state, "arc", "b")
			"push": value += AmmoV3.mastery_level(state, "push", "a")
			"boost": value += 2 * AmmoV3.mastery_level(state, "charge", "a")
	return value

static func prior_kind_count(prior: Array, current: String) -> int:
	var kinds: Array = []
	for id in prior:
		var kind := source_id(str(id))
		if kind != source_id(current) and not kinds.has(kind): kinds.append(kind)
	return mini(3, kinds.size())

static func uses_hot_effect(state: Dictionary) -> bool:
	if has_part(state, "ember_core") or has_part(state, "thermal_drive"): return true
	return state.get("deck", []).any(func(id): return bool(AMMO.get(str(id), {}).get("boost_hot", false)))

static func burn_damage(state: Dictionary) -> int:
	var base:=4 if state.get("gun", "") == "amplifier" or (state.get("gun", "") == "heavy" and not reactor_enabled(state)) else 2
	# 탄환 v3 소이 숙련 맹렬: burn damage +1 per level.
	return base+Roles.burn_growth(state,equipped_parts(state))+AmmoV3.mastery_level(state, "bore", "b")

static func push_budget(state: Dictionary) -> int:
	return 2 * multiplier(state) + (1 + Tuning.star(state, "rammer") if has_part(state, "rammer") else 0) + (2 + Tuning.star(state, "momentum") if has_part(state, "momentum") else 0) + AmmoV3.mastery_level(state, "push", "a")

static func hit_count(id: String, state: Dictionary) -> int:
	var hits := int(AMMO[id].get("hits", 2 if str(AMMO[id].effect) == "double" else 1))
	if source_id(id) == "precise" and has_part(state, "duplex"): hits += duplex_bonus(state)
	# 연타 공명기 ★ (파츠 등급 v3): each ★ adds a hit to 연타 rounds.
	if str(AMMO[id].effect) == "double" and has_part(state, "resonator"): hits += Tuning.star(state, "resonator")
	return hits

static func weakness_bonus(id: String, enemy: Dictionary) -> int:
	return 2 if str(enemy.get("weakness", "")) == str(AMMO[id].attribute) else 0

static func chains(state: Dictionary) -> bool:
	return str(GUNS[state.gun].mode) == "chain"

static func capacity(state: Dictionary) -> int:
	var result := int(weapon_spec(state).capacity) + int(state.get("capacity_bonus", 0))
	if preload("res://redesign/magazine_trial.gd").enabled(state): result += preload("res://redesign/magazine_trial.gd").EXTRA_SLOTS
	if has_part(state, "supply"): result += 1 + Tuning.star(state, "supply")
	# 탄환 v3 탄창 자동 성장: +1 slot once a magazine takes a third special (ammo_v3.gd).
	result += AmmoV3.magazine_bonus(state)
	# 탄환 v3 복장별 탄창 (ammo_v3 8): the outfit fixes the magazine for the run.
	result += AmmoV3.outfit_magazine(state)
	# 관문 탄창 확장 (gate_upgrades.gd "magazine", ammo_v3 7): +1 slot per level.
	result += int(state.get("gate_mods", {}).get("magazine", 0))
	if has_part(state, "field_press"): result -= 2
	if has_part(state, "overbore"): result -= 1
	for part in equipped_parts(state):
		if part == "siege_drive" and not PartsV3.siege_slot_cost(state): continue
		result += int(PARTS[part].get("capacity", 0))
	return maxi(1, result)

static func supply_capacity(state: Dictionary) -> int:
	return 0 if uses_ammo_cards(state) else capacity(state) + (2 if has_part(state, "reserve") else 0)

static func exchange_capacity(state: Dictionary) -> int:
	var base := int(OUTFITS[state.outfit].exchange) if OUTFITS.has(state.get("outfit", "")) else 1
	return base + (1 if has_part(state, "reserve") else 0)

static func reload_modifier(state: Dictionary) -> int:
	var value := -1 - Tuning.star(state, "loader") if has_part(state, "loader") else 0
	if has_part(state, "afterburner"): value += preload("res://redesign/part_tuning.gd").afterburner_swap(state)
	if has_part(state, "inferno") and not (PartsV3.epic_relief and PartsV3.enabled(state)): value += 1 - mini(1, Tuning.star(state, "inferno"))
	return value

static func heat_cost(id: String) -> int:
	return int(AMMO.get(id, {}).get("heat", 0))

## The heat a round adds when fired: the 탄환 v3 table in v3 runs (탄두 3 · 충격 2 · 장약 1, a grown
## 탄두's extension slot 1), else the round's own heat.
static func round_heat(id: String, state: Dictionary, extension: bool = false) -> int:
	if AmmoV3.enabled(state):
		var v3 := AmmoV3.heat(id, AMMO, extension, AmmoV3.traded(state))
		if v3 >= 0: return v3
	return heat_cost(id)

static func hand_capacity(state: Dictionary) -> int:
	if OUTFITS.has(state.get("outfit", "")):
		if int(state.get("bag_version", 0)) != BAG_VERSION: return int(LEGACY_OUTFIT_HAND.get(state.outfit, OUTFITS[state.outfit].hand))
		return mini(MAX_BAG_CAPACITY, int(OUTFITS[state.outfit].hand) + int(state.get("bag_upgrades", 0)))
	# Existing runs without an outfit retain their original hand/slot relationship.
	return maxi(5, capacity(state) + 2)

static func reload_cooling(state: Dictionary) -> int:
	var result := int(weapon_spec(state).reload_cooling)
	for part in equipped_parts(state): result += int(PARTS[part].get("reload_cooling", 0))
	return maxi(1, result)

static func heat_after_reload(state: Dictionary) -> int:
	var current := int(state.get("heat", 0))
	if preload("res://redesign/fire_heat_trial.gd").separate_reload(state):
		return maxi(0,current-replacement_cooling(state))
	return 0 if current >= heat_limit(state) else maxi(0, current - reload_cooling(state))

static func replacement_cooling(state: Dictionary)->int:
	if not preload("res://redesign/fire_heat_trial.gd").separate_reload(state):return reload_cooling(state)
	var part_bonus:=0
	for part in equipped_parts(state):part_bonus+=int(PARTS[part].get("reload_cooling",0))
	return preload("res://redesign/fire_heat_trial.gd").reload_amount(state,part_bonus)

static func heat_limit(state: Dictionary) -> int:
	var limit := int(weapon_spec(state).heat_limit)
	# 관문 탄창 확장 (ammo_v3 7): the extra slot comes with the heat to fire it.
	limit += AmmoV3.GATE_MAGAZINE_HEAT * int(state.get("gate_mods", {}).get("magazine", 0)) + AmmoV3.outfit_heat(state)
	# 발수 2배 실험 (probe only, magazine_trial.gd volley_trial).
	limit += preload("res://redesign/magazine_trial.gd").volley_trial_heat(state)
	for part in equipped_parts(state): limit += int(PARTS[part].get("heat_limit", 0)) + preload("res://redesign/part_tuning.gd").heat_limit_fix(state, part) + (Tuning.star(state, part) if part == "radiator" else 0)
	# 승천 19 (ascension.gd); 0 off the ladder.
	var Ascension = preload("res://redesign/ascension.gd")
	limit += Ascension.heat_limit_delta(Ascension.level_of(state))
	return maxi(1, limit)

static func hot_threshold(state: Dictionary) -> int:
	return ceili(heat_limit(state) * 0.5)

static func heat_label(id: String, state: Dictionary) -> String:
	return "0~−%d" % int(AMMO[id].heat_spend) if str(AMMO[id].effect) == "vent" else ("%+d" % heat_delta(id, state)).replace("-", "−")

static func heat_delta(id: String, state: Dictionary) -> int:
	return -effect_value(id, state) if str(AMMO[id].effect) == "cool" else Roles.base_heat(state,round_heat(id, state)) + part_heat_bonus(id,state)

static func part_heat_bonus(id: String, state: Dictionary) -> int:
	var bonus := 1 if is_attack(id) and has_part(state,"volley_drive") and hit_count(id,state)>1 else 0
	if revised_combat(state) and source_id(id) == "precise" and has_part(state,"duplex"): bonus += 1 - mini(1, Tuning.star(state, "duplex"))
	if int(state.get("build_engine_version", 0)) == 1 and str(AMMO[id].effect) == "double" and has_part(state, "resonator") and preload("res://redesign/part_tuning.gd").resonator_heats(state): bonus += 1
	return bonus

static func field_compression_bonus(state: Dictionary) -> int:
	return 1 if has_part(state, "field_press") else 0

static func arc_target_bonus(state: Dictionary) -> int:
	return (1 if has_part(state, "arc_splitter") else 0) + AmmoV3.mastery_level(state, "arc", "a")

# Optional marker keeps in-progress legacy runs on their original supply rules.
static func uses_ammo_cards(state: Dictionary) -> bool:
	return int(state.get("ammo_cycle", 0)) == 1

static func cycle_start_deck(tactical: Array) -> Array:
	var result: Array = tactical.slice(0, 7)
	result.append_array(["basic", "basic", "basic"])
	return result

static func start_deck(gun: String) -> Array:
	return cycle_start_deck(GUN_DECKS.get(gun, START_DECK))

static func accepts_part(gun: String, part: String) -> bool:
	return PARTS.has(part) and (part != "loader" or int(GUNS[gun].reload) > 1)

static func burn_amount(id: String, state: Dictionary) -> int:
	if str(AMMO[id].effect) != "burn": return 0
	var amount := int(AMMO[id].value)
	if has_part(state, "coil"): amount += preload("res://redesign/part_tuning.gd").coil_duration(state)
	if has_part(state, "inferno"): amount += 2 + (Tuning.star(state, "inferno") if PartsV3.epic_relief and PartsV3.enabled(state) else maxi(0, Tuning.star(state, "inferno") - 1))
	# Tag runs: 화염 연소기 (tag_build.gd). Loaded at run time; tag_build.gd preloads this script.
	if int(state.get("tag_build_version", 0)) >= 1: amount += int(load("res://redesign/tag_build.gd").burn_bonus(state, active_parts(state)))
	# 에픽 보강 (2026-11-23): 열폭주 ★2 lifts the 6-action cap, or its +1 would vanish at the cap.
	var cap := 7 if has_part(state, "inferno") and PartsV3.relieved(state, "inferno") and Tuning.star(state, "inferno") >= 2 else 6
	# 탄환 v3 소이 숙련 지속: +1 per level, and the cap with it.
	var lasting := AmmoV3.mastery_level(state, "bore", "a")
	return mini(cap + lasting, amount + lasting)

static func grade(id: String) -> int:
	if Growth.level(id, AMMO) > 0: return 1
	if source_id(id) == "basic" and not is_compressed(id): return -1
	return 1 if is_compressed(id) or id == "charge_hot" else 0

## Text review 2026-11-15: rounds no longer show 기본/일반/고급. After 기본탄 became 일반탄,
## '일반' named a grade, a part grade and a round at once. A round shows what it is instead
## (공격탄/지원탄, 강화탄), the words the part conditions use.
static func grade_name(id: String) -> String:
	if Growth.level(id, AMMO) > 0: return "강화탄 · " + Growth.label(id, AMMO)
	if is_temporary(id): return "임시 강화탄"
	if is_compressed(id): return "강화탄"
	return "공격탄" if is_attack(id) else "지원탄"

static func grade_detail(id: String, state: Dictionary = {}) -> String:
	return class_tag(id, state) + (" · 사용 후 원본 2장 복원" if is_temporary(id) else "")

## The classes the part conditions name (단타, 다회 타격탄, 2칸 공격탄, 관통탄, 화염 공격탄),
## first line of every round detail.
static func class_tag(id: String, state: Dictionary = {}) -> String:
	var words: PackedStringArray = []
	if is_attack(id):
		words.append("공격탄")
		var hits := hit_count(id, state)
		words.append("단타" if hits <= 1 else "%d회 타격" % hits)
		if slot_cost(id) > 1: words.append("%d칸" % slot_cost(id))
		if int(AMMO[id].get("pen", 0)) > 0: words.append("관통")
		if str(AMMO[id].effect) in ["burn", "detonate"]: words.append("화염")
	else:
		words.append("지원탄")
	if is_temporary(id): words.append("임시 강화탄")
	elif is_compressed(id): words.append("강화탄")
	if Growth.level(id, AMMO) > 0: words.append(Growth.label(id, AMMO))
	return " · ".join(words)

static func compression_cost_text(id: String, state: Dictionary = {}) -> String:
	var pieces: PackedStringArray = ["열 " + heat_label(id, state if not state.is_empty() else {"gun": "single"}), "%d칸" % slot_cost(id)]
	if anchor(id) == "first": pieces.append("첫 발 고정")
	elif anchor(id) == "last": pieces.append("마지막 발 고정")
	return " · ".join(pieces)

static func is_compressed(id: String) -> bool:
	return AMMO.has(id) and bool(AMMO[id].get("compressed", false))

static func source_id(id: String) -> String:
	return str(AMMO[id].get("source", id)) if AMMO.has(id) else id

static func compression_source(id: String) -> String:
	return str(AMMO[id].get("compression_source", source_id(id)))

static func profile_detail(id: String) -> String:
	var spec: Dictionary=AMMO[id]
	if not spec.get("profile",false): return ""
	var tune:=str(spec.get("tune",""))
	return "위력 %d/5%s" % [int(spec.power), " · 화력 개조(피해 +1)" if tune=="power" else " · 방열 개조(열 −1)" if tune=="cool" else ""]

static func compressed_id(id: String) -> String:
	return str(COMPRESSIONS.get(id, ""))

static func field_id(id: String) -> String:
	return str(FIELD_COMPRESSIONS.get(id, ""))

static func is_temporary(id: String) -> bool:
	return AMMO.has(id) and bool(AMMO[id].get("temporary", false))

static func slot_cost(id: String) -> int:
	return int(AMMO[id].get("slot_cost", 1)) if AMMO.has(id) else 1

static func anchor(id: String) -> String:
	return str(AMMO[id].get("anchor", "")) if AMMO.has(id) else ""

static func slots_used(stack: Array) -> int:
	var total := 0
	for id in stack: total += slot_cost(str(id))
	return total

static func insertion_index(_stack: Array, _id: String) -> int:
	# Both plan and magazine are in FIRING order. New rounds enter at the muzzle.
	return 0

static func loading_order(firing_order: Array) -> Array:
	var result := firing_order.duplicate()
	result.reverse()
	return result

static func insertion_block_reason(stack: Array, id: String, capacity_value: int) -> String:
	if not AMMO.has(id): return "알 수 없는 탄"
	if anchor(id) == "last" and not stack.is_empty(): return "먼저 장전"
	if not stack.is_empty() and anchor(str(stack[0])) == "first": return "선두 탄 회수"
	if slots_used(stack) + slot_cost(id) > capacity_value: return "공간 부족"
	var proposed := stack.duplicate()
	proposed.push_front(id)
	return "" if valid_stack(proposed, capacity_value) else "위치 제약"

static func can_insert(stack: Array, id: String, capacity_value: int) -> bool:
	return insertion_block_reason(stack, id, capacity_value).is_empty()

static func valid_stack(stack: Array, capacity_value: int) -> bool:
	if slots_used(stack) > capacity_value: return false
	var first_seen := false
	var last_seen := false
	for i in range(stack.size()):
		var id := str(stack[i])
		if not AMMO.has(id): return false
		match anchor(id):
			"first":
				if first_seen or i != 0: return false
				first_seen = true
			"last":
				if last_seen or i != stack.size() - 1: return false
				last_seen = true
	return true

static func enemies_for(index: int, run_seed: int = 0, course: bool = false, gun: String = "single") -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + index * 104729 + 700001
	var variant := rng.randi_range(0, 2)
	var offset := 0 if course else rng.randi_range(0, 1)
	var result: Array = []
	var formation: Array = FORMATIONS[index][variant]
	if course and index < 6:
		formation = [
			[["runner", 16 if gun == "single" else 17, 0, 2, 22]],
			[["wall", 17, 3, 1, 22]],
			[["wall", 18, 2, 2, 26]],
			[["runner", 18, 1, 2, 25]],
			[["runner", 8, 2, 3, 6], ["wall", 12, 2, 1, 16]],
			[["runner", 6, 0, 2, 12], ["evader", 2, 0, 2, 14], ["wall", 10, 2, 1, 18]],
		][index]
	for e in formation:
		var enemy := {"kind": e[0], "name": ENEMY_NAMES[e[0]], "hp": e[1], "max_hp": e[1], "def": e[2], "speed": e[3], "distance": e[4] + offset, "burn": 0, "lane": result.size()}
		if str(e[0]) == "evader": enemy.weakness = "electric"
		result.append(enemy)
	return result

static func rewards_for(index: int, run_seed: int, gun: String, course: bool = false) -> Array:
	if index >= ENCOUNTERS.size() - 1: return []
	var pool: Array = ["lens", "loader", "supply", "coil"] if index in [1, 4] else ["bore", "pierce", "precise", "charge", "push", "arc"]
	if course and index != 4: pool = course_pool(index)
	if not accepts_part(gun, "loader"): pool.erase("loader")
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + index * 65537 + 900001
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var value = pool[i]
		pool[i] = pool[j]
		pool[j] = value
	return pool.slice(0, 3)
