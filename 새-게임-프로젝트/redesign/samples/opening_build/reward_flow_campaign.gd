extends "res://redesign/samples/opening_build/credit_reward_campaign.gd"
## Comparison run. Uses the live resolver, map, reward screen and shop terminal.

const START_BUDGET := 12
const NORMAL_PAYOUT := 6
const SAVING_BONUS_MAX := 3
const RESUPPLY_COST := 2
const MIN_PAYOUT := 2
const BUNDLE_PRICE := 18
const ADVANCED_BUNDLE_PRICE := 24
const PART_UPGRADE_PRICE := 20
const PartTuning = preload("res://redesign/part_tuning.gd")
const LateStock = preload("res://redesign/samples/opening_build/late_shop_stock.gd")
const BOSS_SUPPLY := {
	"shield": {"name": "차폐 대응", "rounds": [["pierce_p2_power_c", "bypass"], ["arc_c", "bypass"]]},
	"heat": {"name": "장기전 방열", "rounds": [["bore_c", "vent"], ["bore_c", "vent"]]},
}

enum Opening { FIRST_FIGHT, SUPPLY_READY, CHOOSING, COMPLETE }
var opening := Opening.FIRST_FIGHT
var bundle_bought := false
var loss_battle_deck: Array = []

func prepare(variant: bool, seed_value: int = DEMO_SEED) -> bool:
	if not super.prepare(variant, seed_value): return false
	if variant: s.credits = START_BUDGET
	return true

func normal_credit_base() -> int:
	return NORMAL_PAYOUT

func ammunition_credit() -> Dictionary:
	# Discard includes fired support rounds, physically spent ejections and both
	# originals of a temporary compression. A round moved within the magazine stays usable.
	var used: int = Model.Reserve.spent(model.s)
	var target := 5 + 2 * int(model.s.encounter_total)
	var resupplies := int(model.s.get("emergency_uses", 0))
	var saved_bonus := clampi(1 + floori((target - used) / 2.0), 0, SAVING_BONUS_MAX)
	return {"used": used, "target": target, "emergency_count": resupplies, "emergency": resupplies > 0,
		"efficiency": saved_bonus if resupplies == 0 else 0,
		"deduction": mini(RESUPPLY_COST * resupplies, NORMAL_PAYOUT - MIN_PAYOUT)}

func combat_credit_receipt() -> Dictionary:
	if opening_supply_active(): return {}
	var receipt := super.combat_credit_receipt()
	if receipt.is_empty(): return receipt
	var summary := receipt.duplicate()
	# A fight that also offers the region's part (ammo_v3 10) opens the reward screen with the receipt.
	summary.summary_only = opening_part_offer().is_empty()
	return summary

func opening_supply_ready() -> bool:
	return credit_rewards and s.phase == "map" and opening == Opening.SUPPLY_READY

func opening_supply_active() -> bool:
	return credit_rewards and s.phase == "reward" and opening == Opening.CHOOSING

func first_ammo_reward() -> bool:
	return (not credit_rewards or opening_supply_active()) and super.first_ammo_reward()

func reward(choice: String, remove_id: String = "") -> bool:
	if opening_supply_active():
		if not remove_id.is_empty() or not reward_options().has(choice): return false
		if not super.reward(choice): return false
		opening = Opening.COMPLETE
		return true
	if not combat_credit_receipt().is_empty():
		var field_part := not choice.is_empty() and choice == opening_part_offer()
		if (choice != "skip" and not field_part) or not remove_id.is_empty() or not super.reward(choice): return false
		if opening == Opening.FIRST_FIGHT and int(s.clears) == 1:
			opening = Opening.SUPPLY_READY
			s.opening_reward_step = 2
		return true
	return super.reward(choice, remove_id)

func enter(id: int) -> bool:
	if opening_supply_ready() or not super.enter(id): return false
	bundle_bought = false
	return true

func opening_part_at(room: Dictionary) -> String:
	return "" if credit_rewards and not field_parts_on() else super.opening_part_at(room)

func field_shop_ready() -> bool:
	return opening_supply_ready() or super.field_shop_ready()

