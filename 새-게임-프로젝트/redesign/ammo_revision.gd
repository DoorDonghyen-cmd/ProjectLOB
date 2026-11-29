extends RefCounted
## Round rework from the naming review (2026-11-12, user: "전부 진행해 줘" on
## docs/direction/ammo-naming.md). New runs only (model.s.ammo_revision_version).
##  3. 연계탄 said almost the same as the 교차 사격 rule (+2 per other kind fired before).
##     Now it raises the 교차 step by +2 (max +3, mix_combo.gd), so the rounds after it hit harder.
##  4. 예약탄 reserved rounds for the next HAND, which magazine combat does not have (its
##     next-load record was cleared on every load). Now it takes the round behind it out of
##     the magazine and loads it at the very front of the next magazine (max 3, held_front).
const VERSION := 1
const SEQUENCE_STEP := 2
const HELD_LIMIT := 3

static func enabled(state: Dictionary) -> bool:
	return int(state.get("ammo_revision_version", 0)) == VERSION

static func text(id: String, state: Dictionary) -> String:
	var family := str(preload("res://redesign/content.gd").source_id(id))
	# 손패 빌드 v2 (hand_build.gd): 예약탄 grows the next loading hand.
	if family == "prepare" and int(state.get("special_hand_version", 0)) >= 2:
		return "다음 장전 손패 +%d장(최대 +%d). 탄창의 탄을 붙잡아 두지 않습니다." % [maxi(1, preload("res://redesign/content.gd").effect_value(id, state)), 2]
	if not enabled(state): return ""
	if family == "sequence": return "교차 사격 단계 +%d(최대 +3). 다음에 다른 탄종의 공격탄을 쏘면 타격당 해당 단계만큼 추가 피해." % SEQUENCE_STEP
	if family == "prepare": return "뒤의 탄 %d발을 다음 탄창 맨 앞으로 예약. 최대 %d발 보관." % [maxi(1, preload("res://redesign/content.gd").effect_value(id, state)), HELD_LIMIT]
	return ""

static func valid(state: Dictionary) -> bool:
	var version = state.get("ammo_revision_version", 0)
	if not ((version is int or version is float) and int(version) == version and int(version) >= 0 and int(version) <= VERSION): return false
	if not state.has("held_front"): return true
	var held = state.held_front
	if not held is Array or held.size() > HELD_LIMIT or (int(version) == 0 and not held.is_empty()): return false
	for id in held:
		if not preload("res://redesign/content.gd").AMMO.has(str(id)): return false
	return true
