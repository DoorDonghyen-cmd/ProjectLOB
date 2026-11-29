extends "res://tests/recycle_spending_journey.gd"
## Audit actual available goods/works, plus one real field-part replacement.
## Uses the existing public policy; no changes to production prices/content.
var opportunities: Array = []
var field_pick_done := false

func part_replacements(c, id: String) -> Array:
	var result: Array = []
	for old in c.equipped_parts():
		var candidate: Array = c.equipped_parts()
		candidate.erase(old)
		candidate.append(id)
		if Live.Ammo.valid_part_set(str(c.s.gun), candidate, c.model.s): result.append(old)
	return result

func shop_snapshot(c) -> Dictionary:
	var entries: Array = []
	for index in range(c.s.offers.size()):
		var offer: Dictionary = c.s.offers[index]
		var item: Dictionary = offer.duplicate(true)
		item.index = index
		item.affordable = int(c.s.credits) >= int(offer.price)
		if offer.type == "part":
			item.name = Live.Ammo.PARTS[offer.id].name
			item.replacements = part_replacements(c, str(offer.id))
			item.owned = c.s.parts.has(offer.id)
		elif offer.has("rounds"):
			item.exchange_sources = c.shop_bundle_sources(offer)
		else:
			item.replace = spare(c, str(offer.id))
			item.can_acquire = c.can_acquire_ammo(str(offer.id), str(item.replace))
		entries.append(item)
	return {"region": int(c.s.region) + 1, "floor": int(c.s.floor), "node": c.s.node, "field": c.field_shop_active(),
		"credits": c.s.credits, "offers": entries, "tools": c.s.tools.duplicate(), "tool_stock": c.tool_shelf().duplicate(),
		"tool_block": c.tool_purchase_block(), "boss_supplies": c.boss_supply_options(), "parts": c.equipped_parts(),
		"deck_size": c.model.s.deck.size(), "capacity": c.model.deck_limit(),
		"replaceable_basics": c.replaceable_basics(), "seen_parts": c.s.get("shop_seen_parts", []).duplicate()}

func shop_step(c) -> bool:
	opportunities.append({"kind": "shop", "state": shop_snapshot(c)})
	var requested := OS.get_environment("QA_FIELD_PICK")
	if not field_pick_done and not requested.is_empty() and c.field_shop_active():
		var index: int = c.s.offers.find_custom(func(offer): return offer.id == requested and not offer.sold)
		if not check(index >= 0, "requested field replacement is actually offered"): return false
		if not purchase(c, index): return false
		field_pick_done = true
		if checkpoint(c, "field_replacement") == null: return false
	return super.shop_step(c)

func workshop_snapshot(c) -> Dictionary:
	var parts: Array = c.workshop_part_options()
	return {"region": int(c.s.region) + 1, "floor": int(c.s.floor), "credits": c.s.credits,
		"works": c.workshop_works(), "next_price": c.workshop_work_price(), "open": c.workshop_open(),
		"part_upgrades": parts, "drive_growth": c.can_grow_drive(), "ammo": c.workshop_ammo_options(),
		"compress": c.compressible_ids(), "bag": c.can_grow_bag(), "deck_size": c.model.s.deck.size(),
		"minimum_deck": c.minimum_deck(), "deck": c.model.s.deck.duplicate(),
		"upgraded": c.model.s.get("shop_upgraded_parts", []).duplicate(),
		"striker_upgraded": Live.PartTuning.StrikerUpgrade.upgraded(c.model.s)}

func workshop_step(c) -> bool:
	var path := output.path_join("workshop_entry_r%d.json" % (int(c.s.region) + 1))
	if not check(c.save(path) == OK, "save actual workshop before free work"): return false
	var free_index: int = works.size()
	opportunities.append({"kind": "workshop_before", "state": workshop_snapshot(c)})
	var ok := super.workshop_step(c)
	var copy := Live.new()
	if not check(copy.restore(path), "workshop audit clone restores"): return false
	var free: Dictionary = works[free_index].detail
	if not check(copy.resolve(free.choice, free.id, free.removed), "audit clone applies the same actual free work"): return false
	opportunities.append({"kind": "workshop_after_free", "state": workshop_snapshot(copy)})
	return ok

func journey(c, stop_region: int) -> Dictionary:
	var result: Dictionary = await super.journey(c, stop_region)
	result.opportunities = opportunities.duplicate(true)
	result.field_pick = OS.get_environment("QA_FIELD_PICK")
	return result
