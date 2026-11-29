extends RefCounted
## 손패 빌드 v2 (docs/direction/hand-build-v2.md, 2026-11-27, 사용자: "기존 파츠 및 탄환 효과들을 전면
## 재수정 가능하게 할테니 우리 게임 구조에 가장 적합하게 작업해 줘"). New hand-loading runs
## (special_hand_version 2). The measured problem (history/design/parts-review-hand-loading-2026-11-27.md):
## without parts the slot a card takes barely matters (+10%), and the parts that fit the loading are
## few. Every part a run meets should now answer one of the loading's own questions —
##   어느 칸에 놓나(자리) · 이웃을 무엇으로 바꾸나(이웃) · 같은 탄을 몇 발 쌓나(쌓기) · 몇 장 보고 놓나(손패).
## OWNED parts lose their old rule (Content.active_parts leaves them out) and act only here or in
## special_hand.gd. EXTRA parts keep their old rule and gain one more line here.
const Content = preload("res://redesign/content.gd")
const SpecialHand = preload("res://redesign/special_hand.gd")

## Old rule replaced. supply/indexer/compression_sink/sequencer's hand part lives in special_hand.gd.
const OWNED := ["support_link", "magazine_tail", "triad", "supply", "indexer", "compression_sink"]
## Old rule kept, one more line added.
const EXTRA := ["capacitor", "coil", "sequencer", "siege_drive"]
const SUPPORT_LINK := 2
const TAIL_SPECIAL := 3
const TAIL_BASIC := 1
const STACK_COUNT := 3
const STACK_BONUS := 3
const FAMILY_BONUS := 2

const SPECS := {
	"support_link": {"effect": "특수탄 뒤", "value": "특수탄 뒤 +2", "role": "붙여 놓기",
		"upside": "특수탄 바로 뒤에 쏜 공격탄 타격당 +2",
		"text": "특수탄(이웃 효과로 바뀐 탄 포함) 바로 뒤에 쏜 공격탄의 직접 피해가 타격당 +2. 일반탄도 받습니다."},
	"magazine_tail": {"effect": "마지막 공격탄", "value": "특수탄 +3 · 일반 +1", "role": "마지막 칸 설계",
		"upside": "마지막 공격탄 타격당 +3(일반탄이면 +1)",
		"text": "탄창의 마지막 공격탄이 특수탄이면 타격당 +3, 일반탄이면 +1. 마지막 칸에 무엇을 놓을지 정하세요."},
	"triad": {"name": "삼중 탄띠", "effect": "같은 탄 3발", "value": "3발 이상 +3", "role": "같은 탄 쌓기",
		"upside": "탄창에 같은 탄이 3발 이상이면 그 탄 타격당 +3",
		"downside": "",
		"text": "탄창에 같은 특수탄이 3발 이상이면(이웃 효과로 바뀐 탄 포함) 그 탄의 직접 피해가 타격당 +3. 성장한 관통 1장이 2칸(2발), 확산 장전기가 있으면 3칸."},
	"supply": {"name": "보조 장전대", "effect": "특수탄 장전", "value": "놓는 수 +1", "role": "더 많은 특수탄",
		"upside": "탄창마다 특수탄을 1장 더 놓습니다",
		"text": "탄창마다 놓을 수 있는 특수탄 +1장(손패도 1장 더). 탄창 칸 수는 그대로입니다."},
	"indexer": {"effect": "장전 손패", "value": "손패 +1장", "role": "고를 거리",
		"upside": "장전 때 손패 1장 더",
		"text": "탄창마다 보는 특수탄 손패 +1장. 놓는 수는 그대로라 고를 거리만 늘어납니다."},
	"compression_sink": {"name": "확산 장전기", "effect": "확장", "value": "확장 1칸 더", "role": "확장 넓히기",
		"upside": "성장한 특수탄의 확장 1칸 더",
		"downside": "열 한계 −1",
		"text": "성장한 특수탄의 확장이 같은 방향으로 1칸 더 늘어납니다(2칸 → 3칸, 놓을 때 빈 칸 필요). 성장한 관통이면 뒤 2발이 관통. 열 한계 −1."},
	"sequencer": {"value": "증폭 +3 · 이웃 위력 +2", "upside": "증폭 +3 · 이웃 위력 효과 +2 더",
		"text": "증폭이 주는 추가 피해 +3. 성장한 증폭·충격·추격·냉각·열방출이 확장 칸(앞 1발)에 주는 +2가 +4가 됩니다."},
	"capacitor": {"value": "전이 +1 · 전격 +2", "upside": "전격 전이 +1 · 직접 타격당 +2",
		"text": "전격 전이 피해 +1, 전격 직접 피해 타격당 +2(이웃 효과로 바뀐 전격 포함). 연쇄·돌파 구동핵이 피해를 넘기는 적 +1기."},
	"coil": {"value": "화상 +1행동 · 소이 +2", "upside": "화상 기간 +1행동 · 소이 타격당 +2",
		"text": "소이 화상 기간 +1행동(최대 6행동), 불씨탄이 옮기는 한도 +1행동, 소이 직접 피해 타격당 +2(이웃 효과로 바뀐 소이 포함). 불길의 행동당 피해 +1."},
}
## 돌파 구동핵 (EXTRA): its ×2 skips basic rounds, so the 에픽 grows with the specials placed.
const SIEGE_LINE := "\n손패 장전: 일반탄에는 배율이 붙지 않습니다(이웃 효과로 바뀐 탄은 특수탄)."

