extends "res://redesign/model.gd"
## 탄창 코팅 비교판 (2026-11-27, 사용자 제안 "재장전 시 탄창의 탄환에 속성을 발라 주는 형태"):
## on each fresh magazine the player picks one of three coatings; the first N basic rounds of that
## magazine become that attribute's real round (same power tier when one exists). A coating lasts for
## this magazine only: a fired or ejected coated round returns to the piles as its original basic
## round, and the rest are stripped before the next swap. Damage, heat and effects are the real
## rounds' rules; nothing here is a new combat rule. Comparison only, never used by the main game.

## Coatings: shown name, attribute round source, one short line.
const COATINGS := {
	"pierce": {"name": "철갑", "line": "높은 관통 · 장갑을 뚫는다"},
	"precise": {"name": "연타", "line": "같은 적을 2회 타격"},
	"arc": {"name": "전격", "line": "뒤의 적에게 2 전이"},
	"bore": {"name": "소이", "line": "화상 3턴 · 적 행동마다 2 피해"},
	"push": {"name": "충격", "line": "2m 밀어낸다"},
	"disrupt": {"name": "차단", "line": "발사 준비·충전 1턴 정지 · 피해 없음"},
	"shatter": {"name": "파쇄", "line": "장갑 −3 · 피해 없음"},
	"bypass": {"name": "우회", "line": "앞 적을 건너뛰고 공격"},
	"cool": {"name": "냉각", "line": "열 −3 · 피해 없음"},
}
const OFFER_SIZE := 3

## The round a basic round becomes under a coating: "<source>_p<N>" keeps a basic_p<N>'s tier when
## that round exists (철갑·연타), else the attribute's standard round.
static func coated_id(basic_id: String, source: String) -> String:
	var tier := basic_id.trim_prefix("basic")
	if not tier.is_empty() and Content.AMMO.has(source + tier): return source + tier
	return source

static func is_plain_basic(id: String) -> bool:
	return id.begins_with("basic") and not id.ends_with("_c") and not id.contains("_f") and not Content.is_temporary(id)

func coat_count() -> int:
	return int(s.get("coat_count", 0))

## A fresh magazine (the opening one or after any swap) has not been offered a coating yet.
func coat_pending() -> bool:
	return coat_count() > 0 and str(s.get("phase", "")) == "ready" and int(s.get("coat_offered_for", -1)) != int(s.get("reloads", 0))

## Three different coatings for this magazine: the same for every mode at the same seed and swap.
func coat_offer() -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = hash("%s:%d" % [str(s.get("seed", "")), int(s.get("reloads", 0))])
	var pool: Array = COATINGS.keys()
	var offer: Array = []
	while offer.size() < OFFER_SIZE and not pool.is_empty():
		offer.append(pool.pop_at(random.randi_range(0, pool.size() - 1)))
	return offer

## Coat the first N plain basic rounds in firing order. Returns how many were coated.
func apply_coating(source: String) -> int:
	if not COATINGS.has(source) or not coat_pending(): return 0
	var ledger: Array = s.get("coat_ledger", [])
	var done := 0
	for index in range(s.magazine.size()):
		if done >= coat_count(): break
		var id := str(s.magazine[index])
		if not is_plain_basic(id): continue
		var coated := coated_id(id, source)
		if not Content.AMMO.has(coated): continue
		s.magazine[index] = coated
		ledger.append({"id": coated, "original": id})
		done += 1
	s.coat_ledger = ledger
	s.coat_mark = int(s.reloads)
	s.coat_offered_for = int(s.reloads)
	var log: Array = s.get("coat_log", [])
	log.append(str(COATINGS[source].name) + ("" if done > 0 else "(없음)"))
	s.coat_log = log
	s.message = "%s 코팅 · 일반탄 %d발" % [COATINGS[source].name, done]
	return done

## Rounds that left this magazine go back to the piles as their original basic rounds; after a swap
## (including a forced one inside a shot) every coating is gone.
func settle_coatings() -> void:
	var ledger: Array = s.get("coat_ledger", [])
	if ledger.is_empty(): return
	var swapped := int(s.reloads) != int(s.get("coat_mark", -1))
	var keep: Array = []
	var in_magazine := {}
	for entry in ledger:
		var id := str(entry.id)
		var left_in_magazine: int = s.magazine.count(id) - int(in_magazine.get(id, 0))
		if not swapped and left_in_magazine > 0:
			in_magazine[id] = int(in_magazine.get(id, 0)) + 1
			keep.append(entry)
			continue
		_return_original(entry, swapped)
	s.coat_ledger = keep

