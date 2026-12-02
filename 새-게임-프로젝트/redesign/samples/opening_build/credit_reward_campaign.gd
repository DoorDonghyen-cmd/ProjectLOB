extends "res://redesign/campaign.gd"

const DEMO_SEED := 17
const TERMINAL_WINS := 2
const FIRST_INTERCEPT_CREDITS := 2
const EARLY_STOCK := [
	{"id": "pierce_p2", "type": "ammo", "price": 14},
	{"id": "cool", "type": "ammo", "price": 14},
	{"id": "magazine_tail", "type": "part", "price": 28},
]

var credit_rewards := false
var early_terminal_used := false
var early_terminal_open := false
var payout: Dictionary = {}

func prepare(variant: bool, seed_value: int = DEMO_SEED) -> bool:
	credit_rewards = variant
	start("single", seed_value, 0, "balanced", Content.RouteMap.VERSION, "work", true)
	return advance_departure(true)

func _regular_battle() -> bool:
	var room := node()
	return credit_rewards and room.get("kind", "") == "combat" and not room.get("elite", false)

func sync_combat() -> void:
	var settling: bool = s.phase == "combat"
	super.sync_combat()
	if not settling or s.phase != "reward" or not _regular_battle(): return
	_pay_combat_credit()

func _pay_combat_credit() -> void:
	payout = ammunition_credit()
	payout.base = normal_credit_base()
	payout.intercept = FIRST_INTERCEPT_CREDITS if _first_pressure_intercepted() else 0
	payout.route = Content.ROUTE_REWARD_BONUS if node().get("route", "") == "duct" else 0
	payout.total = int(payout.base) + int(payout.efficiency) + int(payout.intercept) + int(payout.route) - int(payout.get("deduction", 0))
	s.credits += int(payout.total)
	_log("combat_payout", payout.duplicate())

func ammunition_credit() -> Dictionary:
	var reserve: int = maxi(0, int(Model.Reserve.remaining(model.s)))
	var supplied: bool = int(model.s.get("emergency_uses", 0)) > 0
	# This earlier comparison pays for the fraction of the deck left.
	var efficiency := 0 if supplied else mini(3, int(floor(4.0 * reserve / maxi(1, model.s.deck.size()))))
	return {"efficiency": efficiency,
		"reserve": reserve if not supplied else 0, "initial_ammo": model.s.deck.size(), "emergency": supplied}

func normal_credit_base() -> int:
	return 8 + int(s.region)

func _first_pressure_intercepted() -> bool:
	var target: int = Model.Ranged.target_id({"uid": 1})
	for event in encounter_report_state().history:
		if event.action != "fire": continue
		for shot in event.detail.get("results", []):
			if _intercepted(shot, target): return true
			for hit in shot.get("secondary", []):
				if _intercepted(hit, target): return true
	return false

func _intercepted(hit: Dictionary, target: int) -> bool:
	return int(hit.get("target", -1)) == target and bool(hit.get("intercept", false))

func combat_credit_receipt() -> Dictionary:
	return payout if s.phase == "reward" and _regular_battle() else {}

func reward(choice: String, remove_id: String = "") -> bool:
	if choice == "credits" and not combat_credit_receipt().is_empty(): return false
	return super.reward(choice, remove_id)

func reward_options() -> Array:
	if s.phase == "reward" and _regular_battle() and not first_ammo_reward(): return []
	return super.reward_options()

## 일반 전투 파츠 (ammo_v3 10, campaign.gd field_part_at): the credit settlement keeps the region's part.
func opening_part_offer() -> String:
	return "" if s.phase == "reward" and _regular_battle() and not field_parts_on() else super.opening_part_offer()

func can_trim_reward() -> bool:
	return super.can_trim_reward() and not _regular_battle()

func first_supply_terminal() -> bool:
	return early_terminal_open or (credit_rewards and not early_terminal_used and s.phase == "map"
		and int(s.region) == 0 and int(s.clears) >= TERMINAL_WINS)

func field_shop_ready() -> bool:
	return (s.phase == "map" and first_supply_terminal()) or super.field_shop_ready()

func open_field_shop() -> bool:
	if not field_shop_ready() or not first_supply_terminal(): return super.open_field_shop()
	s.offers = EARLY_STOCK.duplicate(true).filter(func(offer): return offer.type != "part" or not s.parts.has(offer.id))
	for offer in s.offers:
		offer.sold = false
	s.phase = "shop"
	# 탄환 v3 11: the 1구역 counts wins for the terminal too; this first terminal is one of them.
	if s.has("shopless_wins"): s.shopless_wins = 0
	early_terminal_used = true
	early_terminal_open = true
	_log("early_supply", {})
	return true

func field_shop_active() -> bool:
	return early_terminal_open or super.field_shop_active()

func field_shop_purchased() -> bool:
	return not early_terminal_open and super.field_shop_purchased()

func leave() -> bool:
	var left := super.leave()
	if left: early_terminal_open = false
	return left

func gate_options() -> Array:
	var options := super.gate_options()
	if credit_rewards and s.phase == "gate" and not s.resolved and int(s.region) == 0:
		options.push_front("mastery_basic")
	return options
