extends RefCounted
## 파츠 등급 v3 (2026-11-19, docs/direction/growth-grades.md; user: "파츠도 등급이 명확해야 할 것
## 같아. 일반, 희귀, 에픽" → "너가 제안한 방식대로 진행해 줘").
## 일반은 더하고, 희귀는 곱하고, 에픽은 규칙을 바꾼다. Trial 1 for new runs (model.s.parts_version):
##  - grades follow the role in the damage formula (GRADES), named 일반·희귀·에픽;
##  - one 에픽 equipped at a time;
##  - every part grows by ★ chosen at the 공방 (일반·희귀 ★1, 에픽 ★2); drives no longer grow by
##    winning — a drive ★ is DRIVE_STAR_LEVELS engine levels (the gate's 구동 강화 is one ★);
##  - the first boss offers three 에픽 beside its rounds (campaign.gd part_rewards).
## Older runs keep their grades, growth and limits.
const Content = preload("res://redesign/content.gd")
const PartTuning = preload("res://redesign/part_tuning.gd")
const StrikerUpgrade = preload("res://redesign/samples/opening_build/third_striker_trial.gd")
const VERSION := 1
const NAMES := ["일반", "희귀", "에픽"]
## Card values that read as a bare number elsewhere ("+3", "+1회"); new runs name what they count.
const CARD_VALUES := {
	"cooling_breech": "냉각 뒤 +3", "radiator": "열 한계 +3", "reclaimer": "처치 열 −2",
	"compression_sink": "강화탄 열 −2", "ember_core": "고열 +3", "loader": "교체 −1행동",
	"supply": "탄창 +1칸", "duplex": "연타 +2타", "igniter": "화상 적 +2", "breaker": "배리어 +1칸",
	"executioner": "약한 적 +4", "reserve": "빼내기 +1회", "ordinary_chain": "탄종마다 +2",
	"tag_low_mult": "약한 적 ×2", "arc_splitter": "전이 +2 · 대상 +1", "triad": "4종 탄창 +3",
	"rammer": "경직 적 +2", "reload_vent": "교체 뒤 열 −1", "tally": "연타 처치로 성장",
}
const EPIC_LIMIT := 1
const EPIC := 2
## One drive ★ = this many engine levels (the gate's V2_STEP); ★2 is the drive's ceiling.
const DRIVE_STAR_LEVELS := 4
## The 2구역 boss (2026-11-20, user after playing: "1구역 클리어 후 에픽은 좀 과한 것 같아"). The first
## boss offers three 희귀 instead (RARE_OFFER_REGION); the 2구역 boss checks the 희귀 build.
const EPIC_OFFER_REGION := 1
const RARE_OFFER_REGION := 0
## 에픽 rarity (2026-11-21, user: "에픽이다 보니 뭔가 좀 희귀하게 등장하는 맛이 있을텐데 그게 안 느껴져").
## Shops and terminals never stock an 에픽; elites may from 3구역 (region index 2) at a low weight, so the
## 2구역 boss is where a run first sees one. Grade weights [일반, 희귀, 에픽] by place.
const EPIC_ELITE_REGION := 2

static func epic_in_offers(node: Dictionary) -> bool:
	return node.get("elite", false) and int(node.get("region", 0)) >= EPIC_ELITE_REGION

static func grade_weights(node: Dictionary) -> Array:
	if node.get("elite", false): return [25, 65, 10] if epic_in_offers(node) else [30, 70, 0]
	return [55, 45, 0] if int(node.get("region", 0)) == 0 else [45, 55, 0]
