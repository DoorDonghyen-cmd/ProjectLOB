extends RefCounted
## Public upcoming-formation intel. Stock is fixed until leaving this terminal;
## loading an existing shop never replaces a purchased or unpurchased offer.
const Ammo = preload("res://redesign/content.gd")
const Prior = preload("res://redesign/samples/opening_build/late_shop_stock.gd")
const VERSION := 2
const AMMO_PRICE := 24
const LEGACY_ROUNDS := {"locked":"pierce_p1_g1", "shields":"arc_g1", "armor":"shatter_g1", "pressure":"disrupt_g1", "crowd":"vent_g1"}
## A late counter keeps an attack role. Persistent status rounds remain in the
## ordinary pool; do not repeatedly dilute the main deck with zero-damage stock.
const ROUNDS := {"locked":"pierce_p1_g1", "shields":"arc_g1", "armor":"pierce_p1_g1", "pressure":"bypass_g1", "crowd":"vent_g1"}
const PARTS := {"locked":["radiator","breaker"], "shields":["breaker","radiator"], "armor":["coil","rammer","radiator"], "pressure":["radiator","rammer"], "crowd":["reload_vent","radiator"]}
const LABELS := {"locked":"관통 차폐", "shields":"다층 차폐", "armor":"중장갑", "pressure":"발사체 대응", "crowd":"연속 사격"}

static func supported(state: Dictionary, combat: Dictionary) -> bool:
	return int(state.get("map_version",0)) >= 6 and int(state.get("region",-1)) in [2,3,4] and Ammo.Growth.enabled(combat)

static func selection(run, shop: Dictionary) -> Dictionary:
	if not supported(run.s,run.model.s): return {}
	var selected: Dictionary = {}
	var nodes: Array = run.current_nodes()
	var frontier: Dictionary = shop
	if shop.is_empty() and int(run.s.floor)==0:
		frontier = {"next":nodes.filter(func(room):return int(room.floor)==1).map(func(room):return room.id)}
	for room in Prior._next_fights(nodes,frontier):
		var pack: Dictionary = run.preview_encounter_formation(room,2 if room.route == "duct" else int(run.s.pressure))
		var threat: Dictionary = Prior._threat(pack.active + pack.reserve)
		if selected.is_empty() or int(threat.score) > int(selected.score):
			selected = {"role":threat.role,"score":threat.score,"floor":int(room.floor),"node":int(room.id)}
	if not selected.is_empty(): selected.intel = "%d층 · %s" % [selected.floor,LABELS[selected.role]]
	return selected

static func part_candidates(run, selected: Dictionary) -> Array:
	if selected.is_empty(): return []
	return PARTS[selected.role].filter(func(id):
		return Ammo.accepts_part(str(run.s.gun),id) and (id != "coil" or Ammo.has_incendiary_round(run.model.s)) \
			and (id != "rammer" or run.model.s.deck.any(func(round_id):return Ammo.source_id(round_id) in ["disrupt","push"])))

static func offers(run, shop: Dictionary) -> Array:
	var selected := selection(run,shop)
	if selected.is_empty(): return []
	var result: Array = []
	for id in part_candidates(run,selected):
		if run.s.parts.has(id): continue
		var base: int = run.field_part_price(id) if run.field_shop_active() else 30
		result.append({"id":id,"type":"part","price":run.charge(base),"sold":false,"response_stock_version":VERSION,"response_role":selected.role,"intel":selected.intel})
		break
	result.append({"id":ROUNDS[selected.role],"type":"ammo","price":run.charge(AMMO_PRICE),"sold":false,"response_stock_version":VERSION,"response_role":selected.role,"intel":selected.intel})
	return result

static func tagged(offer: Dictionary) -> bool:
	return offer.has("response_stock_version")

static func valid(state: Dictionary, combat: Dictionary, offer: Dictionary) -> bool:
	if not supported(state,combat): return false
	var version: Variant = offer.get("response_stock_version")
	# JSON reads whole numbers as floats; numeric comparisons accept the same
	# supported versions without accepting bools, fractions or future versions.
	if not (version is int or version is float) or (version!=1 and version!=VERSION): return false
	var role: Variant = offer.get("response_role")
	if not role is String or not ROUNDS.has(role) or not offer.get("intel") is String: return false
	if offer.get("intro_discount",false) or offer.has("upgrade") or offer.has("rounds") or offer.has("replace_basics"): return false
	var base := AMMO_PRICE
	if offer.type == "ammo":
		var rounds: Dictionary = LEGACY_ROUNDS if version==1 else ROUNDS
		if offer.id != rounds[role]: return false
	elif offer.type == "part":
		if not PARTS[role].has(offer.id) or not Ammo.accepts_part(str(state.gun),offer.id): return false
		var grade := Ammo.PartsV3.grade(offer.id,Ammo.part_grade(offer.id))
		base = (18 if grade == 0 else 30) if state.get("field_shop",false) else 30
	else: return false
	var level: int = int(state.difficulty) if preload("res://redesign/ascension.gd").enabled(state) else 0
	return offer.price == preload("res://redesign/ascension.gd").price(base,level)
