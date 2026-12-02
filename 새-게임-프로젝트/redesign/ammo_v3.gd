extends RefCounted
## 탄환 v3 (2026-11-28 정식, docs/direction/ammo-v3-design.md). 사용자: "좋은 것 같아, 비교판 말고
## 이걸 정식으로 진행해 줘" — new hand-loading runs carry the eight v3 cards:
##   탄두 (fire): 관통 · 전격 · 소이 · 충격
##   장약 (do not fire; the next attack round carries them): 증폭 · 연타 · 감속 · 차단
## Every offer path (rewards, shop, workshop, opening package, epic kit, salvage) translates the old
## family of a round into its v3 card here, so the old 19 families never enter a v3 run. Runs
## without `ammo_v3` (older saves, the tag trial, the comparison's live mode) are untouched.
## No preload of content.gd: content.gd preloads this script; callers pass the ammo specs.
## New runs: 9 = every 계열 숙련 level also adds +1 per hit (MASTERY_DAMAGE_VERSION); 8 = the outfit sets the magazine for the whole run (no in-run magazine growth; the gate
## grows the volley); 7 = the gate offers at most six cards and a 탄창 확장 mod; 6 = the magazine grows a slot with the 3구역's third special; 5 = seven 조우 scenes; 4 = 희귀 카드 at boss and elite rewards (기폭 · 추격 · 연발 · 표식); 3 = no 탄약고 (its map rooms are 조우, 사용자 2026-11-28 "탄약고 없애고 조우로 바꿔서
## 진행해 줘"); 2 = 강약점 (탄두 heat +1, 관통·전격 weak points); 1 = the first v3 numbers.
## 10 = 파츠 등장 조율 (2026-12-01, 사용자 플레이 테스트: "파츠 획득이 좀 적어진 느낌이라 인게임에서 파츠
## 효과 부분의 그 연출의 맛이 뒤에 나와서 아쉽기는 해"): each region's normal fights offer one part beside
## their cards until one is taken (FIELD_PART_FLOOR), and buying a part in the shop no longer cancels it.
## 11 = 상점이 파츠를 맡는다 (2026-12-02, 사용자 "카드나 파츠 둘 중 하나를 선택하도록 상점의 빈도를 늘리면
## 되지 않을까?" → "1~3 진행해 줘"): elite and boss rewards keep 희귀 카드 vs 파츠; parts come from
## shops like Balatro's jokers. The 보급 단말기 opens from the 1구역 after every TERMINAL_WINS wins
## without a shop; map shops from the 2구역 show SHOP_PARTS parts; version 10's normal-fight part is gone.
## 12 = 파츠 값 75% (2026-12-02, 사용자 "진행해 줘" on the 크레딧·파츠 값 자료, part_timing 보고서 13절):
## shop and terminal parts cost PART_SALE_PCT of their stocked price (18/30 → 14/23 Cr). Credits are
## unchanged, so the rest of the shop (rounds, rerolls, the workshop) keeps its prices.
const VERSION := 12
const PART_SALE_VERSION := 12
const PART_SALE_PCT := 75
const PART_FLOW_VERSION := 10
const TERMINAL_VERSION := 11
const TERMINAL_WINS := 2
const SHOP_PARTS := 2
const TRADE_VERSION := 2
const NO_DEPOT_VERSION := 3
const RARE_VERSION := 4
## 5 = seven 조우 scenes (encounter_scenes.gd), dealt per region without repeats until all are used.
const ENCOUNTER_VERSION := 5
const ENCOUNTERS := ["salvage", "archive", "siphon", "lift", "repair", "memorial", "wreck"]
## 6 = 탄창 자동 성장 (2026-11-29, 사용자 "진행해 줘" on "기본은 자동, 확장은 선택"): from the region where a
## magazine takes a third special (special_hand.gd INSERT_REGION, read from hand_region like the
## inserts), the magazine has one more slot, so the basic rounds keep their room. 확장 탄창 and the
## core parts stay on top of it.
const MAGAZINE_VERSION := 6
const MAGAZINE_REGION := 2
const MAGAZINE_STEP := 1
## 7 = 관문 후보 정리 (2026-11-29, 사용자 "관문 후보 정리까지도 같이 진행해야 할 것 같아"): the gate shows
## at most GATE_CARDS cards — 총기 개조 탄창 확장 · 급탄 기구 side by side (길게 · 빠르게 쏘기), up to
## three 계열 숙련 cards (a family's A/B never split), 구동 강화, then the rest in turn. 탄창 확장
## (gate mod "magazine", +1 slot, twice at most) is new. gate_upgrades.gd curate.
const GATE_VERSION := 7
## 탄창 확장 also raises the heat limit by about one round's heat: measured 2026-11-29
## (tests/v3_magazine_heat_probe.gd), a 7 · 8 · 9-slot magazine all stopped at 5-6 rounds on heat.
const GATE_MAGAZINE_HEAT := 3
## 8 = 복장별 탄창 (2026-11-29, 사용자 "탄창의 크기는 복장에 따라 영구적인 크기를 갖는거지" → "좋아, 그렇게
## 진행해주고 복장별 적절한 탄창 크기 밸런스도 맞춰 줘"): the outfit fixes the magazine for the run, as a
## difference from the 7 slots every gun has; versions 6 and 7 growth (3구역 +1, gate 탄창 확장) stop.
## Parts that add or take slots stay as equipment trade-offs. Numbers: tests/v3_outfit_probe.gd.
const OUTFIT_VERSION := 8
## Each outfit: magazine slots beyond the gun's 7, and one counterweight or perk — heat limit, reload
## actions (a bigger magazine is slower to change), cards dealt per hand (a smaller one picks wider).
const OUTFIT_MAGAZINE := {"scout": -1, "work": 1, "heatworker": 0, "carrier": 2, "recovery": 1, "hoist": 3, "expedition": 2}
const OUTFIT_HEAT := {"heatworker": 4, "carrier": -2, "hoist": -2, "expedition": -2}
const OUTFIT_RELOAD := {"recovery": 1}
const OUTFIT_HAND := {"scout": 1, "recovery": 1, "expedition": 1}
const GATE_CARDS := 6
const GATE_MASTERY_CARDS := 3
## The encounters a former 탄약고 room becomes, picked by seed and room (encounter_scenes.gd).
const DEPOT_EVENTS := ["salvage", "archive", "siphon"]
const WARHEADS := ["pierce", "arc", "bore", "push"]
const CHARGES := ["charge", "twin", "brake", "jam", "v3_echo", "v3_mark"]
## 희귀 카드 (2026-11-28, design 희귀): only boss and elite rewards offer them, never the shop, a fight
## salvage or an encounter; they do not grow and have no 계열 숙련. 기폭·추격 are 탄두, 연발·표식 장약.
const RARE := ["v3_detonate", "v3_chase", "v3_echo", "v3_mark"]
## 표식 장약: every hit on the marked enemy this magazine deals this much more.
const MARK_BONUS := 2
## The cards a v3 offer can show, in the order the design lists them.
const POOL := ["pierce", "arc", "bore", "push", "charge", "twin", "brake", "jam"]
## The starting specials of every gun (8): 관통 2 · 전격 · 소이 · 증폭 2 · 연타 · 감속. The starters
## are the weaker opening copies of 관통·전격·소이 the live run already used.
const STARTER := ["pierce_p1", "pierce_p1", "arc_starter", "bore_starter", "charge", "charge", "twin", "brake"]
## 총기별 시작 구성 (2026-11-28, 디렉터 결정): the eight starters lean toward each gun, so a run opens
## with a different pair of 계열 숙련 at its first gate. 리벳 keeps the common set (관통 · 증폭).
##   래칫 (3 hits on one enemy): 연타 2 → 관통 · 연타
##   스파이크 (one round, effects ×2): 충격 2 · 증폭 2 → 충격 · 증폭
##   데드볼트 (a random attack round ×3): 관통 3 · 차단 → 관통 · 전격
const GUN_STARTERS := {
	"burst": ["pierce_p1", "pierce_p1", "arc_starter", "bore_starter", "charge", "twin", "twin", "brake"],
	"amplifier": ["pierce_p1", "arc_starter", "push", "push", "charge", "charge", "twin", "brake"],
	"deadbolt": ["pierce_p1", "pierce_p1", "pierce_p1", "arc_starter", "bore_starter", "charge", "jam", "brake"],
}
## Old family (source id) → its v3 card. 조준 and 냉각 left the set (사용자 2026-11-28): 조준 becomes
## a 관통 branch, cooling stays on the console, parts and branches.
const FAMILY := {
	"pierce": "pierce", "shatter": "pierce", "bypass": "pierce", "aim": "pierce",
	"arc": "arc", "sequence": "arc", "chase": "arc",
	"bore": "bore", "detonate": "bore", "spread": "bore",
	"push": "push",
	"charge": "charge", "charge_heat": "charge", "charge_hot": "charge", "prepare": "charge",
	"precise": "twin", "twin": "twin",
	"cool": "brake", "vent": "brake", "brake": "brake",
	"disrupt": "jam", "jam": "jam",
	"v3_detonate": "v3_detonate", "v3_chase": "v3_chase", "v3_echo": "v3_echo", "v3_mark": "v3_mark",
}
## Heat: 탄두 = the basic round of the same damage +1 (관통·전격·소이 3, 충격 2), 장약 1. Raised
## 2026-11-28 (사용자 "각 탄환의 강, 약점이 명확해야"): at 2 a 탄두 cost no more than 일반탄 and only
## added an effect. The slot a grown 탄두 extends into keeps the basic round's heat 1.
const WARHEAD_HEAT := {"pierce": 3, "arc": 3, "bore": 3, "push": 2, "v3_detonate": 3, "v3_chase": 3}
const WARHEAD_HEAT_V1 := {"pierce": 2, "arc": 2, "bore": 2, "push": 1}
const CHARGE_HEAT := 1
const EXTENSION_HEAT := 1
## 감속 장약: the enemy the next attack hits moves at half speed for this many enemy actions.
const SLOW_ACTIONS := 2
## 차단 장약: the special action (charge, prepare, support, salvo…) the next attack interrupts, in actions.
const JAM_ACTIONS := 2

