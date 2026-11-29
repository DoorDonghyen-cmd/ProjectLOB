extends RefCounted
## 특수탄 손패 장전 (docs/direction/special-hand-loading.md, 사용자 확정 2026-11-27, 1단계).
## New runs only (`special_hand_version`): the bag splits into basic rounds, which the magazine loads
## by itself, and a special pile of the run's other rounds. On each fresh magazine (fight start, swap,
## forced swap) HAND_SIZE specials come to hand; up to HAND_INSERTS go into empty slots the player
## picks; 완료 puts them in and the basic rounds fill the other slots. Unpicked, fired and swapped-out
## specials return to the special pile, reshuffled when it runs out. Nothing in the fight changes
## before 완료. Rounds keep their own rules; this file only decides which round sits where.
## Static over the combat state so every model copy (forecasts too) behaves the same.
const Content = preload("res://redesign/content.gd")
const MagazineBuild = preload("res://redesign/magazine_build.gd")
const WeaponRoles = preload("res://redesign/weapon_role_trial.gd")
## 2 = 손패 빌드 v2 (docs/direction/hand-build-v2.md, 2026-11-27, 사용자: "기존 파츠 및 탄환 효과들을
## 전면 재수정 가능하게 할테니 우리 게임 구조에 가장 적합하게 작업해 줘"): every special has a
## neighbour effect, the cards placed and seen grow by region and parts, auto placement reads the
## equipped parts (hand_build.gd holds the redesigned parts). Runs saved at 1 keep the first rules.
const VERSION := 2
const FIRST_VERSION := 1
const HAND_SIZE := 3
const HAND_INSERTS := 2
## 탄띠 (2026-11-28, 사용자: "작게 유지가 나을가, 모으게 둬야 할까?" → 추천 "작게, 늘어나는 한도" → "좋아 진행해
## 줘"; docs/history/research/deckbuilder-references-2026-11-28.md): in v2 the special pile is small so
## each card comes to hand often (a hand of 3 from 20 cards saw a given card about once a fight).
## 8 in the 1구역, +2 per region, 12 at most; when full, a new special replaces one.
const PILE_START := 8
const PILE_STEP := 2
const PILE_MAX := 12

static func pile_capacity(region: int) -> int:
	return mini(PILE_MAX, PILE_START + PILE_STEP * maxi(0, region))

## v2: the most specials one magazine takes, and the most extra cards a 예약탄 adds to the next hand.
const MAX_INSERTS := 4
const INSERT_REGION := 2
const MAX_HAND_BONUS := 2
## Marks the second slot of a two-slot round in the loading plan.
const SPAN := "+"