## 공방 (2026-11-20, user: "공방에서 해야 할 일이 너무 많게 느껴지는데"): on v3 it grows what the run
## owns — 탄환 강화 (2 → 1) and 파츠 ★. 탄종 교체·덱 정리 overlap the rewards, depot and shop, and the
## bag expansion changed no outcome when measured (history/design/growth-grades-v3-process-2026-11-19.md §13), so they leave.
const WORKSHOP_WORKS := ["compress", "grow_ammo", "part_tune"]
const EPIC_OFFERS := 3
## 관문 (2026-11-20, history/design/growth-grades-v3-process-2026-11-19.md §11): on v3 the gate only sets direction — gun mods, mastery and
## the drive ★. Its 전용 탄약 생산권 and paid services (bag, copy, part) overlap the 공방·상점·보스 에픽.
## (gate_upgrades.gd options, campaign.gd can_buy_gate_bag / gate_copy_options / gate_part_offer)
## Measurement only (tests/zone_pressure_climb.gd QA_EPIC_REGION): another boss offers the 에픽.
static var epic_region_override := -1
## Measurement only (QA_EPIC_FIRST, QA_SIEGE_SLOT_FREE): which drive leads the 에픽 offer, and the
## 돌파 구동핵 without its magazine slot cost — to find what holds 스파이크 back (2026-11-20).
static var epic_first_override := ""
static var siege_slot_free := false
## 스파이크 (2026-11-20, history/design/growth-grades-v3-process-2026-11-19.md §12): a gun that fires one round at a time (3-slot magazine)
## pays no magazine slot for the 돌파 구동핵 (9 seeds: 1 → 4 completions). Other guns keep the cost.
static func siege_slot_cost(state: Dictionary) -> bool:
	if siege_slot_free: return false
	return not (enabled(state) and str(Content.GUNS.get(str(state.get("gun", "")), {}).get("mode", "")) == "single")

## 1구역 보스 희귀 3택 1의 첫 장 (2026-11-23, docs/qa/reports/part_concentration_2026-11-23; user: "진행해 줘").
## The old fit table sent 관통·우회탄·충격 decks to the same first card (선두 격발기, 43 of 49 owners),
## and 같은 총 안에서 그 파츠는 완주를 바꾸지 않았다. Each main round now has three fitting 희귀 of its
## own; the first card is whichever of them comes first in the seeded shuffle of the chest.
const RARE_FITS := {
	"pierce": ["opening", "overbore", "afterburner"],
	"bypass": ["opening", "tag_low_mult", "afterburner"],
	"push": ["momentum", "tag_control_mult", "opening"],
	"precise": ["tally", "third_striker", "tag_low_mult"],
	"bore": ["tag_burning_mult", "igniter", "ember_core"],
	"chase": ["tag_low_mult", "afterburner", "opening"],
	"vent": ["tag_hot_mult", "ember_core", "cooling_breech"],
	"arc": ["tag_low_mult", "third_striker", "supply"],
}
## Measurement only (QA_RARE_FIT_LEGACY=1): keep the earlier first card to compare on the same code.
static var rare_fit_legacy := false

## 후반 고착 풀기 (2026-11-23, user: "판마다 다른 흐름으로 가기는 한데, 결국 고착화 되는 것 같아" → "1번부터
## 진행해 줘"). 105판 측정에서 2구역 보스 에픽은 모두 그 총의 구동핵이었고, 5구역 빌드는 총마다 거의 정해져
## 있었다(docs/qa/reports/part_concentration_2026-11-23 §5). New runs: the 에픽 chest no longer leads with the
## gun's own drive (one of the three is still a drive), the first shop no longer fixes the deck's signature part,
## and the first part slot of a reward or shop keeps to the deck's fitting list only half the time.
## Measurement only (QA_FUNNEL_LEGACY=1): the earlier rules, to compare on the same code.
static var funnel_legacy := false
## The shuffled 에픽 chest (①) cost 60 → 41/105 completions in the same-code measurement (2026-11-23):
## partly because the measuring policy left other 에픽 unequipped; taken and equipped (QA_EPIC_TAKE) they
## still trail the growing drives (~45% vs 89% of runs past the 2구역 boss; 분기 전이기 3/28).
## Off by default until decided; QA_EPIC_SPREAD=1 turns it on.
static var epic_spread := false
const FIT_SLOT_PERCENT := 50