func _return_original(entry: Dictionary, include_magazine: bool) -> void:
	var piles := ["discard", "draw", "hand", "prepared", "held_front"]
	if include_magazine: piles.push_front("magazine")
	for pile in piles:
		var cards = s.get(pile, null)
		if not cards is Array: continue
		var at: int = (cards as Array).find(str(entry.id))
		if at >= 0:
			cards[at] = str(entry.original)
			return
	# Ejected rounds can leave the run's piles entirely: nothing to return, as with a basic round.

func strip_coatings() -> void:
	s.coat_mark = -999
	settle_coatings()

# ---------------------------------------------------------------------------------------------
# 특수탄 손패 (2026-11-27, 사용자: "매 턴 랜덤한 무언가가 나와서 선택하고 그 선택을 성장시키는 재미"):
# the bag's special rounds are a separate pile. The magazine auto-loads basic rounds; on each fresh
# magazine three specials from that pile come to hand and up to two go into slots the player picks
# (the basic round there goes back to the bag). Unpicked, fired and swapped-out specials return to
# the special pile, reshuffled when it runs out. The rounds are the real ones the run collected.
const HAND_SIZE := 3
const HAND_INSERTS := 2

func hand_mode() -> bool:
	return bool(s.get("special_hand_mode", false))

func hand_pending() -> bool:
	if not hand_mode() or str(s.get("phase", "")) != "ready" or int(s.get("hand_offered_for", -1)) == int(s.get("reloads", 0)): return false
	# Once dealt it stays open until 완료, even when every card is in hand or in the slots.
	if int(s.get("hand_dealt_for", -1)) == int(s.get("reloads", 0)): return true
	return not s.get("special_draw", []).is_empty() or not s.get("special_discard", []).is_empty()

## Deal the hand for this magazine (once per magazine; reshuffles the special discard when needed).
func deal_hand() -> Array:
	if int(s.get("hand_dealt_for", -1)) == int(s.reloads): return s.get("special_hand", [])
	var draw: Array = s.get("special_draw", [])
	var discard: Array = s.get("special_discard", [])
	var hand: Array = []
	var random := RandomNumberGenerator.new()
	random.seed = hash("hand:%s:%d" % [str(s.get("seed", "")), int(s.reloads)])
	while hand.size() < HAND_SIZE:
		if draw.is_empty():
			if discard.is_empty(): break
			draw = discard.duplicate(); discard = []
			for i in range(draw.size() - 1, 0, -1):
				var j := random.randi_range(0, i)
				var t = draw[i]; draw[i] = draw[j]; draw[j] = t
		hand.append(draw.pop_front())
	s.special_draw = draw; s.special_discard = discard
	s.special_hand = hand
	s.hand_dealt_for = int(s.reloads)
	var slots: Array = []
	slots.resize(s.magazine.size())
	slots.fill("")
	s.load_slots = slots
	return hand

# 장전 방식 C (2026-11-27, 사용자: "빈 탄창에 두 개의 탄환을 넣고 완료하면 빈칸에 일반탄이 채워지는
# 방식"): the hand's cards are planned into empty slots; 완료 puts them in and fills every other slot
# with the magazine's basic rounds. Nothing changes in the fight until 완료.

## 이웃 효과 특수탄 (사용자: "앞이나 뒤의 탄환에 피해 증가나 탄환 속성을 소이탄으로 변경 이런 식으로"):
## trial-only cards. Each puts a real round in its slot (`body`) and changes its neighbours in firing
## order (-1 = the round before, +1 = the round after): `source` makes a basic round that attribute's
## real round, `power` raises a basic round's power (its real +2 / +4 growth copy). Neighbours that
## are cards themselves are not changed. Changed rounds return as basic rounds when they leave.
const NEIGHBOR_CARDS := {
	"nb_ignite": {"name": "점화 소이탄", "body": "bore", "line": "뒤 1발도 소이탄으로", "effects": [{"side": 1, "source": "bore"}]},
	"nb_plate": {"name": "철갑 덮개", "body": "pierce", "line": "앞뒤 1발도 철갑탄으로", "effects": [{"side": -1, "source": "pierce"}, {"side": 1, "source": "pierce"}]},
	"nb_chain": {"name": "연쇄 전격탄", "body": "arc", "line": "뒤 1발도 전격탄으로", "effects": [{"side": 1, "source": "arc"}]},
	"nb_amp": {"name": "증폭탄+", "body": "charge", "line": "앞 1발 위력 +2 · 뒤 공격 1발 +3", "effects": [{"side": -1, "power": 2}]},
}
const NEIGHBOR_PILE := ["nb_ignite", "nb_ignite", "nb_plate", "nb_plate", "nb_chain", "nb_chain", "nb_amp", "nb_amp"]