## 이웃 효과 (2단계 가벼운 적용, 2026-11-27): five early sources change the basic round before (-1)
## or after (+1) them in firing order when the magazine is loaded. `source` makes it that attribute's
## real round (keeping its power tier where the attribute has tiers); `power` gives it its real +2
## growth copy. A neighbour that is a card, or already changed, stays as it is. Changed rounds turn
## back into their basic round when they leave the magazine (hand_changed). Other sources: none yet.
const NEIGHBORS := {
	"bore": [{"side": 1, "source": "bore"}],
	"pierce": [{"side": -1, "source": "pierce"}, {"side": 1, "source": "pierce"}],
	"arc": [{"side": 1, "source": "arc"}],
	"precise": [{"side": 1, "power": 2}],
	"charge": [{"side": -1, "power": 2}],
}
## v2: every special card, one rule (2026-11-27, 사용자 선택 "한 줄 규칙으로 통일"): rounds that change a
## round change the one after them (소이·철갑·전격·연타·파쇄 → 철갑·차단 → 전격·우회); rounds that give
## +2 raise the one before them (증폭·잔열 증폭·충격·추격·냉각·열방출); the three that need the round
## before set up change that one (기폭·불씨 ← 소이, 연계 ← 전격). No both-sides exceptions: reach grows
## only by 확산 장전기. 배율탄 and 예약탄 have none (배율 ×2 is already the largest single effect;
## 예약탄 grows the next hand instead). v1 runs keep NEIGHBORS (철갑 앞뒤).
const NEIGHBORS_V2 := {
	"bore": [{"side": 1, "source": "bore"}],
	"pierce": [{"side": 1, "source": "pierce"}],
	"arc": [{"side": 1, "source": "arc"}],
	"precise": [{"side": 1, "source": "precise"}],
	"charge": [{"side": -1, "power": 2}],
	"charge_heat": [{"side": -1, "power": 2}],
	"push": [{"side": -1, "power": 2}],
	"chase": [{"side": -1, "power": 2}],
	"vent": [{"side": -1, "power": 2}],
	"cool": [{"side": -1, "power": 2}],
	"shatter": [{"side": 1, "source": "pierce"}],
	"disrupt": [{"side": 1, "source": "arc"}],
	"bypass": [{"side": 1, "source": "bypass"}],
	"sequence": [{"side": -1, "source": "arc"}],
	"detonate": [{"side": -1, "source": "bore"}],
	"spread": [{"side": -1, "source": "bore"}],
}
## The changed round as the card reads it (탄두 short names since 2026-11-28).
const SOURCE_NAMES := {"bore": "소이", "pierce": "관통", "arc": "전격", "precise": "연타탄", "bypass": "우회탄"}

static func v2(s: Dictionary) -> bool:
	return int(s.get("special_hand_version", 0)) >= 2

## 탄환 v3 (docs/direction/ammo-v3-design.md, 비교판 전용 `ammo_v3`): only 탄두 extend — grown, the
## round after them becomes the same 탄두. 장약 grow by lasting two attacks instead (model.gd fire).
const NEIGHBORS_V3 := {
	"pierce": [{"side": 1, "source": "pierce"}],
	"arc": [{"side": 1, "source": "arc"}],
	"bore": [{"side": 1, "source": "bore"}],
	"push": [{"side": 1, "source": "push"}],
}

static func v3(s: Dictionary) -> bool:
	return int(s.get("ammo_v3", 0)) >= 1

static func neighbor_table(s: Dictionary) -> Dictionary:
	return NEIGHBORS_V3 if v3(s) else NEIGHBORS_V2

## Measurement only (tests/hand_balance_probe.gd): replace some v2 neighbour effects by source.
static var neighbor_override := {}

## 확장 = 성장 (2026-11-28, 사용자: "옆 칸까지 추가 효과를 주는 건 탄환 성장으로 빼면 좋을 것 같아 /
## 성장 시키면 장착 시 2칸 차지 뭐 이런거지"): in v2 the neighbour effect is what growth gives. A base
## special takes one slot and has no effect on its neighbours; grown (성장 1+) it extends — loaded, it
## takes its own slot and the slot its effect reaches (one more with 확산 장전기), which must be empty.
static func grown(card: String) -> bool:
	return Content.AMMO.has(card) and Content.Growth.level(card, Content.AMMO) >= 1

static func neighbor_effects(card: String, s: Dictionary = {}) -> Array:
	if not Content.AMMO.has(card): return []
	var source := Content.source_id(card)
	if not v2(s): return NEIGHBORS.get(source, [])
	if not grown(card): return []
	if neighbor_override.has(source): return neighbor_override[source]
	return neighbor_table(s).get(source, [])

## The effects a card gets when it grows (v2), for the hand card's growth hint.
static func growth_effects(card: String, s: Dictionary = {}) -> Array:
	if not v2(s) or not Content.AMMO.has(card): return []
	return neighbor_table(s).get(Content.source_id(card), [])