func open_field_shop() -> bool:
	if opening_supply_ready():
		opening = Opening.CHOOSING
		s.phase = "reward"
		s.resolved = false
		s.opening_reward_step = 1
		return true
	if not super.open_field_shop(): return false
	bundle_bought = false
	if early_terminal_open:
		# Move the first affordable general part out of ordinary combat rewards.
		var fit := Economy.Choices.opening_part(unowned_part_pool(), model.s)
		if not fit.is_empty():
			var offer := {"id": fit, "type": "part", "price": 18, "sold": false}
			if s.offers.size() == 3: s.offers[2] = offer
			else: s.offers.append(offer)
	elif int(s.region) in [1, 2, 5]:
		_set_midgame_stock(0, 1)
	return true

func _stock_shop(shop_node: Dictionary) -> void:
	super._stock_shop(shop_node)
	if credit_rewards and int(s.region) in [1, 2, 5]:
		if int(s.shop_revision) == 0: bundle_bought = false
		_set_midgame_stock(1, 2)
	elif credit_rewards and int(s.region) >= 3:
		if int(s.shop_revision) == 0: bundle_bought = false
		var stock := LateStock.for_shop(self, shop_node)
		if stock.is_empty(): return
		for offer in stock:
			if offer.type == "part":
				# Keep the usual acquisition and the player's existing mount controls.
				_put_offer(1, offer)
				if s.offers.size() > 2 and s.offers[2].id == offer.id:
					s.offers.remove_at(2)
			elif not bundle_bought:
				if not shop_bundle_sources(offer).is_empty():
					_put_offer(2, offer)
				else:
					# A specialized deck can still buy a single response round via the usual exchange.
					var index := 0 if s.offers[0].id == offer.id else 2
					_put_offer(index, {"id": offer.id, "type": "ammo", "price": charge(24 if Ammo.grade(offer.id) == 1 else 12),
						"sold": false, "intel": offer.intel})

func _set_midgame_stock(part_slot: int, bundle_slot: int) -> void:
	var id := _upgrade_candidate()
	if not id.is_empty():
		_put_offer(part_slot, {"id": id, "type": "part", "upgrade": true, "price": charge(PART_UPGRADE_PRICE),
			"purpose": PartTuning.SHOP_UPGRADES[id], "sold": false})
	if not bundle_bought:
		_put_offer(bundle_slot, _response_bundle())

func boss_supply_available() -> bool:
	return credit_rewards and s.get("phase") == "shop" and not field_shop_active() and int(s.region) in [3, 4]

func owned_response_part() -> String:
	return LateStock.owned_part(self, node()) if boss_supply_available() else ""

func boss_supply_price() -> int:
	return charge(42 if int(s.region) == 3 else 48)

func boss_supply_reserved() -> String:
	var id := str(s.get("boss_supply", ""))
	return str(BOSS_SUPPLY[id].name) if BOSS_SUPPLY.has(id) else ""

func boss_supply_options() -> Array:
	if not boss_supply_available(): return []
	var options := []
	var deck: Array = model.s.deck
	if deck.size() < 2: return options
	var order := _boss_supply_order(deck)
	var removed := [deck[order[0]], deck[order[1]]]
	for id in BOSS_SUPPLY:
		var kit: Dictionary = BOSS_SUPPLY[id]
		var rounds: Array = kit.rounds[int(s.region) - 3]
		options.append({"id": id, "name": kit.name, "rounds": rounds, "removed": removed,
			"price": boss_supply_price(), "enabled": can_buy_boss_supply(id)})
	return options

func can_buy_boss_supply(id: String) -> bool:
	return boss_supply_available() and BOSS_SUPPLY.has(id) and boss_supply_reserved().is_empty() \
		and int(s.credits) >= boss_supply_price() and model.s.deck.size() >= 2

func buy_boss_supply(id: String) -> bool:
	if not can_buy_boss_supply(id): return false
	var price := boss_supply_price()
	s.credits -= price
	s.boss_supply = id
	s.message = "%s 보급 예약" % boss_supply_reserved()
	_log("boss_supply", {"id": id, "price": price})
	return true

func _begin_combat(selected: Dictionary) -> void:
	var id := str(s.get("boss_supply", ""))
	if selected.kind == "boss" and int(s.region) in [3, 4] and BOSS_SUPPLY.has(id):
		var rounds: Array = BOSS_SUPPLY[id].rounds[int(s.region) - 3]
		var original: Array = model.s.deck.duplicate()
		var order := _boss_supply_order(original)
		var deck: Array = original.duplicate()
		for i in range(rounds.size()):
			deck[order[i]] = rounds[i]
		s.boss_supply_deck = original
		model.s.deck = deck
		s.erase("boss_supply")
		_log("boss_supply_loaded", {"id": id, "rounds": rounds, "removed": [original[order[0]], original[order[1]]]})
	super._begin_combat(selected)