## 장약 stage 2 (정련, 2026-11-28 공방): 감속·차단 last 3 actions; 연타 also gives the carried
## attack +1 per hit. Stage 1 (확장) is the next two attacks.
const REFINED_ACTIONS := 3
const TWIN_REFINED_BONUS := 1

## Weak points (2026-11-28): 관통 hits a target with no armor for 1 less (never below 1); 전격's
## direct hit is 1 lower (cards of 2+ damage) and it has no penetration — its damage is the jump.
const PIERCE_BARE_PENALTY := 1
const ARC_DIRECT_PENALTY := 1
## Every card's one-line strong / weak target, on its detail and loading tooltip.
const TRADE := {
	"pierce": ["장갑 적", "장갑 없는 적에게 피해 −1"],
	"arc": ["떼 · 줄지어 선 적", "직격 피해 −1 · 관통 없음 · 혼자인 적"],
	"bore": ["오래 버티는 적 · 장갑", "즉시 피해 1 · 빠른 적은 화상이 쌓이기 전에 도착"],
	"push": ["빨리 다가오는 적", "피해 1 · 밀면 뒤 적이 맨 앞 표적"],
	"charge": ["한 발로 끝낼 적", "쏘지 않음 · 다음 탄이 약하거나 표적이 쓰러지면 낭비"],
	"twin": ["화상·전이와 곱하기", "쏘지 않음 · 곱할 효과가 없으면 일반탄 1발보다 약함"],
	"brake": ["돌진하는 적", "피해 없음 · 다가오지 않는 적에겐 효과 없음"],
	"jam": ["충전·준비하는 적", "피해 없음 · 특수 행동이 없는 적에겐 효과 없음"],
	"v3_detonate": ["화상이 쌓인 단단한 적", "직접 피해 1 · 화상이 없으면 터뜨릴 것도 없음"],
	"v3_chase": ["줄지어 오는 떼를 연달아 정리", "앞 공격탄이 못 쓰러뜨리면 피해 2뿐"],
	"v3_echo": ["센 탄 한 발을 두 번", "쏘지 않음 · 다시 쏜 탄도 열이 듦"],
	"v3_mark": ["한 적에게 몰아 쏘기", "쏘지 않음 · 표적이 곧 쓰러지면 남는 것 없음"],
}

