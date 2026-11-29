extends "res://tests/ammo_growth_journey.gd"
## Same earned starts, common workshop stars and public survival policy.
## Late choice: keep / one counter-part swap per region / response rounds.
const Responses = preload("res://redesign/late_response_stock.gd")
var swapped_regions: Array = []

func response_limit(_c, _desired: String) -> int:
	return 2

func workshop_step(c) -> bool:
	var requested := growth_arm
	growth_arm = "parts"
	var accepted: bool = super.workshop_step(c)
	growth_arm = requested
	return accepted

func outgoing_part(c, incoming: String) -> String:
	for id in ["opening","afterburner","third_striker","sequencer","magazine_tail","capacitor","lens"] + c.equipped_parts():
		if not c.equipped_parts().has(id) or Live.Ammo.DRIVE_PARTS.has(id) or id == incoming: continue
		var proposed: Array = c.equipped_parts().duplicate()
		proposed.erase(id); proposed.append(incoming)
		if Live.Ammo.valid_part_set(str(c.s.gun),proposed,c.model.s): return str(id)
	return ""

func response_replacement(c, incoming: String) -> String:
	var choices: Array = c.replaceable_ammo().filter(func(id):return Live.Ammo.Growth.level(id,Live.Ammo.AMMO)==0 and not Live.Ammo.is_compressed(id))
	choices.sort_custom(func(a,b):
		var af := Live.Ammo.source_id(a); var bf := Live.Ammo.source_id(b)
		var ap := 0 if af == Live.Ammo.source_id(incoming) else 1 if af == "basic" else 2 if c.model.s.deck.count(a)>1 else 3
		var bp := 0 if bf == Live.Ammo.source_id(incoming) else 1 if bf == "basic" else 2 if c.model.s.deck.count(b)>1 else 3
		if ap!=bp:return ap<bp
		return int(Live.Ammo.AMMO[a].dmg)<int(Live.Ammo.AMMO[b].dmg) if Live.Ammo.AMMO[a].dmg!=Live.Ammo.AMMO[b].dmg else str(a)<str(b))
	for id in choices:
		if c.can_acquire_ammo(incoming,id): return str(id)
	return ""

func shop_step(c) -> bool:
	if c.region_number()<4: return super.shop_step(c)
	var before := int(c.s.credits)
	var selected: Dictionary = Responses.selection(c,c.node())
	var offers: Array = c.s.offers.duplicate(true)
	var transactions_before := transactions.size()
	if growth_arm == "parts" and not swapped_regions.has(c.region_number()):
		for id in Responses.part_candidates(c,selected):
			if c.is_equipped(id): break
			var outgoing := outgoing_part(c,id)
			if outgoing.is_empty(): continue
			if not c.s.parts.has(id):
				var index: int = c.s.offers.find_custom(func(o):return o.type=="part" and o.id==id and not o.sold)
				if index<0 or int(c.s.credits)-int(c.s.offers[index].price)<reserve(c): continue
				var money := int(c.s.credits)
				if c.has_method("buy_part_and_replace"):
					if not check(c.buy(index,outgoing),"buy and mount real offered counter-part"): return false
				else:
					if not check(c.buy(index),"buy real offered counter-part"): return false
					if c.is_equipped(id) and not check(c.equip(id),"move auto-equipped part to selected slot"): return false
				receipt(c,"counter_part",money,{"id":id,"outgoing":outgoing,"role":selected.role})
			if not c.is_equipped(id) and not check(c.replace_part(outgoing,id),"mount owned counter-part in place of damage part"): return false
			swapped_regions.append(c.region_number())
			break
	elif growth_arm == "ammo":
		var desired: String = Responses.ROUNDS.get(selected.get("role",""),"")
		var ready: int = c.model.s.deck.filter(func(id):return Live.Ammo.source_id(id)==Live.Ammo.source_id(desired) and (Live.Ammo.Growth.level(id,Live.Ammo.AMMO)>0 or Live.Ammo.is_compressed(id))).size() if not desired.is_empty() else 2
		if ready<response_limit(c,desired):
			var index: int = c.s.offers.find_custom(func(o):return o.type=="ammo" and not o.sold and Live.Ammo.source_id(o.id)==Live.Ammo.source_id(desired) and not o.has("rounds"))
			if index>=0 and int(c.s.credits)-int(c.s.offers[index].price)>=reserve(c):
				var incoming: String = c.s.offers[index].id
				var removed := response_replacement(c,incoming)
				if not removed.is_empty():
					var money := int(c.s.credits)
					if not check(c.buy(index,removed),"buy and exchange actual response round"): return false
					receipt(c,"counter_ammo",money,{"id":incoming,"removed":removed,"role":selected.role})
	# Same conditional tools/preparations for all branches, never buy to empty a wallet.
	var shelf: Dictionary = c.tool_shelf()
	if not shelf.is_empty() and not c.s.tools.has(shelf.id) and c.tool_purchase_block().is_empty() and int(c.s.credits)-int(shelf.price)>=RESERVE:
		var money := int(c.s.credits)
		if not check(c.buy_tool(),"common useful tool"): return false
		receipt(c,"tool_purchase",money,shelf)
	for kit in c.boss_supply_options():
		var useful: bool = (kit.id=="shield" and family_count(c,"pierce")+family_count(c,"bypass")<4) or (kit.id=="heat" and family_count(c,"cool")+family_count(c,"vent")<2)
		if useful and c.can_buy_boss_supply(kit.id) and int(c.s.credits)-int(kit.price)>=RESERVE:
			var money := int(c.s.credits)
			if not check(c.buy_boss_supply(kit.id),"common conditional preparation"): return false
			receipt(c,"boss_preparation",money,kit); break
	audits.append({"kind":"late_choice","region":c.region_number(),"floor":c.s.floor,"node":c.s.node,"credits_before":before,"credits_after":c.s.credits,"role":selected,"offers":offers,"decision_count":transactions.size()-transactions_before,"parts":c.equipped_parts(),"deck":c.model.s.deck.duplicate()})
	return check(c.leave(),"late terminal exit")
