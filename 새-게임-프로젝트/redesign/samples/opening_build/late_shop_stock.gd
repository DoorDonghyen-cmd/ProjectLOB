extends RefCounted

const Ammo = preload("res://redesign/content.gd")
const Noble = preload("res://redesign/noble_house.gd")
const PART_PRICE := 30
const BUNDLE_PRICE := 30
const ADVANCED_PRICE := 36

static func for_shop(run, shop: Dictionary) -> Array:
	var stock := _selection(run, shop)
	if stock.is_empty(): return []
	var offers := []
	for id in stock.parts:
		if run.s.parts.has(id) or not _fitting_part(run, id): continue
		offers.append({"id": id, "type": "part", "price": run.charge(PART_PRICE), "sold": false, "intel": stock.intel})
		break
	var rounds: Array = stock.rounds
	offers.append({"id": rounds.front(), "type": "ammo", "title": stock.title, "rounds": rounds,
		"price": run.charge(ADVANCED_PRICE if Ammo.is_compressed(rounds.front()) else BUNDLE_PRICE),
		"sold": false, "replace_basics": rounds.size(), "intel": stock.intel,
		"purpose": " · ".join(rounds.map(func(id): return str(Ammo.AMMO[id].name)))})
	return offers

static func owned_part(run, shop: Dictionary) -> String:
	for id in _selection(run, shop).get("parts", []):
		if run.s.parts.has(id) and not run.is_equipped(id) and _fitting_part(run, id): return id
	return ""

static func _fitting_part(run, id: String) -> bool:
	return Ammo.accepts_part(str(run.s.gun), id) and (id != "igniter" or Ammo.has_incendiary_round(run.model.s))

static func valid_bundle(offer: Dictionary) -> bool:
	if not offer.get("rounds") is Array or offer.rounds.size() != 2 or offer.id != offer.rounds.front(): return false
	if not offer.get("title") is String or not offer.get("purpose") is String or not offer.get("intel") is String: return false
	for role in ["locked", "shields", "armor", "pressure", "crowd"]:
		if _stock_for(role, []).rounds == offer.rounds: return true
	return _stock_for("shields", ["arc_c"]).rounds == offer.rounds

static func _selection(run, shop: Dictionary) -> Dictionary:
	var targets := _next_fights(run.current_nodes(), shop)
	if targets.is_empty(): return {}
	var selected := {}
	for room in targets:
		var pressure: int = 2 if room.route == "duct" else int(run.s.pressure)
		var difficulty: int = 0 if run.Ascension.enabled(run.s) else int(run.s.difficulty)
		var pack: Dictionary = run.Content.encounter_pack(room, int(run.s.seed), str(run.s.gun), difficulty,
			pressure, int(run.s.get("roster_version", 1)), int(run.s.get("combat_revision", 0)))
		var threat := _threat(pack.active + pack.reserve)
		if selected.is_empty() or int(threat.score) > int(selected.threat.score):
			selected = {"room": room, "threat": threat}
	var room: Dictionary = selected.room
	var role: String = selected.threat.role
	var stock := _stock_for(role, run.model.s.deck)
	stock.intel = "%d층 %s" % [int(room.floor), stock.hint]
	return stock

static func _next_fights(nodes: Array, shop: Dictionary) -> Array:
	var frontier: Array = shop.get("next", []).duplicate()
	var seen := {}
	while not frontier.is_empty():
		var fights := []
		var following := []
		for room in nodes:
			if not frontier.has(room.id) or seen.has(room.id): continue
			seen[room.id] = true
			if room.kind in ["combat", "boss"]:
				fights.append(room)
			else:
				following.append_array(room.next)
		if not fights.is_empty(): return fights
		frontier = following
	return []

static func _threat(enemies: Array) -> Dictionary:
	var locked := 0
	var shields := 0
	var armored := 0
	var shooters := 0
	for enemy in enemies:
		locked += int(Noble.shield_rule(enemy) == Noble.PIERCE_ONLY)
		shields += int(enemy.get("barrier", 0))
		armored += int(int(enemy.def) >= 3)
		shooters += int(enemy.has("ranged_phase"))
	if locked > 0: return {"score": 9 + shields, "role": "locked"}
	if shields >= 3: return {"score": 5 + shields, "role": "shields"}
	if armored >= 2: return {"score": 4 + armored, "role": "armor"}
	if shooters > 0: return {"score": 4, "role": "pressure"}
	return {"score": 1, "role": "crowd"}

static func _stock_for(role: String, deck: Array) -> Dictionary:
	match role:
		"locked":
			return {"parts": ["igniter", "executioner"], "rounds": ["pierce_p2_power_c", "bypass"],
				"title": "철갑·우회", "hint": "관통 차폐"}
		"shields":
			var electric := "arc" if deck.has("arc_c") else "arc_c"
			return {"parts": ["breaker", "igniter", "executioner"], "rounds": [electric, "bore_c"],
				"title": "전격·소이", "hint": "다중 차폐"}
		"armor":
			return {"parts": ["igniter", "executioner"], "rounds": ["bore_c", "shatter"],
				"title": "소이·장갑 파쇄", "hint": "중장갑"}
		"pressure":
			return {"parts": ["reload_vent", "rammer"], "rounds": ["bypass", "vent"],
				"title": "우회·방열", "hint": "압력탄"}
		_:
			return {"parts": ["executioner", "reload_vent"], "rounds": ["arc", "vent"],
				"title": "전이·방열", "hint": "밀집 전열"}