## 에픽 보강 (2026-11-23, part_concentration report §7). Taken and equipped with their rounds fed,
## 공명기·열폭주·분기 finished 11 / 13 / 4 of 28 runs past the 2구역 boss against 25 for the gun's own
## drive: they act on a few rounds of the deck while a drive acts on nearly all. With both rules below
## 16 / 17 / 18 of 28. On for new runs; QA_EPIC_KIT=0 / QA_EPIC_RELIEF=0 measure without them.
## epic_kit: taking one of them from the 에픽 chest also swaps the two weakest 일반탄 for its rounds.
static var epic_kit := true
const EPIC_KIT := {"resonator": "precise", "inferno": "bore", "arc_splitter": "arc"}
const EPIC_KIT_COUNT := 2
## epic_relief: 분기 전이기 and 열폭주 노심 start without their cost, and each ★ grows the effect
## (the first ★ used to only remove the cost).
static var epic_relief := true
const RELIEF_COSTS := {"arc_splitter": [" 모든 직접 피해 −1.", ""], "inferno": [" · 탄창 교체 +1행동.", "."]}
const RELIEF_STARS := {
	"arc_splitter": ["전격 전이 피해 +2 → +3", "전이 +3", "전격 전이 피해 +3 → +4", "전이 +4"],
	"inferno": ["화상 기간 +2 → +3행동", "화상 기간 +3", "화상 기간 +3 → +4행동 · 최대 7행동", "화상 기간 +4"],
}

static func relieved(state: Dictionary, id: String) -> bool:
	return epic_relief and enabled(state) and RELIEF_COSTS.has(id)

## Three 에픽 from the shuffled chest with at least one drive among them.
static func epic_chest(shuffled: Array) -> Array:
	var chest: Array = shuffled.slice(0, EPIC_OFFERS)
	if chest.is_empty() or chest.any(func(id): return Content.DRIVE_PARTS.has(str(id))): return chest
	for id in shuffled:
		if Content.DRIVE_PARTS.has(str(id)):
			chest[chest.size() - 1] = id
			break
	return chest

## Whether a new run spreads the offers this way.
static func spread_offers(state: Dictionary) -> bool:
	return enabled(state) and not funnel_legacy

## The chest's first card: the first of the main round's fitting 희귀 in the shuffled chest, or "".
static func rare_fit(shuffled: Array, family: String) -> String:
	if rare_fit_legacy: return ""
	var fits: Array = RARE_FITS.get(family, [])
	for id in shuffled:
		if fits.has(str(id)): return str(id)
	return ""

## Re-graded by role (history/design/growth-grades-v3-process-2026-11-19.md §6). Parts not listed keep their old grade.
const GRADES := {
	# 일반 — adds, simple conditions
	"support_link": 0, "reload_vent": 0, "magazine_tail": 0, "radiator": 0, "lens": 0, "coil": 0,
	"capacitor": 0, "rammer": 0, "breaker": 0, "executioner": 0, "reserve": 0,
	"sequencer": 0, "duplex": 0, "reclaimer": 0, "compression_sink": 0, "chain_sink": 0,
	"indexer": 0, "ordinary_chain": 0,
	# 희귀 — multiplies or strong conditions (선두 격발기 is 첫 발 ×2 under the focus build)
	"third_striker": 1, "opening": 1, "igniter": 1, "ember_core": 1, "afterburner": 1, "loader": 1, "supply": 1,
	"cooling_breech": 1, "overbore": 1, "tally": 1, "momentum": 1, "tag_low_mult": 1,
	"triad": 1, "field_press": 1,
	# 에픽 — changes the rules
	# 열폭주 노심 (지역 불길) and 분기 전이기 (전이 확장) change how a fight plays: 에픽 (2026-11-20).
	"volley_drive": 2, "thermal_drive": 2, "siege_drive": 2, "resonator": 2, "inferno": 2, "arc_splitter": 2, "tag_copy": 2,
}