static func card_name(card: String) -> String:
	return str(NEIGHBOR_CARDS[card].name) if NEIGHBOR_CARDS.has(card) else str(Content.AMMO.get(card, {}).get("name", card))

static func card_line(card: String) -> String:
	if NEIGHBOR_CARDS.has(card): return str(NEIGHBOR_CARDS[card].line)
	return str(COATINGS.get(Content.source_id(card), {}).get("line", ""))

## The round a card puts in its slot. A neighbour card's attribute body keeps the displaced basic
## round's tier where the attribute has tiers (철갑).
static func card_body(card: String, displaced: String) -> String:
	if NEIGHBOR_CARDS.has(card): return coated_id(displaced, str(NEIGHBOR_CARDS[card].body))
	return card

## A basic round's +2 / +4 growth copy (basic_p2 → basic_p2_g1 / _g2), or "" when there is none.
static func powered_id(basic_id: String, amount: int) -> String:
	var id := "%s_g%d" % [basic_id, clampi(amount / 2, 1, 2)]
	return id if Content.AMMO.has(id) else ""

func load_slots() -> Array:
	return s.get("load_slots", [])

func placed_count() -> int:
	return load_slots().filter(func(c): return not str(c).is_empty()).size()

func inserts_left() -> int:
	return HAND_INSERTS - placed_count()

## Plan hand card `hand_index` into empty slot `slot` (nothing changes in the fight yet).
func place_card(hand_index: int, slot: int) -> bool:
	if not hand_pending() or inserts_left() <= 0: return false
	var hand: Array = s.get("special_hand", [])
	var slots := load_slots()
	if hand_index < 0 or hand_index >= hand.size() or slot < 0 or slot >= slots.size() or not str(slots[slot]).is_empty(): return false
	slots[slot] = str(hand.pop_at(hand_index))
	s.special_hand = hand; s.load_slots = slots
	return true

## Take a planned card back to the hand.
func unplace_card(slot: int) -> bool:
	var slots := load_slots()
	if not hand_pending() or slot < 0 or slot >= slots.size() or str(slots[slot]).is_empty(): return false
	var hand: Array = s.get("special_hand", [])
	hand.append(slots[slot]); slots[slot] = ""
	s.special_hand = hand; s.load_slots = slots
	return true

func first_empty_slot() -> int:
	var slots := load_slots()
	for i in range(slots.size()):
		if str(slots[i]).is_empty(): return i
	return -1

## 자동 배치: hand cards into the first empty slots, up to the limit (still a plan).
func auto_place() -> void:
	while hand_pending() and inserts_left() > 0 and not s.get("special_hand", []).is_empty() and first_empty_slot() >= 0:
		if not place_card(0, first_empty_slot()): break

## What the magazine will hold after 완료, slot by slot: {round, card, changed} — the plan and the
## neighbour effects on the auto-loaded basic rounds.
func loading_preview() -> Array:
	var slots := load_slots()
	var rounds: Array = s.magazine.duplicate()
	var result: Array = []
	for i in range(rounds.size()): result.append({"round": str(rounds[i]), "card": "", "changed": ""})
	for i in range(mini(slots.size(), rounds.size())):
		var card := str(slots[i])
		if card.is_empty(): continue
		result[i].card = card
		result[i].round = card_body(card, str(rounds[i]))
	for i in range(mini(slots.size(), rounds.size())):
		var card := str(slots[i])
		if not NEIGHBOR_CARDS.has(card): continue
		for effect in NEIGHBOR_CARDS[card].effects:
			var j: int = i + int(effect.side)
			if j < 0 or j >= result.size() or not str(result[j].card).is_empty() or not str(result[j].changed).is_empty(): continue
			var basic := str(result[j].round)
			if not is_plain_basic(basic): continue
			var into := coated_id(basic, str(effect.source)) if effect.has("source") else powered_id(basic, int(effect.power))
			if into.is_empty() or not Content.AMMO.has(into): continue
			result[j].round = into
			result[j].changed = str(COATINGS.get(str(effect.get("source", "")), {}).get("name", "")) if effect.has("source") else "+%d" % int(effect.power)
	return result