## Parts that only touch 연타탄 (gone in v3: 연타 is a 장약 now), and 화염 점화기 (it needs two fire
## families; v3 has only 소이): never offered in a v3 run.
const DEAD_PARTS := ["duplex", "resonator", "tally", "tag_fire_add"]
## Part wording in v3 runs (2026-11-28): the cards those lines named are gone or renamed. Applied to
## the part's upside and text as [from, to] pairs, so live numbers in the text stay.
const PART_WORDS := [
	["(관통·우회탄 등)", "(관통·소이)"],
	["불씨탄이 옮기는 한도 +1행동, ", ""],
	[" 불씨탄 이동 한도 +2행동.", ""],
	[" 불씨탄으로 옮기는 기간 한도 +1턴.", ""],
	[" 불씨탄으로 옮기는 기간 한도 +2턴.", ""],
	["차단탄 다음에 주력 탄을 쏘세요.", "감속을 실은 공격 다음에 주력 탄을 쏘세요."],
	["차단탄의 경직 +1행동(적마다 한 번).", "감속 장약의 감속 +1행동(적마다 한 번)."],
	["차단탄 경직 +1행동", "감속 +1행동"],
	["관통과 우회탄처럼 탄종이 달라도 적용됩니다.", "관통·전격·소이·충격 모두 적용됩니다."],
	[" 성장한 증폭·충격·추격·냉각·열방출이 확장 칸(앞 1발)에 주는 +2가 +4가 됩니다.", ""],
	["증폭 +3 · 이웃 위력 효과 +2 더", "증폭 +3"],
	["탄창 2칸을 차지하는 공격탄의 타격당 피해 +3, 관통 +2.", "성장한 탄두의 타격당 피해 +3, 관통 +2."],
	["2칸 공격탄 피해 +3 · 관통 +2", "성장한 탄두 피해 +3 · 관통 +2"],
]