## ★ of the other parts (trial 2, batch A — damage and heat numbers): [workshop line, card value].
## The 공방 개조 table (PartTuning.SHOP_UPGRADES) keeps its five lines.
const STARS := {
	"executioner": ["체력 30% 이하 적 피해 +4 → +5", "약한 적 +5"],
	"ember_core": ["열 절반 이상 피해 +3 → +4", "고열 피해 +4"],
	"igniter": ["화상 중인 적 피해 +2 → +3", "화상 적 +3"],
	"opening": ["첫 발 ×2 → ×2.5", "첫 발 ×2.5"],
	"ordinary_chain": ["앞선 다른 탄종마다 +2 → +3", "탄종마다 +3"],
	"afterburner": ["증폭된 마지막 단타 ×3 → ×4", "마지막 단타 ×4"],
	"triad": ["특수 공격탄 피해 +3 → +4", "피해 +4"],
	"tally": ["기록 피해 +1 추가", "기록 +1"],
	"cooling_breech": ["냉각 직후 타격당 +3 → +4", "냉각 뒤 +4"],
	"breaker": ["배리어 추가 제거 1 → 2칸", "배리어 2칸 추가"],
	"reclaimer": ["처치한 탄 열 −2 → −3", "처치 열 −3"],
	"compression_sink": ["강화탄 열 −2 → −3", "강화탄 열 −3"],
	"chain_sink": ["3발째 열 −3 → −4", "3발째 열 −4"],
	"reload_vent": ["교체 후 첫 공격 열 −1 → −2", "첫 공격 열 −2"],
	"tag_hot_mult": ["고열 공격 ×1.5 → ×1.75", "고열 ×1.75"],
	"tag_burning_mult": ["화상 중인 적 첫 타격 ×2 → ×2.5", "잔불 ×2.5"],
	"tag_control_mult": ["감속·차단된 적 ×2 → ×2.5", "경직 ×2.5"],
	"tag_single_add": ["단타 탄 +1 → +2", "단타 +2"],
	"tag_fire_add": ["다른 화염탄 뒤 +1 → +2", "화염 +2"],
	# batch B — rules, magazine and control
	"capacitor": ["전격 전이 피해 +1 → +2", "전이 +2"],
	"arc_splitter": ["직접 피해 −1 대가 없음", "전이 +2 · 대가 없음", "전격 전이 피해 +2 → +3", "전이 +3 · 대가 없음"],
	"rammer": ["밀기 +1m → +2m", "경직 +2 · 밀기 +2m"],
	"momentum": ["밀기·한도 +2m → +3m", "밀기 +3m"],
	"sequencer": ["증폭 추가 피해 +3 → +4", "증폭 +4"],
	"duplex": ["연타탄 열 +1 대가 없음", "연타 +2 · 대가 없음"],
	"supply": ["탄창 +1칸 → +2칸", "탄창 +2칸"],
	"loader": ["교체·과열 냉각 −1 → −2행동", "교체 −2행동"],
	"inferno": ["탄창 교체 +1행동 대가 없음", "화상 +2 · 대가 없음", "화상 기간 +2 → +3행동", "화상 +3 · 대가 없음"],
	"overbore": ["2칸 공격탄 피해 +3 → +4", "피해 +4"],
	"radiator": ["열 한계 +3 → +4", "열 한계 +4"],
	"indexer": ["예약 +1장 → +2장", "예약 +2장"],
	"reserve": ["빼내기 +1회 → +2회", "빼내기 +2회"],
	"resonator": ["연타탄 타격 +1", "연타 +1타", "연타탄 타격 +1 더", "연타 +2타"],
	"tag_low_mult": ["체력 절반 이하 적 ×2 → ×2.5", "처형 ×2.5"],
}

static func enabled(state: Dictionary) -> bool:
	return int(state.get("parts_version", 0)) >= VERSION

static func grade(id: String, fallback: int) -> int:
	return int(GRADES.get(id, fallback))