## 완료: the planned cards go in, every other slot keeps its basic round, neighbours change. Displaced
## basic rounds go back to the bag; a card's body returns to the special pile as that card.
func complete_loading() -> bool:
	if not hand_pending(): return false
	var preview := loading_preview()
	var cards: Array = s.get("card_ledger", [])
	var coats: Array = s.get("coat_ledger", [])
	var log: Array = s.get("hand_log", [])
	for i in range(preview.size()):
		var entry: Dictionary = preview[i]
		var original := str(s.magazine[i])
		if not str(entry.card).is_empty():
			s.draw.append(original)
			s.magazine[i] = entry.round
			cards.append({"id": entry.round, "card": entry.card})
			log.append("%s→%d" % [card_name(str(entry.card)), i + 1])
		elif not str(entry.changed).is_empty():
			s.magazine[i] = entry.round
			coats.append({"id": entry.round, "original": original})
	s.card_ledger = cards; s.coat_ledger = coats; s.hand_log = log
	s.coat_mark = int(s.reloads)
	s.load_slots = []
	s.message = "장전 완료 · 특수탄 %d발" % preview.filter(func(e): return not str(e.card).is_empty()).size()
	finish_hand()
	return true

## Close this magazine's hand: unpicked and unplaced cards go to the special discard.
func finish_hand() -> void:
	var discard: Array = s.get("special_discard", [])
	discard.append_array(s.get("special_hand", []))
	for card in load_slots():
		if not str(card).is_empty(): discard.append(card)
	s.special_discard = discard
	s.special_hand = []
	s.load_slots = []
	s.hand_offered_for = int(s.reloads)

## Specials that left the magazine go back to the special pile; after a swap (or with `strip`) also
## the ones still in the magazine. The bag's piles keep only basic rounds.
func settle_hand(strip: bool = false) -> void:
	if not hand_mode(): return
	var discard: Array = s.get("special_discard", [])
	var piles := ["discard", "draw", "hand", "prepared", "held_front"]
	if strip: piles.push_front("magazine")
	for pile in piles:
		var cards = s.get(pile, null)
		if not cards is Array: continue
		for i in range((cards as Array).size() - 1, -1, -1):
			if is_plain_basic(str(cards[i])): continue
			# A card's body goes back as that card; a changed neighbour waits for settle_coatings.
			var card := _take_card(str(cards[i]))
			if card.is_empty(): continue
			discard.append(card); (cards as Array).remove_at(i)
	s.special_discard = discard

## The card a body round stands for (and forget it), or "" when the round is not a card's body.
func _take_card(id: String) -> String:
	var cards: Array = s.get("card_ledger", [])
	for i in range(cards.size()):
		if str(cards[i].id) == id:
			var card := str(cards[i].card)
			cards.remove_at(i); s.card_ledger = cards
			return card
	return ""

func fire() -> bool:
	var before := int(s.get("reloads", 0))
	var done := super.fire()
	settle_coatings()
	# A forced swap inside the shot: the old magazine's specials were returned with the rest.
	settle_hand(false)
	if int(s.get("reloads", 0)) != before and hand_mode(): _refill_after_strip()
	return done

func cool_magazine() -> bool:
	var done := super.cool_magazine()
	settle_coatings()
	settle_hand(false)
	return done

func reload_magazine(overdrive_cost: int = 0) -> bool:
	# A coating lasts for this magazine: unfired coated rounds go back as basic rounds before the swap.
	strip_coatings()
	# 특수탄 손패: specials still in the magazine go back to the special pile before the swap.
	if hand_mode():
		if hand_pending(): finish_hand()
		settle_hand(true)
	var done := super.reload_magazine(overdrive_cost)
	settle_coatings()
	settle_hand(false)
	if hand_mode(): _refill_after_strip()
	return done

## The new magazine is basic rounds only: specials drawn by the swap itself go to the special pile
## and their slots are refilled from the bag's basic rounds.
func _refill_after_strip() -> void:
	var discard: Array = s.get("special_discard", [])
	for i in range(s.magazine.size()):
		if is_plain_basic(str(s.magazine[i])): continue
		var card := _take_card(str(s.magazine[i]))
		discard.append(card if not card.is_empty() else s.magazine[i])
		var basic_at: int = -1
		for j in range(s.draw.size()):
			if is_plain_basic(str(s.draw[j])): basic_at = j; break
		if basic_at >= 0: s.magazine[i] = s.draw.pop_at(basic_at)
		else: s.magazine[i] = ""
	s.magazine = s.magazine.filter(func(id): return not str(id).is_empty())
	s.special_discard = discard

func eject_magazine_rounds(positions: Array) -> bool:
	var done := super.eject_magazine_rounds(positions)
	settle_coatings()
	settle_hand(false)
	return done
