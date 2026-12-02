extends "res://redesign/samples/opening_build/reward_flow_campaign.gd"
## Production entry for the approved settlement and shop flow.
const FLOW_VERSION := 1
const FLOW_KEY := "reward_flow"
const START_SPECIALISTS := ["lens", "coil", "capacitor"]
const LateResponses = preload("res://redesign/late_response_stock.gd")
const BuildSupply = preload("res://redesign/build_supply.gd")
## Deterministic replays can supply their own draw seed. An empty result uses the historical shuffle.
var draw_seed_for_replay := Callable()

func _encounter_draw_seed() -> String:
	if draw_seed_for_replay.is_valid(): return str(draw_seed_for_replay.call())
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return str(rng.seed)

func start(gun: String, seed_value: int, difficulty: int = 0, loadout: String = "balanced", map_version: int = Content.RouteMap.VERSION, outfit: String = "work", magazine_mode: bool = false) -> void:
	super.start(gun, seed_value, difficulty, loadout, map_version, outfit, magazine_mode)
	_enable_ammo_growth()
	_enable_ammo_supply()
	_enable_engine_transfer()
	if _supports_flow() and int(s.get("map_version",0))>=6:s.build_supply_version=BuildSupply.VERSION
	credit_rewards = _supports_flow()
	opening = Opening.FIRST_FIGHT
	early_terminal_used = false
	early_terminal_open = false
	payout = {}
	bundle_bought = false
	loss_battle_deck = []
	if credit_rewards:
		s.credits = START_BUDGET
		s.opening_reward_step = 2
		model.s.mixed_start_version = Model.MagazineBuild.MIXED_START_VERSION
		model.s.draw_shuffle_version = Model.Reserve.SHUFFLE_VERSION
		model.s.recycle_version = Model.Reserve.RECYCLE_VERSION
		model.s.deck = Model.MagazineBuild.mixed_start_deck(gun)
		model.begin_encounter(int(s.compressor_charges), _encounter_draw_seed())

func reward(choice: String, remove_id: String = "") -> bool:
	if not super.reward(choice, remove_id): return false
	if int(model.s.get("mixed_start_version", 0)) > 0 and opening_supply_ready():
		opening = Opening.COMPLETE
	return true

func open_field_shop() -> bool:
	if not super.open_field_shop(): return false
	if early_terminal_open and int(model.s.get("mixed_start_version", 0)) > 0:
		var index := posmod(int(s.seed), START_SPECIALISTS.size())
		var candidates := [START_SPECIALISTS[index], START_SPECIALISTS[(index + 1) % START_SPECIALISTS.size()], "magazine_tail"]
		s.offers = candidates.map(func(id): return {"id": id, "type": "part", "price": 18, "sold": false})
	_stock_late_responses()
	_stock_build_supply()
	_v3_shop()
	_part_sale()
	return true

func field_shop_ready() -> bool:
	if LateResponses.supported(s,model.s) and s.phase == "map" and int(s.get("shopless_wins",0)) == terminal_wins(): return true
	return super.field_shop_ready()

func _stock_shop(shop_node: Dictionary) -> void:
	super._stock_shop(shop_node)
	_stock_late_responses()
	_stock_build_supply()
	_v3_shop()
	_stock_shop_parts()
	_part_sale()

