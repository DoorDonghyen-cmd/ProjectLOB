extends "res://redesign/samples/opening_build/early_parts_campaign.gd"

const PART_AMMO := {
	"magazine_tail": "vent",
	"executioner": "precise_p2",
	"support_link": "arc",
}
const MATCH_NOTES := {
	"magazine_tail": "후미 지지대 · 마지막 공격 강화",
	"executioner": "처형 조준기 · 체력이 낮은 적 마무리",
	"support_link": "보조 연동기 · 지원 뒤 피해 +1",
}
const STARTER_ROUND := "disrupt"
const STARTER_NOTE := "일반탄 1장 → 차단탄 1장"
const TAILORED_PACKAGES := {
	"support_link": ["bore", "arc", "cool"],
	"executioner": ["arc", "chase", "cool"],
}
const TAILORED_NOTES := {
	"support_link": "보조 연동기 · 냉각 뒤 공격 강화",
	"executioner": "처형 조준기 · 처치 뒤 추격",
}
const SECOND_REWARD_NODE := 202
const SECOND_REWARD_ACTIONS := {
	"support_link": ["fire", "fire", "cool", "fire", "fire", "reload", "fire"],
	"executioner": ["fire", "fire", "fire", "fire", "reload", "fire"],
}

var parts_first := false
var starter_support_round := false
var tailored_packages := false

func prepare_first_reward(seed_value: int = DEMO_SEED) -> bool:
	start("single", seed_value, 0, "balanced", Content.RouteMap.VERSION, "work", true)
	return advance_departure(true) and _earn_reward(["fire", "fire", "fire", "fire", "reload", "fire"]) and super.first_ammo_reward()

func prepare_second_reward(part: String) -> bool:
	if not SECOND_REWARD_ACTIONS.has(part): return false
	parts_first = true
	starter_support_round = true
	tailored_packages = true
	return (prepare_first_reward() and reward(part) and enter(SECOND_REWARD_NODE)
		and _replay_win(SECOND_REWARD_ACTIONS[part]) and first_ammo_reward())

func _part_first_reward() -> bool:
	return parts_first and super.first_ammo_reward() and not s.resolved

func first_ammo_reward() -> bool:
	if not parts_first:
		return super.first_ammo_reward()
	return s.phase == "reward" and not s.resolved and int(s.region) == 0 and int(s.clears) == 2

func part_rewards() -> Array:
	if _part_first_reward():
		return PART_AMMO.keys().filter(func(id): return can_equip_reward(id))
	return super.part_rewards()

func reward_options() -> Array:
	if _part_first_reward():
		return []
	var options := super.reward_options()
	if parts_first and first_ammo_reward():
		var match_id := _matching_part()
		if not match_id.is_empty():
			var ammo_id := _matching_ammo(match_id)
			options.erase(ammo_id)
			options.push_front(ammo_id)
			if tailored_packages and ammo_id != "vent":
				options.erase("vent")
				options.insert(1, "vent")
	return options

func reward_note(id: String) -> String:
	if not _starter_replacement(id).is_empty(): return STARTER_NOTE
	if not parts_first or not first_ammo_reward():
		return ""
	var part := _matching_part()
	if part.is_empty() or _matching_ammo(part) != id:
		return ""
	if tailored_packages and TAILORED_NOTES.has(part): return TAILORED_NOTES[part]
	return MATCH_NOTES[part]

func opening_ammo_package(id: String) -> Array:
	if tailored_packages and parts_first and first_ammo_reward():
		var selected: Array = TAILORED_PACKAGES.get(_matching_part(), [])
		if not selected.is_empty() and id == selected[0]: return selected.duplicate()
	return super.opening_ammo_package(id)

func reward(choice: String, remove_id: String = "") -> bool:
	var part_offer := _part_first_reward()
	var replacement := _starter_replacement(choice)
	if not super.reward(choice, remove_id):
		return false
	if part_offer:
		s.opening_reward_step = 2
	if not replacement.is_empty():
		_acquire_ammo(STARTER_ROUND, replacement)
		_log("starter_support", {"ammo":STARTER_ROUND, "removed":replacement})
	return true

func _starter_replacement(id: String) -> String:
	if id != "support_link" or not starter_support_round or not _part_first_reward(): return ""
	for basic: String in replaceable_basics():
		if can_acquire_ammo(STARTER_ROUND, basic): return basic
	return ""

func can_trim_reward() -> bool:
	return not _part_first_reward() and super.can_trim_reward()

func _matching_part() -> String:
	for id: String in PART_AMMO:
		if s.parts.has(id):
			return id
	return ""

func _matching_ammo(part: String) -> String:
	if tailored_packages and TAILORED_PACKAGES.has(part): return TAILORED_PACKAGES[part][0]
	return PART_AMMO[part]