func _boss_supply_order(deck: Array) -> Array:
	var order := range(deck.size())
	# Take the weakest basics first, then uncompressed attacks.
	order.sort_custom(func(a, b): return _supply_round_rank(deck[a]) < _supply_round_rank(deck[b]))
	return order

func _supply_round_rank(id: String) -> int:
	var spec: Dictionary = Ammo.AMMO[id]
	if Ammo.source_id(id) == "basic" and not Ammo.is_compressed(id): return int(spec.dmg)
	return 20 * (1 + int(Ammo.is_compressed(id)) + int(not Ammo.is_attack(id))) + int(spec.dmg)

func sync_combat() -> void:
	super.sync_combat()
	if s.has("boss_supply_deck") and s.phase != "combat":
		_finish_boss_supply()

func _finish_boss_supply() -> void:
	# Defeat keeps the exact battle zones for the result and serialized combat validation.
	if s.phase == "lost": loss_battle_deck = model.s.deck
	model.s.deck = s.boss_supply_deck
	s.erase("boss_supply_deck")

func save(path: String = SAVE) -> Error:
	s.late_bundle_bought = bundle_bought
	if loss_battle_deck.is_empty(): return super.save(path)
	s.boss_supply_deck = model.s.deck
	model.s.deck = loss_battle_deck
	var result := super.save(path)
	_finish_boss_supply()
	return result

func restore_state(data: Dictionary) -> bool:
	if not data.get("campaign") is Dictionary or not data.get("combat") is Dictionary: return false
	var state: Dictionary = data.campaign
	var phase := str(state.get("phase", ""))
	var region: Variant = state.get("region")
	var scoped := _whole(region, 3, 4)
	if not state.get("late_bundle_bought", false) is bool: return false
	if state.has("boss_supply") and (not scoped or not BOSS_SUPPLY.has(state.boss_supply) or phase in ["gate", "won"]): return false
	if state.has("boss_supply_deck"):
		if not scoped or phase not in ["combat", "lost"] or state.has("boss_supply"): return false
		if not _valid_boss_supply_deck(state.boss_supply_deck, data.combat.get("deck"), int(region)): return false
	if not super.restore_state(data): return false
	loss_battle_deck = []
	payout = {}
	if scoped:
		if state.has("boss_supply_deck") and node().get("kind") != "boss": return false
		credit_rewards = true
		opening = Opening.COMPLETE
		bundle_bought = state.get("late_bundle_bought", false) or s.offers.any(func(offer): return offer.has("replace_basics") and offer.sold)
		if s.phase == "reward" and _regular_battle():
			for entry in s.log:
				if entry.action == "credit_payout" and int(entry.region) == int(s.region) and int(entry.floor) == int(s.floor):
					payout = entry.detail.duplicate()
		if s.phase == "lost" and s.has("boss_supply_deck"): _finish_boss_supply()
	return true

func _valid_boss_supply_deck(original: Variant, active: Variant, region: int) -> bool:
	if not original is Array or not active is Array or original.size() < 2 or original.size() != active.size(): return false
	for id in original:
		if not id is String or not Ammo.AMMO.has(id) or Ammo.is_temporary(id): return false
	var order := _boss_supply_order(original)
	for kit in BOSS_SUPPLY.values():
		var prepared: Array = original.duplicate()
		var rounds: Array = kit.rounds[region - 3]
		prepared[order[0]] = rounds[0]
		prepared[order[1]] = rounds[1]
		if prepared == active: return true
	return false

func _valid_saved_ammo_offer(state: Dictionary, offer: Dictionary) -> bool:
	if not offer.has("replace_basics") or not _whole(state.get("region"), 3, 4):
		return super._valid_saved_ammo_offer(state, offer)
	return not offer.has("intro_discount") and not state.get("field_shop", false) \
		and offer.replace_basics == 2 and LateStock.valid_bundle(offer) \
		and int(offer.price) == _stock_price(state, LateStock.ADVANCED_PRICE if Ammo.is_compressed(offer.id) else LateStock.BUNDLE_PRICE)