## 상점이 파츠를 맡는다 (탄환 v3 11, 2026-12-02): from the 2구역 a map shop shows SHOP_PARTS parts.
## The screen has three cards, so the second part takes the single cheap round (the first card); the
## region's response bundle stays. Unowned 일반·희귀, fitting the main round first; no drives, no 에픽.
func _stock_shop_parts() -> void:
	if not Ammo.AmmoV3.shop_parts(model.s) or field_shop_active() or s.phase != "shop": return
	var shown: Array = s.offers.filter(func(o): return str(o.get("type", "")) == "part").map(func(o): return str(o.id))
	if shown.size() >= Ammo.AmmoV3.SHOP_PARTS: return
	var pool: Array = unowned_part_pool().filter(func(id): return not shown.has(str(id)) and not Ammo.DRIVE_PARTS.has(str(id)) and Ammo.part_grade(str(id), model.s) in [0, 1])
	if pool.is_empty(): return
	var fits: Array = Economy.Choices.modules(pool, model.s)
	var picks: Array = fits if not fits.is_empty() else pool
	var id := str(picks[Content.rng(int(s.seed), int(s.node) * 31 + int(s.shop_revision) + 4421).randi_range(0, picks.size() - 1)])
	var offer := {"id": id, "type": "part", "price": charge(Economy.FIELD_COMMON_PRICE if Ammo.part_grade(id, model.s) == 0 else 30), "sold": false, "shop_part": true}
	var slot := -1
	for i in range(s.offers.size()):
		var o: Dictionary = s.offers[i]
		if str(o.get("type", "")) == "ammo" and not o.has("rounds") and not bool(o.get("sold", false)): slot = i; break
	if slot >= 0: s.offers[slot] = offer
	elif s.offers.size() < 3: s.offers.append(offer)

## 탄환 v3 (ammo_v3.gd): the terminal's rounds and bundles as v3 cards, single cards not repeated.
## Marked `v3` so a saved terminal validates them as v3 stock.
func _v3_shop() -> void:
	if not v3_ammo(): return
	var seen: Array = []
	for offer in s.offers:
		if str(offer.get("type", "")) == "part" or not Ammo.AMMO.has(str(offer.get("id", ""))): continue
		if bool(offer.get("v3", false)):
			seen.append(str(offer.id)); continue
		var card := _v3_round(str(offer.id))
		if offer.get("rounds") is Array:
			offer.rounds = offer.rounds.map(func(r): return _v3_round(str(r)))
			card = str(offer.rounds.front())
			var names := PackedStringArray()
			for r in offer.rounds:
				if not names.has(str(Ammo.AMMO[r].name)): names.append(str(Ammo.AMMO[r].name))
			if offer.has("title"): offer.title = "·".join(names)
			if offer.has("purpose"): offer.purpose = Ammo.AmmoV3.note(card, Ammo.AMMO)
		elif seen.has(card):
			for other in Ammo.AmmoV3.POOL:
				if not seen.has(other): card = other; break
		offer.id = card
		offer.v3 = true
		seen.append(card)

func _stock_build_supply() -> void:
	if early_terminal_open or not _supports_flow():return
	var pool:Array=Content.ammo_pool(node(),int(s.get("discovery_version",0)))
	var offer:Dictionary=BuildSupply.shop_offer(s,model.s,node(),pool,Ammo)
	if offer.is_empty() or s.offers.any(func(existing):return existing.id==offer.id):return
	var index:int=BuildSupply.slot(s.offers)
	if index<0:return
	offer.price=charge(24 if Ammo.grade(offer.id)==1 else 12)
	_put_offer(index,offer)

## 탄환 v3: the opening package is a v3 pair with its partner card (ammo_v3.gd package).
## 탄환 v3 관문 정리 (ammo_v3 7): every gate candidate, then the six-card cut (gate_upgrades.gd curate).
func gate_options() -> Array:
	return preload("res://redesign/gate_upgrades.gd").curate(model.s, super.gate_options()) if model != null else super.gate_options()

func opening_ammo_package(id: String) -> Array:
	if v3_ammo(): return Ammo.AmmoV3.package(id, Ammo.AMMO)
	return super.opening_ammo_package(id)

func boss_ammo_options() -> Array:
	var options:Array=super.boss_ammo_options()
	if int(s.get("build_supply_version",0))!=BuildSupply.VERSION:return options
	return BuildSupply.reward_options(s,model.s,node(),Content.ammo_pool(node(),int(s.get("discovery_version",0))),options,Ammo)

func _stock_late_responses() -> void:
	for offer in LateResponses.offers(self,node()):
		if offer.type == "part":
			var existing: int = s.offers.find_custom(func(item):return item.type=="part" and item.id==offer.id)
			_put_offer(existing if existing>=0 else mini(1,s.offers.size()),offer)
		else:
			_put_offer(mini(2,s.offers.size()) if field_shop_active() else 0,offer)