static func is_epic(state: Dictionary, id: String) -> bool:
	return enabled(state) and Content.part_grade(id, state) == EPIC

static func epic_count(state: Dictionary, ids: Array) -> int:
	return ids.filter(func(id): return is_epic(state, str(id))).size()

## ★ steps a part can take this run.
static func star_limit(state: Dictionary, id: String) -> int:
	if not has_star(id): return 0
	return 2 if Content.part_grade(id, state) == EPIC else 1

## ★ exists for the drives, the old 개조 table and STARS (trial 2 fills the rest in batch B).
static func has_star(id: String) -> bool:
	return Content.DRIVE_PARTS.has(id) or PartTuning.SHOP_UPGRADES.has(id) or STARS.has(id)

static func stars(state: Dictionary, id: String) -> int:
	if Content.DRIVE_PARTS.has(id): return int(state.get("engine", {}).get("levels", {}).get(id, 0)) / DRIVE_STAR_LEVELS
	return PartTuning.star(state, id) if enabled(state) else (1 if PartTuning.shop_upgraded(state, id) else 0)

static func can_star(state: Dictionary, id: String) -> bool:
	if not enabled(state) or not Content.equipped_parts(state).has(id): return false
	if Content.DRIVE_PARTS.has(id) and not state.has("engine"): return false
	return stars(state, id) < star_limit(state, id)

## The drive level cap under v3 (★2).
static func drive_limit() -> int:
	return DRIVE_STAR_LEVELS * 2

## "★1 · 타격 +1 → +3" style line for the next ★ of a part.
static func star_text(state: Dictionary, id: String) -> String:
	var next := stars(state, id) + 1
	if Content.DRIVE_PARTS.has(id):
		var Engines = preload("res://redesign/damage_engines.gd")
		var after: Dictionary = state.duplicate(false)
		after.engine = state.get("engine", {}).duplicate(true)
		if not after.engine.has("levels"): after.engine.levels = {}
		after.engine.levels[id] = next * DRIVE_STAR_LEVELS
		# "타격 +1" alone does not say what grows; the card reads "타격당 +1" (content.gd part_spec).
		return "★%d · %s → %s" % [next, str(Engines.value(state, id)).replace("타격 +", "타격당 +"), str(Engines.value(after, id)).replace("타격 +", "타격당 +")]
	return "★%d · %s" % [next, str(PartTuning.SHOP_UPGRADES[id]) if PartTuning.SHOP_UPGRADES.has(id) else star_line(id, next)]

## The workshop line and card value of ★n (an 에픽 lists both of its ★).
static func star_line(id: String, star: int) -> String:
	var entry: Array = _star_entry(id)
	var i := mini(star - 1, entry.size() / 2 - 1) * 2
	return str(entry[i])

static func star_value(id: String, star: int) -> String:
	var entry: Array = _star_entry(id)
	var i := mini(star - 1, entry.size() / 2 - 1) * 2 + 1
	return str(entry[i])

## STARS is read only on v3 runs, so epic_relief alone picks the relieved lines.
static func _star_entry(id: String) -> Array:
	if epic_relief and RELIEF_STARS.has(id): return RELIEF_STARS[id]
	return STARS.get(id, ["", ""])

static func apply_star(state: Dictionary, id: String) -> bool:
	if not can_star(state, id): return false
	if Content.DRIVE_PARTS.has(id):
		state.engine.levels[id] = (stars(state, id) + 1) * DRIVE_STAR_LEVELS
	else:
		PartTuning.upgrade_in_shop(state, id)
	return true

## Save check: drive levels sit on whole ★ under v3.
static func valid(state: Dictionary) -> bool:
	if not state.has("parts_version"): return true
	if not (state.parts_version is int or state.parts_version is float) or int(state.parts_version) != VERSION: return false
	for id in state.get("engine", {}).get("levels", {}):
		var level := int(state.engine.levels[id])
		if level < 0 or level > drive_limit() or level % DRIVE_STAR_LEVELS != 0: return false
	return true
