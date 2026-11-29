extends RefCounted
## Run-local acquisition support. Existing saves have no economy marker.
const VERSION:=1
const MODULE_PRICE:=18
const BAG_PRICE:=18
const GATE_PART_PRICE := 18
const FIELD_SHOP_WINS := 3
const FIELD_COMMON_PRICE := 18
const Choices=preload("res://redesign/build_choices.gd")
const Ammo=preload("res://redesign/content.gd")
static func enabled(state: Dictionary)->bool:return int(state.get("economy_version",0))==VERSION
static func opening_parts(state: Dictionary) -> bool:
	return state.get("opening_parts_version", 0) == 1

static func gate_service_used(state: Dictionary) -> bool:
	return state.get("gate_bag_used", false) or state.get("gate_ammo_used", false) or state.get("gate_part_bought", false)

static func valid(state: Dictionary)->bool:
	var version: Variant=state.get("economy_version",0)
	if not Ammo.Roles.whole(version,0,VERSION):return false
	if state.has("shopless_wins") and (not enabled(state) or not Ammo.Roles.whole(state.shopless_wins, 0, FIELD_SHOP_WINS)): return false
	if state.has("field_shop") and (not state.field_shop is bool or not state.field_shop or not state.has("shopless_wins") or state.shopless_wins != 0 or state.get("phase") != "shop"): return false
	if state.has("opening_parts_version"):
		if not enabled(state) or not Ammo.Roles.whole(state.opening_parts_version,1,1) or not state.get("gate_part_bought") is bool: return false
		if state.gate_part_bought and (state.get("phase") != "gate" or state.get("region") != 0 or state.get("resolved") != true or state.get("boss_loot_paid") != true or state.get("gate_bag_used") or state.get("gate_ammo_used", false)): return false
	elif state.has("gate_part_bought"): return false
	if not enabled(state):return not state.has("intro_part_bought") and not state.has("gate_bag_used") and not state.has("gate_ammo_used")
	return Ammo.Roles.builds(state) and state.get("intro_part_bought") is bool and state.get("gate_bag_used") is bool and state.get("gate_ammo_used",false) is bool
static func stock(state: Dictionary,combat: Dictionary,offers: Array)->void:
	if not enabled(state) or state.intro_part_bought or offers.size()<2:return
	var offer: Dictionary=offers[1]
	if offer.type!="part" or Choices.modules([offer.id],combat).is_empty():return
	offer.price=MODULE_PRICE;offer.intro_discount=true
static func valid_price(state: Dictionary,offer: Dictionary,index: int)->bool:
	if not offer.get("intro_discount",false) is bool:return false
	# 승천 3: offers are stocked at the price paid (campaign._charge_offers).
	var A = preload("res://redesign/ascension.gd")
	var level: int = int(state.get("difficulty", 0)) if A.enabled(state) else 0
	if state.get("field_shop", false): return int(offer.price) in [A.price(FIELD_COMMON_PRICE, level), A.price(30, level)]
	if not offer.get("intro_discount",false):return int(offer.price)==A.price(30, level)
	return enabled(state) and index==1 and not Ammo.is_core_part(str(offer.id)) and int(offer.price)==A.price(MODULE_PRICE, level) and (bool(offer.sold)==bool(state.intro_part_bought))