func field_shop_purchased() -> bool:
	if early_terminal_open and int(model.s.get("mixed_start_version", 0)) > 0:
		return s.offers.any(func(offer): return offer.sold)
	return super.field_shop_purchased()

func _supports_flow() -> bool:
	return magazine_enabled() and modern_places() and int(s.get("fire_control_version", 0)) == Model.FireHeatTrial.CAMPAIGN_VERSION

func _begin_combat(selected: Dictionary) -> void:
	if _supports_flow() and int(s.get("map_version",0))>=6:s.build_supply_version=BuildSupply.VERSION
	if _supports_flow():
		model.s.draw_shuffle_version = Model.Reserve.SHUFFLE_VERSION
		model.s.recycle_version = Model.Reserve.RECYCLE_VERSION
	_enable_ammo_supply()
	_enable_engine_transfer()
	super._begin_combat(selected)
	# 특수탄 손패 장전: the opening magazine holds basic rounds; the run's specials form the pile.
	if Model.SpecialHand.enabled(model.s):
		# 손패 빌드 v2: the cards a magazine takes grow with the region (special_hand.gd inserts).
		model.s.hand_region = int(s.get("region", 0))
		model.s.hand_bonus = 0
		Model.SpecialHand.begin(model.s)

## 특수탄 손패 장전 (docs/direction/special-hand-loading.md, 1단계): turned on by the title's new-run
## flow, not by start() — runs started directly in code keep automatic loading. The bag carries
## START_HAND_BASICS basic rounds (the specials no longer fill the magazine); the special pile does
## not count toward the carry limit (model.deck_limit).
const START_HAND_BASICS := 14
func enable_special_hand(ammo_v3: bool = true) -> void:
	if not magazine_enabled(): return
	prepare_hand_bag(model.s, ammo_v3)

## The combat state of a new hand-loading run: the version and the basic rounds it carries. Static so
## checks that build reference runs can apply exactly what the title flow applies.
static func prepare_hand_bag(state: Dictionary, ammo_v3: bool = true) -> void:
	state.special_hand_version = Model.SpecialHand.VERSION
	# 탄환 v3 (2026-11-28 정식, ammo_v3.gd): the eight v3 cards; the gun's starting specials give way
	# to the gun's v3 starters (ammo_v3.gd GUN_STARTERS; 리벳 관통 2 · 전격 · 소이 · 증폭 2 · 연타 · 감속).
	if ammo_v3:
		state.ammo_v3 = Ammo.AmmoV3.VERSION
		state.deck = Ammo.AmmoV3.starting_deck(state.deck, Ammo.AMMO, str(state.get("gun", "")))
	var basics: int = state.deck.filter(func(id): return Model.SpecialHand.is_basic(str(id))).size()
	for i in range(maxi(0, START_HAND_BASICS - basics)): state.deck.append("basic_p2")

func special_hand_enabled() -> bool:
	return Model.SpecialHand.enabled(model.s)

func _uses_patrol_identity(selected: Dictionary) -> bool:
	return _supports_flow() and int(s.get("roster_version", 1)) >= Content.Rhythm.VERSION \
		and Model.MagazineBuild.vitality(model.s) and PatrolHealth.early_patrol(selected)

func _flow_state() -> Dictionary:
	return {"version": FLOW_VERSION, "opening": opening, "early_used": early_terminal_used,
		"early_open": early_terminal_open, "receipt": payout.duplicate(true)}

func _set_midgame_stock(_part_slot: int, _bundle_slot: int) -> void:
	# Map 5 moves upgrades to the workshop. Keep the base acquisition rows;
	# older maps retain their paid upgrade alongside the new part.
	var upgrade := _upgrade_candidate()
	var field: bool = s.get("field_shop", false)
	if not bundle_bought: _put_offer(1 if field else 2, _response_bundle())
	if not upgrade.is_empty():
		_put_offer(2 if field else 0, {"id": upgrade, "type": "part", "upgrade": true,
			"price": charge(PART_UPGRADE_PRICE), "purpose": PartTuning.SHOP_UPGRADES[upgrade], "sold": false})