func _put_offer(index: int, offer: Dictionary) -> void:
	if index < s.offers.size(): s.offers[index] = offer
	else: s.offers.append(offer)

func _upgrade_candidate() -> String:
	var family := Economy.Choices.family(model.s)
	var primary: String = {"pierce": "lens", "bypass": "lens", "bore": "coil", "precise": "third_striker"}.get(family, "")
	var order := [primary, "third_striker", "support_link", "magazine_tail", "lens", "coil"]
	for id in order:
		if not is_equipped(id) or PartTuning.shop_upgraded(model.s, id): continue
		if id == "lens" and not model.s.deck.any(func(ammo): return int(Ammo.AMMO[ammo].pen) > 0): continue
		if id == "coil" and not Ammo.has_incendiary_round(model.s): continue
		if id == "support_link" and not model.s.deck.any(func(ammo): return not Ammo.is_attack(str(ammo))): continue
		return id
	return ""

func _response_bundle() -> Dictionary:
	var family := Economy.Choices.family(model.s)
	var weapon_role := Model.WeaponRoles.kind(model.s)
	var rounds: Array
	var title: String
	var price := BUNDLE_PRICE
	if int(s.region) == 1:
		if Ammo.reactor_enabled(model.s):
			rounds = ["disrupt", "bypass"]
			title = "우회·차단"
		elif family == "pierce":
			rounds = ["bypass", "vent"]
			title = "우회·방열"
		else:
			rounds = ["pierce_p2", "vent"]
			title = "관통·방열"
	elif weapon_role == "deadbolt":
		rounds = ["bore", "arc"]
		title = "소이·전이"
	elif weapon_role == "rewinder":
		rounds = ["vent", "bore"]
		title = "소이·방열"
	elif family == "precise" or model.s.deck.has("arc_c"):
		rounds = ["bore", "vent"]
		title = "소이·방열"
	else:
		rounds = ["arc_c", "vent"]
		title = "전이·방열"
		price = ADVANCED_BUNDLE_PRICE
	return {"id": rounds[0], "type": "ammo", "price": charge(price), "sold": false,
		"replace_basics": rounds.size(), "rounds": rounds, "title": title,
		"purpose": " · ".join(rounds.map(func(id): return str(Ammo.AMMO[id].name)))}

func shop_bundle_sources(offer: Dictionary) -> Array:
	var count: int = int(offer.get("replace_basics", 0))
	if count == 0: return []
	var basics: Array = model.s.deck.filter(func(id): return Ammo.source_id(str(id)) == "basic")
	basics.sort_custom(func(a, b): return int(Ammo.AMMO[a].dmg) < int(Ammo.AMMO[b].dmg))
	return basics.slice(0, count) if basics.size() >= count else []

func buy(index: int, replace_id: String = "") -> bool:
	if s.phase != "shop" or index < 0 or index >= s.offers.size(): return false
	var offer: Dictionary = s.offers[index]
	if offer.get("upgrade", false):
		if not replace_id.is_empty() or not _buy_upgrade(offer): return false
		return true
	if not offer.has("replace_basics"): return super.buy(index, replace_id)
	var removed := shop_bundle_sources(offer)
	if offer.sold or bundle_bought or field_shop_purchased() or not replace_id.is_empty() or removed.is_empty() or int(s.credits) < int(offer.price): return false
	var deck: Array = model.s.deck.duplicate()
	for i in range(removed.size()):
		deck[deck.find(removed[i])] = offer.rounds[i]
	model.s.deck = deck
	s.credits -= int(offer.price)
	offer.sold = true
	bundle_bought = true
	s.message = "%s · 일반탄 %d발 교체" % [offer.purpose, removed.size()]
	_log("purchase", {"rounds": offer.rounds.duplicate(), "price": offer.price, "removed": removed})
	return true

func _buy_upgrade(offer: Dictionary) -> bool:
	var id: String = str(offer.id)
	if offer.sold or field_shop_purchased() or int(s.credits) < int(offer.price): return false
	if not PartTuning.SHOP_UPGRADES.has(id) or not is_equipped(id) or PartTuning.shop_upgraded(model.s, id): return false
	s.credits -= int(offer.price)
	offer.sold = true
	PartTuning.upgrade_in_shop(model.s, id)
	s.message = "%s 개조 완료" % Ammo.PARTS[id].name
	_log("part_upgrade", {"id": id, "price": offer.price})
	return true