## v2: the slots a card placed at `slot` takes for its extension, in firing order; [] when it does
## not extend. May fall outside the magazine (block_reason refuses that).
static func extension_slots(s: Dictionary, card: String, slot: int) -> Array:
	var result: Array = []
	if not v2(s): return result
	var last := slot + (1 if Content.slot_cost(card) == 2 else 0)
	for effect in neighbor_effects(card, s):
		for step in range(reach(s)):
			result.append((slot - 1 - step) if int(effect.side) < 0 else (last + 1 + step))
	result.sort()
	return result

## The slot of the placed card whose extension covers `slot`, or -1.
static func extension_owner(s: Dictionary, slot: int) -> int:
	if not v2(s): return -1
	var plan := slots(s)
	for i in range(plan.size()):
		var c := str(plan[i])
		if c.is_empty() or c == SPAN: continue
		if extension_slots(s, c, i).has(slot): return i
	return -1

## Slots a card takes in all: its own (two for a 2-slot round) and its extension.
static func footprint(s: Dictionary, card: String) -> int:
	return Content.slot_cost(card) + (reach(s) * neighbor_effects(card, s).size() if v2(s) else 0)

## v2 parts (hand_build.gd): 확산 장전기 reaches one round further, 증폭 시퀀서 adds +2 to power effects.
static func reach(s: Dictionary) -> int:
	return 2 if v2(s) and Content.equipped_parts(s).has("compression_sink") else 1

static func power_bonus(s: Dictionary) -> int:
	return 2 if v2(s) and Content.equipped_parts(s).has("sequencer") else 0

## One line for the hand card: "뒤 1발도 소이로" / "앞뒤 1발도 관통으로" / "앞 1발 위력 +2".
static func neighbor_line(card: String, s: Dictionary = {}) -> String:
	return effects_line(neighbor_effects(card, s), s)

## The growth hint of a base special in v2: "성장하면 2칸 · 뒤 1발도 관통으로", or "".
static func growth_line(card: String, s: Dictionary = {}) -> String:
	if not v2(s) or grown(card): return ""
	var effects := growth_effects(card, s)
	if effects.is_empty(): return ""
	return "성장하면 %d칸 · %s" % [Content.slot_cost(card) + reach(s), effects_line(effects, s)]

static func effects_line(effects: Array, s: Dictionary) -> String:
	if effects.is_empty(): return ""
	var sides: Array = effects.map(func(e): return int(e.side))
	var where := "앞뒤" if sides.has(-1) and sides.has(1) else ("앞" if sides.has(-1) else "뒤")
	var count := "%d발" % reach(s)
	var e: Dictionary = effects[0]
	if e.has("source"): return "%s %s도 %s" % [where, count, Content.josa(str(SOURCE_NAMES.get(str(e.source), str(e.source))), "로", "으로")]
	return "%s %s 위력 +%d" % [where, count, int(e.power) + power_bonus(s)]

## v2: specials one magazine takes — 2, +1 from the 3구역 (region index INSERT_REGION), +1 for
## 보조 장전대 (hand_build.gd). v1 keeps 2. Measured 2026-11-27 (hand_balance_probe): +1 at the 2구역
## and +1 more at the 4구역 filled 6.6 of 7 slots with specials — no basic rounds left for the
## neighbour effects to change, so the growth is one step, later.
static func inserts(s: Dictionary) -> int:
	if not v2(s): return HAND_INSERTS
	var region := int(s.get("hand_region", 0))
	var count := HAND_INSERTS + (1 if region >= INSERT_REGION else 0)
	if Content.equipped_parts(s).has("supply"): count += 1
	return mini(MAX_INSERTS, count)

## v2: cards dealt — one more than the cards placed, +1 for 예약 급탄기, + what 예약탄 earned.
static func hand_size(s: Dictionary) -> int:
	if not v2(s): return HAND_SIZE
	var size := inserts(s) + 1 + int(s.get("hand_bonus", 0))
	if Content.equipped_parts(s).has("indexer"): size += 1
	# 탄환 v3 복장별 탄창 (ammo_v3.gd OUTFIT_HAND): a smaller magazine picks from a wider hand.
	size += Content.AmmoV3.outfit_hand(s)
	return size