func _upgrade_candidate() -> String:
	return "" if place_roles() else super._upgrade_candidate()

func _buy_upgrade(offer: Dictionary) -> bool:
	return false if place_roles() else super._buy_upgrade(offer)

func save(path: String = SAVE) -> Error:
	if credit_rewards: s[FLOW_KEY] = _flow_state()
	return super.save(path)

func restore_state(data: Dictionary) -> bool:
	if not data.get("campaign") is Dictionary: return false
	if data.campaign.has("build_supply_version") and not _whole(data.campaign.build_supply_version,0,BuildSupply.VERSION):return false
	var stored: Variant = data.campaign.get(FLOW_KEY, {})
	if not _valid_flow_state(stored): return false
	# Offers have no gameplay use after leaving a shop. Older flow saves retained
	# them across region changes, where the previous region's prices become invalid.
	var previous_offers: Variant = data.campaign.get("offers", [])
	if data.campaign.get("phase") != "shop" and previous_offers is Array and not previous_offers.is_empty():
		data = data.duplicate(true)
		data.campaign.offers = []
	if not super.restore_state(data): return false
	_enable_ammo_growth()
	if place_roles() and s.phase == "shop":
		# Do not reroll stock or undo a paid transaction while loading an existing
		# map-5 terminal. Replace only the unpurchased service, retaining row
		# indices used by acquisition-price validation.
		for index in range(s.offers.size()):
			if not s.offers[index].get("upgrade", false) or s.offers[index].sold: continue
			if s.get("field_shop", false):
				s.offers.remove_at(index)
				break # The old field service was always appended at row 2.
			var base: Array = Content.offers(node(), int(s.seed), int(s.shop_revision), str(s.gun), _offer_owned(),
				s.get("shop_seen_parts", []), s.get("shop_seen_ammo", []), s.equipped_parts,
				int(s.discovery_version), int(s.focus_build_version), model.s)
			var ammo: Dictionary = base.filter(func(offer): return offer.type == "ammo").front().duplicate(true)
			ammo.price = charge(int(ammo.price))
			s.offers[index] = ammo
	credit_rewards = _supports_flow()
	if not credit_rewards: return stored.is_empty()
	if not stored.is_empty():
		opening = int(stored.opening)
		early_terminal_used = stored.early_used
		early_terminal_open = stored.early_open
		payout = stored.receipt.duplicate(true)
	else:
		# A completed old reward is already in its wallet. Only the pending
		# ordinary victory gets the new receipt, before the next atomic save.
		opening = Opening.FIRST_FIGHT if int(s.clears) == 0 or (int(s.clears) == 1 and int(s.opening_reward_step) == 1) else Opening.COMPLETE
		early_terminal_open = false
		early_terminal_used = int(s.region) > 0 or int(s.clears) >= TERMINAL_WINS
		payout = {}
		if s.phase == "reward" and _regular_battle():
			for event in s.log:
				if event.action == "combat_payout" and int(event.region) == int(s.region) and int(event.floor) == int(s.floor):
					payout = event.detail.duplicate(true)
			if payout.is_empty(): _migrate_pending_credit()
	return true

func _enable_ammo_growth() -> void:
	# A validated current run gains the new service without rerolling any round,
	# stock, draw order or combat state. Historical non-magazine saves stay old.
	if Ammo.PartsV3.enabled(model.s) and magazine_enabled():
		s.ammo_growth_version = Ammo.Growth.VERSION
		model.s.ammo_growth_version = Ammo.Growth.VERSION

func _enable_engine_transfer() -> void:
	if int(s.get("map_version",0))>=6 and _supports_flow() and Ammo.PartsV3.enabled(model.s) and Model.Engines.transfer_variant_for_qa!=0:
		model.s.engine_transfer_version=Model.Engines.TRANSFER_VERSION