## 과구경 총열 in v3: a grown 탄두 (it takes two slots) is the heavy attack.
static func grown_warhead(id: String, specs: Dictionary) -> bool:
	return family(id, specs) in WARHEADS and growth_level(id, specs) > 0

static func part_words(text: String) -> String:
	for pair in PART_WORDS: text = text.replace(str(pair[0]), str(pair[1]))
	return text
## The opening package: two of the chosen card and the card it works with best.
const PARTNER := {"pierce": "charge", "arc": "twin", "bore": "twin", "push": "brake",
	"charge": "pierce", "twin": "arc", "brake": "push", "jam": "pierce"}
## One line per card for offers (what problem it answers).
const NOTES := {
	"pierce": "장갑에 강함 · 장갑 없는 적엔 피해 −1",
	"arc": "떼에 강함 · 직격 −1, 관통 없음",
	"bore": "화상이 장갑을 무시 · 즉시 피해 낮음",
	"push": "밀어서 거리를 범 · 피해 낮음",
	"charge": "다음 공격탄 피해 증가 · 쏘지 않음",
	"twin": "다음 공격탄이 한 번 더 · 화상·전이와 곱해짐",
	"brake": "다가오는 적을 늦춤 · 피해 없음",
	"jam": "충전·준비를 막음 · 피해 없음",
	"v3_detonate": "희귀 · 화상을 두 배로 터뜨림",
	"v3_chase": "희귀 · 앞 탄이 처치하면 +4",
	"v3_echo": "희귀 · 다음 공격탄을 한 번 더 쏨",
	"v3_mark": "희귀 · 맞힌 적이 이번 탄창 동안 타격마다 +2",
}