## The round a basic round becomes under one effect, or "" when there is none.
static func changed_id(basic: String, effect: Dictionary) -> String:
	if effect.has("source"):
		var tiered := str(effect.source) + basic.trim_prefix("basic")
		if Content.AMMO.has(tiered): return tiered
		return str(effect.source) if Content.AMMO.has(str(effect.source)) else ""
	var grown := "%s_g%d" % [basic, clampi(int(effect.power) / 2, 1, 2)]
	return grown if Content.AMMO.has(grown) else ""

static func _effect_label(effect: Dictionary) -> String:
	return str(SOURCE_NAMES.get(str(effect.source), effect.source)) if effect.has("source") else "+%d" % int(effect.power)

static func enabled(s: Dictionary) -> bool:
	return int(s.get("special_hand_version", 0)) >= FIRST_VERSION

## A round the magazine loads by itself: an ordinary one-slot basic round (its growth copies too).
static func is_basic(id: String) -> bool:
	return id.begins_with("basic") and Content.slot_cost(id) == 1 and not Content.is_temporary(id) and not id.contains("_f")

## Fight start: take the specials out of the bag's piles into the special pile (shuffled with the
## fight's own seed, never the combat RNG) and refill the opening magazine with basic rounds.
static func begin(s: Dictionary) -> void:
	if not enabled(s): return
	var pile: Array = []
	for zone in ["hand", "draw", "held_front", "prepared"]:
		var cards = s.get(zone, null)
		if not cards is Array: continue
		for i in range((cards as Array).size() - 1, -1, -1):
			if not is_basic(str(cards[i])): pile.append(cards[i]); (cards as Array).remove_at(i)
	# The opening magazine: each special swaps for the bag's next basic round (the magazine stays full).
	s.special_discard = []
	_refill_magazine(s)
	pile.append_array(s.special_discard)
	pile.sort()
	_shuffle(pile, _seed(s, "pile"))
	s.special_draw = pile
	s.special_discard = []
	s.special_hand = []
	s.load_slots = []
	s.hand_dealt_for = -1
	s.hand_offered_for = -1
	s.hand_log = s.get("hand_log", [])
	s.hand_changed = []

## Outside combat the deck owns every round again: the loading zones are emptied (kept as keys).
static func clear_zones(s: Dictionary) -> void:
	if not enabled(s): return
	for zone in ["special_draw", "special_discard", "special_hand", "load_slots", "hand_changed"]: s[zone] = []

static func _seed(s: Dictionary, what: String) -> int:
	return hash("%s:%s:%d:%d:%d" % [what, str(s.get("seed", "")), int(s.get("floor", 0)), int(s.get("encounter_total", 0)), int(s.get("reloads", 0))])