func _enable_ammo_supply() -> void:
	# Loading never changes a pending reward, rolled shop, owned round or clip.
	# Old runs opt in on their next encounter; new runs opt in at departure.
	if not Ammo.Supply.legacy_for_qa and int(s.get("map_version",0))>=6 and _supports_flow() and Ammo.Growth.enabled(model.s):
		model.s.ammo_supply_version=Ammo.Supply.VERSION

func _migrate_pending_credit() -> void:
	# Old reward saves normalized their physical zones. Recover the expenditure
	# from the finished encounter before using the approved settlement calculation.
	var spent: Array = []
	var resupplies := 0
	for event in encounter_report_state().history:
		var detail: Dictionary = event.get("detail", {})
		if event.action == "fire":
			for shot in detail.get("results", []):
				if Ammo.AMMO.has(shot.get("id")):
					spent.append(shot.id)
					if Ammo.is_temporary(shot.id): spent.append(shot.id)
		elif event.action == "eject" and not detail.get("moved", false):
			spent.append_array(detail.get("rounds", []))
		elif event.action == "reload" and detail.get("emergency", false):
			resupplies += 1
	var original: Array = model.s.discard
	var original_uses := int(model.s.get("emergency_uses", 0))
	model.s.discard = spent
	model.s.emergency_uses = resupplies
	_pay_combat_credit()
	model.s.discard = original
	model.s.emergency_uses = original_uses

func leave() -> bool:
	var left := super.leave()
	if left: s.offers = []
	return left

func _valid_flow_state(state: Variant) -> bool:
	if not state is Dictionary: return false
	if state.is_empty(): return true
	if state.get("version") != FLOW_VERSION or not _whole(state.get("opening"), Opening.FIRST_FIGHT, Opening.COMPLETE): return false
	if not state.get("early_used") is bool or not state.get("early_open") is bool or not state.get("receipt") is Dictionary: return false
	var receipt: Dictionary = state.receipt
	if receipt.is_empty(): return true
	for key in ["used", "target", "emergency_count", "efficiency", "deduction", "base", "intercept", "route", "total"]:
		if not _whole(receipt.get(key), 0, 1000000): return false
	return receipt.get("emergency") is bool

func _saved_early_terminal(state: Dictionary) -> bool:
	return state.get("phase") == "shop" and state.get(FLOW_KEY, {}).get("early_open", false)

func _saved_map_terminal(state: Dictionary) -> bool:
	return _saved_early_terminal(state) or super._saved_map_terminal(state)

func _saved_midgame_stock_region(state: Dictionary) -> bool:
	# Six-region maps inserted the patrol district at raw ID5, between the
	# foundry and garden. Its real stock uses the same response bundles.
	return int(state.region) in [1, 2] or (int(state.get("map_version", 1)) >= 6 and int(state.region) == 5)

func _valid_saved_terminal(state: Dictionary, combat: Dictionary) -> bool:
	if state.get("field_shop",false) and state.offers.any(func(offer):return BuildSupply.tagged(offer)):
		if not BuildSupply.eligible(state,combat) or state.offers.is_empty() or state.offers.size()>3:return false
		var seen:Array=[];var bought:=0
		for offer in state.offers:
			if seen.has(offer.id):return false
			seen.append(offer.id);bought+=int(offer.sold)
			if offer.type=="ammo":
				if not _valid_saved_ammo_offer(state,offer):return false
			elif LateResponses.tagged(offer):
				if not LateResponses.valid(state,combat,offer):return false
			elif offer.type!="part" or Ammo.DRIVE_PARTS.has(offer.id) or Ammo.part_grade(offer.id,combat) not in [0,1] \
				or int(offer.price)!=_stock_price(state,Economy.FIELD_COMMON_PRICE if Ammo.part_grade(offer.id,combat)==0 else 30):return false
		return bought<=1
	if state.get("field_shop",false) and state.offers.any(func(offer):return LateResponses.tagged(offer)):
		if not LateResponses.supported(state,combat) or state.offers.is_empty() or state.offers.size()>3: return false
		var ids: Array = []
		var sold := 0
		for offer in state.offers:
			if ids.has(offer.id): return false
			ids.append(offer.id); sold += int(offer.sold)
			if LateResponses.tagged(offer):
				if not LateResponses.valid(state,combat,offer): return false
			elif offer.type != "part" or Ammo.DRIVE_PARTS.has(offer.id) or Ammo.part_grade(offer.id,combat) not in [0,1] \
				or int(offer.price) != _stock_price(state,Economy.FIELD_COMMON_PRICE if Ammo.part_grade(offer.id,combat)==0 else 30): return false
		return sold<=1
	if _saved_early_terminal(state):
		return (int(state.region) == 0 and int(state.clears) >= TERMINAL_WINS and not state.get("field_shop", false)
			and state.get(FLOW_KEY, {}).get("early_used", false) and not state.offers.is_empty() and state.offers.size() <= 3)
	if _saved_midgame_stock_region(state) and state.offers.any(func(offer): return offer.get("upgrade", false) or offer.has("replace_basics")):
		return state.offers.size() in [2, 3] and state.offers.filter(func(offer): return offer.sold).size() <= 1
	return super._valid_saved_terminal(state, combat)