static func enabled(s: Dictionary) -> bool:
	return SpecialHand.v2(s)

## Parts the old engine still reads (Content.active_parts).
static func filter_active(s: Dictionary, parts: Array) -> Array:
	if not enabled(s): return parts
	return parts.filter(func(id): return not OWNED.has(str(id)))

## The part card for a v2 run: the old card with this layer's wording on top.
static func spec(id: String, s: Dictionary, base: Dictionary) -> Dictionary:
	if not enabled(s): return base
	if id == "siege_drive":
		var siege := base.duplicate()
		siege.text = str(siege.get("text", "")) + SIEGE_LINE
		return siege
	if not SPECS.has(id): return base
	var result := base.duplicate()
	result.merge(SPECS[id], true)
	return result

## The parts a shot's drive multiplier reads: 돌파 구동핵 leaves basic rounds alone.
static func engine_parts(s: Dictionary, id: String, parts: Array) -> Array:
	if not enabled(s) or not parts.has("siege_drive") or not SpecialHand.is_basic(id): return parts
	return parts.filter(func(p): return str(p) != "siege_drive")

## Per-hit bonus of the v2 parts for one attack round, with the labels the shot shows.
## context: the fire loop's part context (last_attack, recent_sources); previous: the round fired
## just before in this magazine.
static func shot(s: Dictionary, id: String, context: Dictionary, previous: String) -> Dictionary:
	var result := {"add": 0, "effects": []}
	if not enabled(s) or not Content.is_attack(id): return result
	var parts := Content.equipped_parts(s)
	var source := Content.source_id(id)
	var special := not SpecialHand.is_basic(id)
	var star := func(part: String) -> int: return Content.Tuning.star(s, part)
	if parts.has("support_link") and not previous.is_empty() and Content.AMMO.has(previous) and not SpecialHand.is_basic(previous):
		_add(result, "support_link", SUPPORT_LINK + star.call("support_link"), "특수탄 뒤 +%d")
	if parts.has("magazine_tail") and bool(context.get("last_attack", false)):
		_add(result, "magazine_tail", (TAIL_SPECIAL if special else TAIL_BASIC) + star.call("magazine_tail"), "마지막 공격 +%d")
	if parts.has("triad") and special:
		var count: int = 1 + s.magazine.filter(func(r): return Content.source_id(str(r)) == source).size()
		for fired in context.get("recent_sources", []):
			if str(fired) == source: count += 1
		if count >= STACK_COUNT: _add(result, "triad", STACK_BONUS + star.call("triad"), "같은 탄 %d발 +%%d" % count)
	if parts.has("capacitor") and source == "arc": _add(result, "capacitor", FAMILY_BONUS, "전격 +%d")
	if parts.has("coil") and source == "bore": _add(result, "coil", FAMILY_BONUS, "소이 +%d")
	return result

static func _add(result: Dictionary, part: String, amount: int, label: String) -> void:
	result.add = int(result.add) + amount
	result.effects.append({"id": part, "label": label % amount})