static func _shuffle(cards: Array, seed_value: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	for i in range(cards.size() - 1, 0, -1):
		var j := random.randi_range(0, i)
		var t = cards[i]; cards[i] = cards[j]; cards[j] = t

## Specials in the magazine go to the special pile; their slots take the next basic rounds of the bag.
static func _refill_magazine(s: Dictionary) -> void:
	var pile: Array = s.get("special_discard", [])
	var magazine: Array = []
	for id in s.magazine:
		if is_basic(str(id)): magazine.append(id); continue
		pile.append(id)
		var at := -1
		for j in range(s.draw.size()):
			if is_basic(str(s.draw[j])): at = j; break
		if at >= 0: magazine.append(s.draw.pop_at(at))
	s.magazine = magazine
	s.special_discard = pile
	_reloaded(s)

## The magazine changed after its load: the load records (magazine-condition parts, the deadbolt's
## marked round) read the magazine as it now is.
static func _reloaded(s: Dictionary) -> void:
	MagazineBuild.on_load(s)
	WeaponRoles.on_load(s, Content.is_attack)

static func has_cards(s: Dictionary) -> bool:
	for zone in ["special_draw", "special_discard", "special_hand"]:
		if not s.get(zone, []).is_empty(): return true
	return s.get("load_slots", []).any(func(c): return not str(c).is_empty())

## A fresh magazine waits for its loading (once per magazine; skipped when the run holds no specials).
## Once dealt it stays open until 완료, even when every card has gone from the hand into the slots.
static func pending(s: Dictionary) -> bool:
	if not enabled(s) or str(s.get("phase", "")) != "ready" or int(s.get("hand_offered_for", -1)) == int(s.get("reloads", 0)): return false
	return has_cards(s) or int(s.get("hand_dealt_for", -1)) == int(s.get("reloads", 0))

## Deal this magazine's hand and open its empty slots (`capacity` slots of the gun's magazine).
static func deal(s: Dictionary, capacity: int) -> Array:
	if int(s.get("hand_dealt_for", -1)) == int(s.reloads): return s.get("special_hand", [])
	var draw: Array = s.get("special_draw", [])
	var discard: Array = s.get("special_discard", [])
	var hand: Array = []
	var size := hand_size(s)
	s.hand_bonus = 0
	while hand.size() < size:
		if draw.is_empty():
			if discard.is_empty(): break
			draw = discard.duplicate(); discard = []
			_shuffle(draw, _seed(s, "reshuffle"))
		hand.append(draw.pop_front())
	s.special_draw = draw; s.special_discard = discard; s.special_hand = hand
	var slots: Array = []
	slots.resize(maxi(capacity, s.magazine.size()))
	slots.fill("")
	s.load_slots = slots
	s.hand_dealt_for = int(s.reloads)
	return hand

static func slots(s: Dictionary) -> Array:
	return s.get("load_slots", [])

static func placed_count(s: Dictionary) -> int:
	return slots(s).filter(func(c): return not str(c).is_empty() and str(c) != SPAN).size()

static func inserts_left(s: Dictionary) -> int:
	return inserts(s) - placed_count(s)

## Why a card cannot go into a slot, or "" when it can (empty slot(s), slot anchors, the limit).
static func block_reason(s: Dictionary, card: String, slot: int) -> String:
	var plan := slots(s)
	if inserts_left(s) <= 0: return "특수탄은 탄창당 %d발까지" % inserts(s)
	if slot < 0 or slot >= plan.size() or not str(plan[slot]).is_empty() or extension_owner(s, slot) >= 0: return "빈 칸이 아닙니다"
	var span := Content.slot_cost(card)
	if span == 2 and (slot + 1 >= plan.size() or not str(plan[slot + 1]).is_empty() or extension_owner(s, slot + 1) >= 0): return "두 칸이 필요합니다"
	# A grown special's extension needs its slots inside the magazine and empty.
	for j in extension_slots(s, card, slot):
		if j < 0 or j >= plan.size(): return "확장할 옆 칸이 없습니다"
		if not str(plan[j]).is_empty() or extension_owner(s, j) >= 0: return "확장할 옆 칸이 비어 있어야 합니다"
	match Content.anchor(card):
		"first": if slot != 0: return "첫 칸에만 넣을 수 있습니다"
		"last": if slot + span != plan.size(): return "마지막 칸에만 넣을 수 있습니다"
	return ""

static func place(s: Dictionary, hand_index: int, slot: int) -> bool:
	if not pending(s): return false
	var hand: Array = s.get("special_hand", [])
	if hand_index < 0 or hand_index >= hand.size(): return false
	var card := str(hand[hand_index])
	if not block_reason(s, card, slot).is_empty(): return false
	var plan := slots(s)
	hand.remove_at(hand_index)
	plan[slot] = card
	if Content.slot_cost(card) == 2: plan[slot + 1] = SPAN
	s.special_hand = hand; s.load_slots = plan
	return true

static func unplace(s: Dictionary, slot: int) -> bool:
	var plan := slots(s)
	if not pending(s) or slot < 0 or slot >= plan.size(): return false
	# A click on an extension slot takes back the card it belongs to.
	if str(plan[slot]).is_empty() and extension_owner(s, slot) >= 0: slot = extension_owner(s, slot)
	if str(plan[slot]) == SPAN: slot -= 1
	if slot < 0 or str(plan[slot]).is_empty(): return false
	var card := str(plan[slot])
	plan[slot] = ""
	if slot + 1 < plan.size() and str(plan[slot + 1]) == SPAN: plan[slot + 1] = ""
	var hand: Array = s.get("special_hand", [])
	hand.append(card)
	s.special_hand = hand; s.load_slots = plan
	return true

## The first slot a card can go into, or -1.
static func first_slot_for(s: Dictionary, card: String) -> int:
	for i in range(slots(s).size()):
		if block_reason(s, card, i).is_empty(): return i
	return -1

## 자동 배치: hand cards, in order, into the first slot each fits (still a plan).
static func auto_place(s: Dictionary) -> void:
	if v2(s):
		_auto_place_v2(s)
		return
	var i := 0
	while pending(s) and inserts_left(s) > 0 and i < s.get("special_hand", []).size():
		var slot := first_slot_for(s, str(s.special_hand[i]))
		if slot >= 0 and place(s, i, slot): continue
		i += 1

## v2 자동 배치: a good default that reads the equipped parts, not the best plan (the player still
## finds the better one). The strongest attack card goes to the slot a position part pays
## (제3 격발기 3번 칸, 선두 격발기 첫 칸, 후미 점화기·후미 지지대 마지막 칸) with a boost round just
## before it; other cards go where their neighbour effects land on basic rounds.
static func _auto_place_v2(s: Dictionary) -> void:
	if not pending(s): return
	var parts := Content.equipped_parts(s)
	var hand: Array = s.get("special_hand", []).duplicate()
	var attacks: Array = hand.filter(func(c): return Content.is_attack(str(c)))
	attacks.sort_custom(func(a, b): return _value(s, str(a)) > _value(s, str(b)))
	var boosters: Array = hand.filter(func(c): return _booster(str(c)))
	var others: Array = hand.filter(func(c): return not Content.is_attack(str(c)) and not _booster(str(c)))
	var size := slots(s).size()
	var key := -1
	if parts.has("third_striker"): key = 2
	elif parts.has("opening"): key = 0
	elif parts.has("afterburner") or parts.has("magazine_tail"): key = size - 1
	if key >= 0 and key < size and not attacks.is_empty():
		var main := str(attacks[0])
		var with_boost := not boosters.is_empty() and key > 0 and inserts_left(s) >= 2
		if _try_place(s, main, key):
			attacks.remove_at(0)
			if with_boost and _try_place(s, str(boosters[0]), key - 1): boosters.remove_at(0)
	for card in attacks + boosters + others:
		if inserts_left(s) <= 0: break
		var slot := _spaced_slot(s, str(card))
		if slot >= 0: _try_place(s, str(card), slot)

static func _value(s: Dictionary, id: String) -> int:
	return Content.damage(id, s) * maxi(1, Content.hit_count(id, s)) if Content.is_attack(id) else 0

## 탄환 v3 장약 effects: they do not fire; the next attack round carries them.
const CARRIED := ["boost", "twin", "aim", "brake", "jam"]

static func _booster(id: String) -> bool:
	# 탄환 v3 장약 (연타·조준) ride on the next attack like 증폭: place them just before one.
	return Content.AMMO.has(id) and str(Content.AMMO[id].get("effect", "")) in CARRIED

static func _try_place(s: Dictionary, card: String, slot: int) -> bool:
	var at: int = s.get("special_hand", []).find(card)
	return at >= 0 and place(s, at, slot)

## The open slot where the card's neighbour effects land on the most basic rounds; a boost round
## prefers the slot right before a placed attack card. Ties go to the earlier slot.
static func _spaced_slot(s: Dictionary, card: String) -> int:
	var plan := slots(s)
	var best := -1
	var best_score := -1
	for i in range(plan.size()):
		if not block_reason(s, card, i).is_empty(): continue
		var score := 0
		var last := i + (1 if Content.slot_cost(card) == 2 else 0)
		for effect in neighbor_effects(card, s):
			var j: int = (i - 1) if int(effect.side) < 0 else (last + 1)
			if j >= 0 and j < plan.size() and str(plan[j]).is_empty(): score += 2
		if _booster(card) and i + 1 < plan.size() and Content.AMMO.has(str(plan[i + 1])) and Content.is_attack(str(plan[i + 1])): score += 3
		# Keep a basic round between cards so both keep their neighbours.
		if i > 0 and not str(plan[i - 1]).is_empty(): score -= 1
		if last + 1 < plan.size() and not str(plan[last + 1]).is_empty(): score -= 1
		if score > best_score:
			best = i
			best_score = score
	return best

## The magazine after 완료, slot by slot: [{round, card}] — planned cards, then the loaded basic
## rounds in their order filling the other slots (a slot stays empty when the bag has no more).
static func preview(s: Dictionary) -> Array:
	var plan := slots(s)
	var basics: Array = s.magazine.duplicate()
	var result: Array = []
	for i in range(plan.size()):
		var c := str(plan[i])
		if c == SPAN: result.append({"round": "", "card": SPAN, "changed": "", "original": ""}); continue
		if not c.is_empty(): result.append({"round": c, "card": c, "changed": "", "original": ""}); continue
		result.append({"round": str(basics.pop_front()) if not basics.is_empty() else "", "card": "", "changed": "", "original": ""})
	# Neighbour effects: the round before/after a card, counting a two-slot card's span as itself.
	for i in range(result.size()):
		var card := str(result[i].card)
		if card.is_empty() or card == SPAN: continue
		var last := i + (1 if Content.slot_cost(card) == 2 else 0)
		for base_effect in neighbor_effects(card, s):
			var effect: Dictionary = base_effect.duplicate()
			if effect.has("power"): effect.power = int(effect.power) + power_bonus(s)
			# v2 확산 장전기: the effect walks one more round the same way, stopping at a card.
			for step in range(reach(s)):
				var j: int = (i - 1 - step) if int(effect.side) < 0 else (last + 1 + step)
				if j < 0 or j >= result.size(): break
				var entry: Dictionary = result[j]
				if not str(entry.card).is_empty(): break
				if not str(entry.changed).is_empty() or str(entry.round).is_empty() or not is_basic(str(entry.round)): continue
				var into := changed_id(str(entry.round), effect)
				if into.is_empty(): continue
				entry.original = entry.round
				entry.round = into
				entry.changed = _effect_label(effect)
	return result

## 완료: the magazine becomes the plan filled with basic rounds; basic rounds it no longer needs go
## back to the top of the bag. Unplaced hand cards go to the special discard.
static func complete(s: Dictionary) -> bool:
	if not pending(s): return false
	var magazine: Array = []
	var log: Array = s.get("hand_log", [])
	var changed: Array = s.get("hand_changed", [])
	var used := 0
	var result := preview(s)
	for i in range(result.size()):
		var entry: Dictionary = result[i]
		var c := str(entry.card)
		if c == SPAN or str(entry.round).is_empty(): continue
		magazine.append(str(entry.round))
		if not c.is_empty():
			log.append("%s→%d" % [str(Content.AMMO[c].name), i + 1])
		else:
			used += 1
			if not str(entry.changed).is_empty(): changed.append({"id": str(entry.round), "original": str(entry.original)})
	# Basic rounds the plan did not need go back to the top of the bag, in their order.
	var spare: Array = s.magazine.slice(used)
	for i in range(spare.size() - 1, -1, -1): s.draw.push_front(spare[i])
	s.hand_changed = changed
	s.changed_mark = int(s.reloads)
	s.magazine = magazine
	s.hand_log = log
	_reloaded(s)
	var placed := placed_count(s)
	s.load_slots = []
	finish(s)
	s.message = "장전 완료 · 특수탄 %d발" % placed
	return true

## Close this magazine's loading: unplaced and unpicked cards go to the special discard.
static func finish(s: Dictionary) -> void:
	var discard: Array = s.get("special_discard", [])
	discard.append_array(s.get("special_hand", []))
	for c in slots(s):
		if not str(c).is_empty() and str(c) != SPAN: discard.append(c)
	s.special_discard = discard
	s.special_hand = []
	s.load_slots = []
	s.hand_offered_for = int(s.reloads)

## After an action: specials that left the magazine (fired, ejected, swapped out) go back to the
## special pile; the bag's piles keep basic rounds only. `strip` also takes them out of the magazine.
## A swap inside the action (forced swap) is noticed by `reloads_before`.
static func settle(s: Dictionary, strip: bool = false, reloads_before: int = -1) -> void:
	if not enabled(s): return
	var swapped := reloads_before >= 0 and int(s.get("reloads", 0)) != reloads_before
	# Neighbour-changed rounds that left the magazine (all of them on a swap) turn back first, so they
	# are never mistaken for the run's special rounds.
	revert_changed(s, strip or swapped)
	if strip and pending(s): finish(s)
	var discard: Array = s.get("special_discard", [])
	var zones := ["discard", "draw", "hand", "prepared", "held_front"]
	if strip: zones.push_front("magazine")
	for zone in zones:
		var cards = s.get(zone, null)
		if not cards is Array: continue
		for i in range((cards as Array).size() - 1, -1, -1):
			if not is_basic(str(cards[i])): discard.append(cards[i]); (cards as Array).remove_at(i)
	s.special_discard = discard
	# A swap during the action loaded a new magazine from the bag: it starts with basic rounds only.
	if swapped: _refill_magazine(s)

## Which rounds of the magazine are neighbour-changed basic rounds (for the console's marks).
## Matched by count from the back: most effects change the round after the card, so when a placed
## card shares the id of a changed round the later one is the changed one.
static func changed_flags(s: Dictionary) -> Array:
	var flags: Array = []
	var magazine: Array = s.get("magazine", [])
	flags.resize(magazine.size())
	flags.fill(false)
	var left := {}
	for entry in s.get("hand_changed", []): left[str(entry.id)] = int(left.get(str(entry.id), 0)) + 1
	for i in range(magazine.size() - 1, -1, -1):
		var id := str(magazine[i])
		if int(left.get(id, 0)) > 0:
			flags[i] = true
			left[id] = int(left[id]) - 1
	return flags

## Changed rounds go back to their basic round once they leave the magazine (`all`: also the ones
## still in it). One entry per changed round; matching is by count, as rounds of an id are alike.
static func revert_changed(s: Dictionary, all: bool) -> void:
	var ledger: Array = s.get("hand_changed", [])
	if ledger.is_empty(): return
	var keep: Array = []
	var seen := {}
	for entry in ledger:
		var id := str(entry.id)
		if not all and s.magazine.count(id) - int(seen.get(id, 0)) > 0:
			seen[id] = int(seen.get(id, 0)) + 1
			keep.append(entry)
			continue
		for zone in (["magazine"] if all else []) + ["discard", "draw", "hand", "prepared", "held_front"]:
			var cards = s.get(zone, null)
			if not cards is Array: continue
			var at: int = (cards as Array).find(id)
			if at >= 0:
				cards[at] = str(entry.original)
				break
		# Not found: the round left the fight (ejected and spent), as a basic round would have.
	s.hand_changed = keep