static func enabled(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= 1

## 탄약고 rooms are 조우 (v3 version 3): in hand loading nothing runs out, so a depot was only a
## free card beside the fight salvage, the boss pick and the shop.
static func no_depot(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= NO_DEPOT_VERSION

## Slots the v3 magazine grew by itself (0 before the third special arrives or in older runs).
static func magazine_bonus(state: Dictionary) -> int:
	if int(state.get("ammo_v3", 0)) < MAGAZINE_VERSION or outfit_magazines(state): return 0
	return MAGAZINE_STEP if int(state.get("hand_region", 0)) >= MAGAZINE_REGION else 0

static func outfit_magazines(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= OUTFIT_VERSION

## The outfit's magazine slots beyond (or below) the gun's 7, and its heat limit bonus.
static func outfit_magazine(state: Dictionary) -> int:
	return int(OUTFIT_MAGAZINE.get(str(state.get("outfit", "work")), 0)) if outfit_magazines(state) else 0

static func outfit_heat(state: Dictionary) -> int:
	return int(OUTFIT_HEAT.get(str(state.get("outfit", "work")), 0)) if outfit_magazines(state) else 0

static func outfit_reload(state: Dictionary) -> int:
	return int(OUTFIT_RELOAD.get(str(state.get("outfit", "work")), 0)) if outfit_magazines(state) else 0

static func outfit_hand(state: Dictionary) -> int:
	return int(OUTFIT_HAND.get(str(state.get("outfit", "work")), 0)) if outfit_magazines(state) else 0

## "탄창 8칸 · 손패 +1장 · 교체 +1행동 · 열 한계 +4" for an outfit, from the gun's base slots.
static func outfit_line(outfit: String, base_slots: int) -> String:
	var parts: PackedStringArray = ["탄창 %d칸" % (base_slots + int(OUTFIT_MAGAZINE.get(outfit, 0)))]
	if int(OUTFIT_HAND.get(outfit, 0)) > 0: parts.append("손패 +%d장" % int(OUTFIT_HAND[outfit]))
	if int(OUTFIT_RELOAD.get(outfit, 0)) > 0: parts.append("교체 +%d행동" % int(OUTFIT_RELOAD[outfit]))
	if int(OUTFIT_HEAT.get(outfit, 0)) != 0: parts.append("열 한계 %+d" % int(OUTFIT_HEAT[outfit]))
	return " · ".join(parts)

static func tidy_gate(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= GATE_VERSION

## 일반 전투 파츠 (version 10): from this floor of a region a normal fight's reward shows a part beside
## the cards, until the region's first is taken. 1구역's first fight is the opening card, so it starts
## at the 2층; later regions at their first fight.
const FIELD_PART_FLOOR := {0: 2}

static func field_parts(state: Dictionary) -> bool:
	var version := int(state.get("ammo_v3", 0))
	return version >= PART_FLOW_VERSION and version < TERMINAL_VERSION

## 상점이 파츠를 맡는다 (version 11): the terminal counts wins in every region, including the 1구역.
static func shop_parts(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= TERMINAL_VERSION

static func part_sale(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= PART_SALE_VERSION

static func sale_price(price: int) -> int:
	return roundi(price * PART_SALE_PCT / 100.0)

## Wins without a shop that open the 보급 단말기 (`fallback` = run_economy.gd FIELD_SHOP_WINS before 11).
static func terminal_wins(state: Dictionary, fallback: int) -> int:
	return TERMINAL_WINS if shop_parts(state) else fallback

static func field_part_floor(region: int) -> int:
	return int(FIELD_PART_FLOOR.get(region, 1))

static func more_encounters(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= ENCOUNTER_VERSION

## The 조우 scene of the `index`-th event room of a region: the seven scenes in a seeded order, so a
## region repeats none until all seven were met.
static func encounter_kind(seed: int, region: int, index: int) -> String:
	var order: Array = ENCOUNTERS.duplicate()
	var random := RandomNumberGenerator.new()
	random.seed = seed * 31 + region * 7919 + 4421
	for i in range(order.size() - 1, 0, -1):
		var j := random.randi_range(0, i)
		var held = order[i]
		order[i] = order[j]
		order[j] = held
	return str(order[posmod(index, order.size())])

## 희귀 카드 at boss and elite rewards (v3 version 4).
static func rare_enabled(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= RARE_VERSION

static func is_rare(id: String, specs: Dictionary) -> bool:
	return family(id, specs) in RARE

## The rare card a boss / elite reward shows: the rares the pile holds fewest of, turned by `seed`.
static func rare_pick(deck: Array, specs: Dictionary, seed: int) -> String:
	var turn := posmod(seed, RARE.size())
	var order: Array = RARE.slice(turn) + RARE.slice(0, turn)
	var fewest := 1000000
	var pick := ""
	for card in order:
		if not specs.has(card): continue
		var held := deck.filter(func(id): return family(str(id), specs) == card).size()
		if held < fewest:
			fewest = held
			pick = card
	return pick

## The weak points and the raised 탄두 heat (v3 version 2).
static func traded(state: Dictionary) -> bool:
	return int(state.get("ammo_v3", 0)) >= TRADE_VERSION

static func source_of(id: String, specs: Dictionary) -> String:
	return str(specs[id].get("source", id)) if specs.has(id) else id

static func family(id: String, specs: Dictionary) -> String:
	return str(FAMILY.get(source_of(id, specs), ""))

static func is_charge(id: String, specs: Dictionary) -> bool:
	return family(id, specs) in CHARGES

## The v3 card an offered round becomes: same growth level when the card has one, else the base card.
## Basic rounds and ids outside every family stay as they are.
static func translate(id: String, specs: Dictionary) -> String:
	if not specs.has(id) or source_of(id, specs) == "basic": return id
	var card := family(id, specs)
	if card.is_empty(): return id
	# A v3 card already (the starters included): keep it.
	if source_of(id, specs) == card and (id == card or id.begins_with(card + "_")) and not specs[id].get("compressed", false): return id
	var level := int(specs[id].get("growth_level", 0))
	var grown := "%s_g%d" % [card, level]
	return grown if level > 0 and specs.has(grown) else card

## Translated offers without repeats; a list that loses cards to merging is filled from the pool
## (cards not already offered, in pool order turned by `seed`), so a choice keeps its size.
static func translate_offers(ids: Array, specs: Dictionary, seed: int = 0) -> Array:
	var result: Array = []
	for id in ids:
		var card := translate(str(id), specs)
		if not result.has(card): result.append(card)
	var fill: Array = POOL.duplicate()
	if not fill.is_empty():
		var turn := posmod(seed, fill.size())
		fill = fill.slice(turn) + fill.slice(0, turn)
	for card in fill:
		if result.size() >= ids.size(): break
		if not result.any(func(other): return family(str(other), specs) == card): result.append(card)
	return result

## Heat of a fired round in a v3 run; -1 leaves the round's own heat (basic rounds, other ids).
static func heat(id: String, specs: Dictionary, extension: bool, with_trade: bool = true) -> int:
	var card := family(id, specs)
	if card.is_empty() or source_of(id, specs) == "basic": return -1
	if extension and card in WARHEADS: return EXTENSION_HEAT
	var table: Dictionary = WARHEAD_HEAT if with_trade else WARHEAD_HEAT_V1
	if table.has(card): return int(table[card])
	return CHARGE_HEAT if card in CHARGES else -1

## "강함 장갑 적 · 약함 장갑 없는 적에게 피해 −1", or "" outside the v3 cards.
static func trade_line(id: String, specs: Dictionary) -> String:
	if source_of(id, specs) == "basic" or not TRADE.has(family(id, specs)): return ""
	var trade: Array = TRADE[family(id, specs)]
	return "강함 %s\n약함 %s" % [trade[0], trade[1]]

## 전격's lower direct hit (only cards of 2+ damage, so the starter keeps its 1).
static func direct_penalty(id: String, specs: Dictionary) -> int:
	return ARC_DIRECT_PENALTY if family(id, specs) == "arc" and int(specs[id].get("dmg", 0)) >= 2 else 0

static func growth_level(id: String, specs: Dictionary) -> int:
	return int(specs.get(id, {}).get("growth_level", 0))

## The actions a carried 감속 / 차단 lasts.
static func carry_actions(id: String, specs: Dictionary) -> int:
	if growth_level(id, specs) >= 2: return REFINED_ACTIONS
	return JAM_ACTIONS if family(id, specs) == "jam" else SLOW_ACTIONS

## The per-hit bonus a refined 연타 gives the attack it rides on.
static func twin_bonus(id: String, specs: Dictionary) -> int:
	return TWIN_REFINED_BONUS if family(id, specs) == "twin" and growth_level(id, specs) >= 2 else 0

## The growth row of a 장약 that grows by reach and, at stage 2, by strength.
static func charge_growth_text(id: String, specs: Dictionary) -> String:
	var level := growth_level(id, specs)
	var reach := "다음 %d발" % (2 if level > 0 else 1)
	if level < 2: return reach
	match family(id, specs):
		"twin": return reach + " · 타격당 +%d" % TWIN_REFINED_BONUS
		"brake", "jam": return reach + " · %d행동" % REFINED_ACTIONS
	return reach

static func no_penetration(id: String, specs: Dictionary) -> bool:
	return family(id, specs) == "arc"

## 관통 against a target with no armor.
static func bare_penalty(id: String, specs: Dictionary, armor: int) -> int:
	return PIERCE_BARE_PENALTY if family(id, specs) == "pierce" and armor <= 0 else 0

static func note(id: String, specs: Dictionary) -> String:
	return str(NOTES.get(family(id, specs), ""))

## The opening package of a v3 card: [card, card, partner].
static func package(id: String, specs: Dictionary) -> Array:
	var card := translate(id, specs)
	return [card, card, str(PARTNER.get(family(card, specs), "charge"))]

static func starters(gun: String) -> Array:
	return GUN_STARTERS.get(gun, STARTER)

## A new run's special pile: the gun's v3 starters replace every special the gun brought.
static func starting_deck(deck: Array, specs: Dictionary, gun: String = "") -> Array:
	var result: Array = deck.filter(func(id): return source_of(str(id), specs) == "basic")
	result.append_array(starters(gun))
	return result

## ── 계열 숙련 (관문, 2026-11-28; 사용자 "진행해 줘" after the place check) ──
## At a gate the two families the pile holds most of are offered. The first pick of a family sets its
## branch (A or B); picking it again raises that branch, up to MASTERY_LIMIT. Every card of the family
## (later ones too) gets it. Replaces the old 탄종 숙련 / 보조 숙련 gate options in v3 runs.
## state.v3_mastery = {family: {"branch": "a" | "b", "level": 1..3}}.
const MASTERY_LIMIT := 3
## 9 = 숙련 공통 피해 (2026-11-30, 관문 양쪽 비교 tests/v3_gun_build_probe.gd QA_SET=fair): at the same gate
## picks the gun side (급탄 · 저발열) won 16/20 in the 3구역 and the best 숙련 10~12, because a branch only
## touches the 2~3 specials of a magazine. Each mastery level now also adds +1 per hit to the family's
## 탄두 and to the attack its 장약 ride on (증폭 counts when the boost lands), on top of the branch.
const MASTERY_DAMAGE_VERSION := 9
const MASTERY_DAMAGE_STEP := 2
const MASTERY_FAMILIES := 2
const MASTERY := {
	"pierce": {"a": ["꿰뚫기", "맞힌 적 뒤 1명에게도 피해 (−2 / −1 / 그대로)"], "b": ["파괴", "장갑 있는 적에게 타격당 +2 / +3 / +4"]},
	"arc": {"a": ["연쇄", "전이 대상 +1 / +2 / +3"], "b": ["과전류", "전이 피해 +2 / +4 / +6"]},
	"bore": {"a": ["지속", "화상 +1 / +2 / +3행동 (상한도 함께)"], "b": ["맹렬", "화상 피해 +1 / +2 / +3"]},
	"push": {"a": ["밀어내기", "밀기 +1 / +2 / +3m (탄창 한도도 함께)"], "b": ["경직", "밀린 적 2 / 3 / 4행동 감속"]},
	"charge": {"a": ["증강", "증폭 피해 +2 / +4 / +6"], "b": ["집중", "증폭이 실린 공격 ×1.25 / ×1.5 / ×1.75"]},
	"twin": {"a": ["연사", "연타 1장당 1타 더 · 2·3단계는 실린 탄 타격당 +1 / +2"], "b": ["파쇄", "실린 탄이 타격마다 차폐 1 / 2 / 3칸 더 제거"]},
	"brake": {"a": ["깊게", "감속 +1 / +2 / +3행동"], "b": ["넓게", "뒤 적 1 / 2 / 3명도 감속"]},
	"jam": {"a": ["길게", "차단 +1 / +2 / +3행동"], "b": ["약점", "차단된 적에게 피해 +2 / +3 / +4"]},
}

static func mastery_entry(state: Dictionary, card: String) -> Dictionary:
	var all = state.get("v3_mastery", {})
	return all.get(card, {}) if all is Dictionary and all.get(card, {}) is Dictionary else {}

## The level of `card`'s `branch` (0 when the family took the other branch or none).
static func mastery_level(state: Dictionary, card: String, branch: String) -> int:
	if not enabled(state): return 0
	var entry := mastery_entry(state, card)
	return int(entry.get("level", 0)) if str(entry.get("branch", "")) == branch else 0

## The families a gate offers: most held first (pool order on ties), not yet at the limit.
## The level a family holds in either branch (0 without mastery or before version 9).
static func mastery_total(state: Dictionary, card: String) -> int:
	if int(state.get("ammo_v3", 0)) < MASTERY_DAMAGE_VERSION: return 0
	return MASTERY_DAMAGE_STEP * int(mastery_entry(state, card).get("level", 0))

static func mastery_families(state: Dictionary, specs: Dictionary) -> Array:
	var counts := {}
	for id in state.get("deck", []):
		var card := family(str(id), specs)
		if not card.is_empty(): counts[card] = int(counts.get(card, 0)) + 1
	var cards: Array = POOL.filter(func(card): return counts.has(card) and int(mastery_entry(state, card).get("level", 0)) < MASTERY_LIMIT)
	cards.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]) or (int(counts[a]) == int(counts[b]) and POOL.find(a) < POOL.find(b)))
	return cards.slice(0, MASTERY_FAMILIES)

## Gate option ids: "v3m_<card>_a" / "v3m_<card>_b" for a family without a branch, "v3m_<card>" after.
static func mastery_options(state: Dictionary, specs: Dictionary) -> Array:
	var result: Array = []
	if not enabled(state): return result
	for card in mastery_families(state, specs):
		var branch := str(mastery_entry(state, card).get("branch", ""))
		if branch.is_empty(): result.append_array(["v3m_%s_a" % card, "v3m_%s_b" % card])
		else: result.append("v3m_" + card)
	return result

static func is_mastery_option(id: String) -> bool:
	return id.begins_with("v3m_")

## [card, branch] of an option id (branch from the id, or the family's own after its first pick).
static func parse_option(state: Dictionary, id: String) -> Array:
	var parts := id.trim_prefix("v3m_").split("_")
	var card := str(parts[0])
	var branch := str(parts[1]) if parts.size() > 1 else str(mastery_entry(state, card).get("branch", ""))
	return [card, branch]

static func add_mastery(state: Dictionary, id: String, specs: Dictionary) -> bool:
	if not mastery_options(state, specs).has(id): return false
	var parsed := parse_option(state, id)
	if not MASTERY.has(parsed[0]) or not str(parsed[1]) in ["a", "b"]: return false
	if not state.get("v3_mastery", null) is Dictionary: state.v3_mastery = {}
	var entry := mastery_entry(state, parsed[0])
	state.v3_mastery[parsed[0]] = {"branch": parsed[1], "level": mini(MASTERY_LIMIT, int(entry.get("level", 0)) + 1)}
	return true

## "관통 · 파괴" for an option.
static func mastery_name(state: Dictionary, id: String, specs: Dictionary) -> String:
	var parsed := parse_option(state, id)
	var card_name := str(specs.get(parsed[0], {}).get("name", parsed[0]))
	return "%s · %s" % [card_name, str(MASTERY.get(parsed[0], {}).get(parsed[1], ["숙련"])[0])]

static func mastery_line(state: Dictionary, id: String) -> String:
	var parsed := parse_option(state, id)
	return str(MASTERY.get(parsed[0], {}).get(parsed[1], ["", ""])[1])

static func mastery_now(state: Dictionary, id: String) -> int:
	var parsed := parse_option(state, id)
	return mastery_level(state, parsed[0], parsed[1])

## One line per owned mastery: "관통 파괴 Lv2 · 연타 연사 Lv1".
static func mastery_summary(state: Dictionary, specs: Dictionary) -> String:
	var lines: PackedStringArray = []
	for card in POOL:
		var entry := mastery_entry(state, card)
		if int(entry.get("level", 0)) <= 0: continue
		lines.append("%s %s Lv%d" % [str(specs.get(card, {}).get("name", card)), str(MASTERY[card][str(entry.branch)][0]), int(entry.level)])
	return " · ".join(lines)