func _valid_saved_part_offer(state: Dictionary, offer: Dictionary, index: int) -> bool:
	if offer.get("shop_part", false):
		return (Ammo.PARTS.has(offer.id) and not Ammo.DRIVE_PARTS.has(offer.id) and Ammo.accepts_part(str(state.gun), str(offer.id))
			and int(offer.price) in [_stock_price(state, Economy.FIELD_COMMON_PRICE), _stock_price(state, 30)])
	if LateResponses.tagged(offer): return LateResponses.valid(state,state,offer)
	if offer.get("upgrade", false):
		return (int(state.region) in [1, 2] and PartTuning.SHOP_UPGRADES.has(offer.id)
			and int(offer.price) == _stock_price(state, PART_UPGRADE_PRICE))
	if _saved_early_terminal(state):
		return (not offer.has("intro_discount") and Ammo.PARTS.has(offer.id) and Ammo.part_grade(offer.id) == 0
			and Ammo.accepts_part(state.gun, offer.id) and int(offer.price) == 18)
	return super._valid_saved_part_offer(state, offer, index)

func _valid_saved_ammo_offer(state: Dictionary, offer: Dictionary) -> bool:
	# 탄환 v3 stock: v3 cards (bundles of v3 cards) at a stocked price.
	if bool(offer.get("v3", false)):
		var rounds: Array = offer.get("rounds", [offer.get("id", "")]) if offer.get("rounds", []) is Array else []
		return not rounds.is_empty() and rounds.all(func(r): return Ammo.AMMO.has(str(r)) and not Ammo.AmmoV3.family(str(r), Ammo.AMMO).is_empty()) \
			and Ammo.AMMO.has(str(offer.get("id", ""))) and (offer.get("price") is int or offer.get("price") is float) and int(offer.price) > 0
	if BuildSupply.tagged(offer):
		return BuildSupply.valid(state,offer,Ammo) and int(offer.price)==_stock_price(state,24 if Ammo.grade(offer.id)==1 else 12)
	if LateResponses.tagged(offer): return LateResponses.valid(state,state,offer)
	if _saved_early_terminal(state):
		return not offer.has("rounds") and offer.id in ["pierce_p2", "cool"] and int(offer.price) == 14
	if offer.has("replace_basics") and _saved_midgame_stock_region(state):
		if offer.replace_basics != 2 or not offer.get("rounds") is Array or offer.rounds.size() != 2: return false
		var rounds: Array = offer.rounds
		var valid := rounds in [["disrupt", "bypass"], ["bypass", "vent"], ["pierce_p2", "vent"], ["bore", "arc"], ["vent", "bore"], ["bore", "vent"], ["arc_c", "vent"]]
		return (valid and offer.id == rounds.front() and offer.get("title") is String and offer.get("purpose") is String
			and int(offer.price) == _stock_price(state, ADVANCED_BUNDLE_PRICE if rounds.front() == "arc_c" else BUNDLE_PRICE))
	return super._valid_saved_ammo_offer(state, offer)
