extends "res://tests/response_purchase_journey.gd"
## Current natural acquisitions followed by matched combat-only policy/ablation probes.
const FOCUS := {"single":"pierce", "burst":"precise", "scatter":"arc", "heavy":"bore", "amplifier":"arc", "rewinder":"bore", "deadbolt":"pierce"}
var acquisition := "mixed"
var point_mode := ""
var point_candidates: Array = []
var point_results: Array = []
var qa_model: Variant

func retention(c, id: String) -> int:
	if Live.Ammo.DRIVE_PARTS.has(id): return 1000
	if id in ["opening", "third_striker"]: return 200
	if id in _signature(): return 150
	return super.retention(c, id)

func _signature() -> Array:
	return {"arc":["capacitor","radiator"], "bore":["coil","igniter","radiator"],
		"precise":["duplex","third_striker","breaker"], "pierce":["lens","third_striker","opening"]}.get(FOCUS[gun], [])

func _part_order() -> Array:
	var native: String = Live.Ammo.GUN_ENGINES[gun]
	return [native] + _signature() + ["opening","third_striker","radiator","magazine_tail","capacitor","breaker","support_link"]

func part_choice(c, ids: Array) -> String:
	for id in _part_order() + ids:
		if not ids.has(id) or c.s.parts.has(id): continue
		var proposed: Array = c.equipped_parts().duplicate()
		if proposed.size() >= 5:
			proposed.sort_custom(func(a,b):return retention(c,a)<retention(c,b))
			proposed.remove_at(0)
		proposed.append(id)
		if Live.Ammo.valid_part_set(gun,proposed,c.model.s): return str(id)
	return ""

func spare(c, id: String) -> String:
	var basic: String = c.basic_swap_target(id)
	return basic if not basic.is_empty() else super.spare(c,id)

func _allowed(id: String) -> bool:
	return Live.Ammo.AMMO.has(id) and not Live.Ammo.is_temporary(id) \
		and not (acquisition == "no_copy" and Live.Ammo.Growth.level(id,Live.Ammo.AMMO)>0)

func _round_score(c, id: String) -> int:
	var family: String = Live.Ammo.source_id(id)
	var n: int = family_count(c,family)
	var strength: int = int(Live.Ammo.AMMO[id].dmg) + int(Live.Ammo.AMMO[id].get("value",0))
	if acquisition != "mixed":
		return (1000 if family == FOCUS[gun] else 0) + 40*Live.Ammo.Growth.level(id,Live.Ammo.AMMO) + strength
	return 100 - 25*n + strength + 5*Live.Ammo.Growth.level(id,Live.Ammo.AMMO)

func round_choice(c, options: Array) -> String:
	var choices: Array = options.filter(func(id):return _allowed(str(id)) and c.can_acquire_ammo(str(id),spare(c,str(id))))
	choices.sort_custom(func(a,b):return _round_score(c,a)>_round_score(c,b) if _round_score(c,a)!=_round_score(c,b) else str(a)<str(b))
	return str(choices[0]) if not choices.is_empty() else ""

func shop_step(c) -> bool:
	var offers: Array = c.s.offers.duplicate(true)
	var part: String = part_choice(c,offers.filter(func(o):return o.type=="part" and not o.sold and not o.get("upgrade",false)).map(func(o):return o.id))
	var round_index := -1
	var score := -100000
	for i in range(offers.size()):
		var o: Dictionary = offers[i]
		if o.type!="ammo" or o.sold or o.has("rounds") or not _allowed(o.id): continue
		if int(c.s.credits)-int(o.price)<reserve(c) or not c.can_acquire_ammo(o.id,spare(c,o.id)): continue
		var value: int = _round_score(c,o.id)
		if value>score:score=value;round_index=i
	var part_index: int = offers.find_custom(func(o):return o.type=="part" and o.id==part and not o.sold)
	if part_index>=0 and int(c.s.credits)-int(offers[part_index].price)<reserve(c):part_index=-1
	var chosen: int = round_index if acquisition!="mixed" and round_index>=0 and Live.Ammo.source_id(offers[round_index].id)==FOCUS[gun] else part_index if part_index>=0 else round_index
	var before: int = int(c.s.credits)
	if chosen>=0 and not purchase(c,chosen): return false
	audits.append({"kind":"acquisition_shop","region":c.region_number(),"floor":c.s.floor,
		"offers":offers,"chosen":chosen,"before":before,"after":c.s.credits,"plan":acquisition})
	return check(c.leave(),"natural common-rule shop exit")

func _ammo_choice(c) -> String:
	var ids: Array = c.growable_ammo_ids()
	ids.sort_custom(func(a,b):
		var af: bool = Live.Ammo.source_id(a)==FOCUS[gun]
		var bf: bool = Live.Ammo.source_id(b)==FOCUS[gun]
		if af!=bf:return af
		var al: int = Live.Ammo.Growth.level(a,Live.Ammo.AMMO)
		var bl: int = Live.Ammo.Growth.level(b,Live.Ammo.AMMO)
		if al!=bl:return al>bl if acquisition!="mixed" else al<bl
		return str(a)<str(b))
	for id in ids:
		if int(c.s.credits)-c.ammo_growth_price(id)>=reserve(c):return str(id)
	return ""

func _star_choice(c) -> String:
	for id in _part_order()+c.workshop_part_options():
		if c.workshop_part_options().has(id) and int(c.s.credits)-_star_price(c,id)>=reserve(c):return str(id)
	return ""

func workshop_step(c) -> bool:
	var before: Dictionary = growth_status(c)
	var choices: Array = []
	for step in range(3):
		if not c.workshop_open():break
		var id: String = _star_choice(c) if acquisition=="mixed" else _ammo_choice(c)
		var choice: String = "part_tune" if acquisition=="mixed" else "grow_ammo"
		if id.is_empty():
			id = _ammo_choice(c) if acquisition=="mixed" else _star_choice(c)
			choice = "grow_ammo" if acquisition=="mixed" else "part_tune"
		if id.is_empty():break
		var money: int = int(c.s.credits)
		var price: int = c.ammo_growth_price(id) if choice=="grow_ammo" else _star_price(c,id)
		if not check(c.resolve(choice,id),"actual common-rule workshop investment"):return false
		check(money-int(c.s.credits)==price,"workshop quote paid")
		var detail := {"id":id,"kind":choice,"price":price,"after":growth_status(c)}
		choices.append(detail);receipt(c,"growth_"+choice,money,detail)
	if not c.s.resolved and not check(c.resolve("skip"),"skip unused work"):return false
	audits.append({"kind":"workshop","region":c.region_number(),"floor":c.s.floor,"before":before,"after":growth_status(c),"choices":choices,"reserve":reserve(c)})
	return check(c.leave(),"natural workshop exit")

func fight_step(c) -> bool:
	var region: int = c.region_number()
	var role: String = "boss" if c.node().kind=="boss" else "elite" if c.node().get("elite",false) else "normal"
	var key: String = "%d/%s" % [region,role]
	var wanted: bool = key in ["4/normal","4/boss","5/elite","6/boss"] and not point_candidates.any(func(p):return p.key==key)
	var entry: String = output.path_join("entry_%d_%d_%d.json" % [int(c.s.region),int(c.s.floor),int(c.s.node)])
	var ok: bool = await super.fight_step(c)
	if wanted:point_candidates.append({"key":key,"region":region,"floor":c.s.floor,"role":role,"entry":entry})
	return ok

func _command(m: Model, action: Dictionary) -> bool:
	match str(action.kind):
		"fire":m.s.fire_heat_trial.rounds=int(action.rounds);return m.fire()
		"cool":return m.cool_magazine()
		"reload":return m.reload_magazine()
		"supply":return m.emergency_resupply()
		"eject":return m.eject_magazine_rounds([0])
	return false

func act(m: Model, action: Dictionary) -> bool:
	return _command(m,action) if not point_mode.is_empty() else super.act(m,action)

func pick_action(m: Model) -> Dictionary:
	if point_mode.is_empty() or point_mode=="aware":return super.pick_action(m)
	if m.can_recycle() or m.s.magazine.is_empty():return {"kind":"reload"}
	# Fixed three-card cycle: legality only; do not inspect the cards from a reload.
	if point_mode=="cycle3" and _recent_part_rounds_for(m).size()>=3:
		var reload := Model.new();reload.s=Model.simulation_state(m.s)
		if reload.reload_magazine():return {"kind":"reload"}
	var amount: int = mini(m.s.magazine.size(),int(Model.MagazineTrial.WEAPON_PULSES[m.s.gun])+Model.Roles.pulse_bonus(m.s))
	var trial := Model.new();trial.s=Model.simulation_state(m.s)
	var accepted: bool = _command(trial,{"kind":"fire","rounds":amount})
	# Reads current volley heat only; no target, survival or future-draw selection.
	if accepted and int(m.s.heat)>0 and not trial.s.history.back().detail.get("forced_cooling",{}).is_empty():return {"kind":"cool"}
	return {"kind":"fire","rounds":amount}

func _recent_part_rounds_for(m: Model) -> Array:
	var ids: Array = []
	for i in range(m.s.history.size()-1,-1,-1):
		var h: Dictionary=m.s.history[i]
		if h.action=="load":break
		if h.action=="fire":ids.append_array(h.detail.get("results",[]).map(func(s):return s.id))
	return ids

func _duel(point: Dictionary, policy: String, mask: int) -> Dictionary:
	var c:=Live.new()
	if not check(c.restore(point.entry),"natural point restores"):return {}
	var m:=Model.new();m.s=Model.simulation_state(c.model.s)
	if mask&1:
		for id in ["opening","third_striker"]:
			m.s.equipped_parts.erase(id)
			if m.s.part==id:m.s.part=m.s.equipped_parts[0] if not m.s.equipped_parts.is_empty() else "none"
	if mask&8:
		for id in Live.Ammo.DRIVE_PARTS:
			m.s.equipped_parts.erase(id)
			if m.s.part==id:m.s.part=m.s.equipped_parts[0] if not m.s.equipped_parts.is_empty() else "none"
	if mask&16:m.s.mastery={}
	if mask&32:
		# Combat-only subtraction: preserve physical counts, slot costs and order.
		for zone in ["deck","hand","draw","discard","magazine","plan","plan_load_order","prepared","held_front","magazine_loaded"]:
			if not m.s.get(zone,[]) is Array:continue
			for i in range(m.s.get(zone,[]).size()):
				var id: String=m.s[zone][i]
				m.s[zone][i]=str(Live.Ammo.AMMO[id].get("growth_base",id))
	qa_model.qa_flags=mask
	var saved_cooling: Array=cooling_changes;cooling_changes=[]
	active_campaign=c;battle_model=m;battle_start_turn=int(m.s.turns);point_mode=policy
	var start_turn: int=int(m.s.turns);var start_shots: int=int(m.s.shots)
	var trace: Array=[];var counts: Dictionary={};var min_distance:=10000
	for e in m.s.enemies:
		if int(e.hp)>0:min_distance=mini(min_distance,int(e.distance))
	var direct:=0;var excess:=0;var arc:=0;var transfer:=0
	for step in range(220):
		if m.s.phase not in ["ready","plan"]:break
		var before: String=m.serialized_state()
		var action: Dictionary=pick_action(m)
		check(before==m.serialized_state(),"public policy preserves actual state/RNG")
		var accepted: bool=_command(m,action)
		if not check(accepted,"legal cross-gun point command"):break
		counts[action.kind]=int(counts.get(action.kind,0))+1
		var detail: Dictionary=m.s.history.back().detail
		var results: Array=detail.get("results",[])
		for shot in results:
			direct+=int(shot.get("damage",0))
			var math: Dictionary=shot.get("math",{})
			excess+=maxi(0,int(math.get("delivered",0))-int(math.get("hp_before",0)))
			for hit in shot.get("secondary",[]):
				if hit.kind=="arc":arc+=int(hit.get("damage",0))
				elif hit.kind in ["overflow","relay"]:transfer+=int(hit.get("damage",0))
		var advances: Array=detail.get("advance_events",[])+detail.get("forced_cooling",{}).get("advance_events",[])
		for e in advances:
			if e.kind in ["move","pull"] and e.has("to"):min_distance=mini(min_distance,int(e.to))
		for e in m.s.enemies:
			if int(e.hp)>0:min_distance=mini(min_distance,int(e.distance))
		trace.append({"action":action,"turn":m.s.turns,"heat":m.s.heat,"phase":m.s.phase,
			"fired":results.map(func(s):return s.id),"forced":not detail.get("forced_cooling",{}).is_empty()})
	var value: Dictionary={"point":point,"policy":policy,"mask":mask,"phase":m.s.phase,
		"shots":int(m.s.shots)-start_shots,"turns":int(m.s.turns)-start_turn,"counts":counts,
		"minimum_distance":min_distance,"direct":direct,"excess":excess,"arc_damage":arc,"transfer_damage":transfer,
		"arc_protected":int(m.get("qa_arc_protected")),"cooling_changes":cooling_changes.duplicate(true),"trace":trace,
		"parts":Live.Ammo.equipped_parts(m.s),"deck":m.s.deck.duplicate(),"loss":m.s.get("loss_reason","")}
	point_mode="";active_campaign=null;battle_model=null;cooling_changes=saved_cooling;qa_model.qa_flags=0
	return value

func run() -> void:
	qa_model=load("res://redesign/model.gd")
	qa_model.qa_flags=0
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival")
	OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	output=OS.get_environment("QA_OUTPUT_DIR");gun=OS.get_environment("QA_GUN");seed_value=int(OS.get_environment("QA_SEED"))
	acquisition=OS.get_environment("QA_ACQUISITION");arm="build";growth_arm="mixed";growth_case=gun+"_"+acquisition
	draw_rng.seed=seed_value;draw_mode="stream";draw_seed=str(seed_value)
	var c:=Live.new();c.profile.ascension=1;c.draw_seed_for_replay=_next_draw
	c.start(gun,seed_value,1,"balanced",6,"carrier",true);c.begin_ascension()
	check(c.advance_departure(true),"current natural departure")
	check(int(c.s.map_version)==6 and int(c.s.difficulty)==1,"current map6 ascension1")
	var start: Dictionary=growth_status(c)
	var natural: Dictionary=await journey(c,0)
	check(not rows.any(func(r):return r.used_search),"no hidden draw search in acquisition")
	if acquisition!="no_copy":
		OS.set_environment("QA_COMPARE_NO_TOOLS","1")
		for point in point_candidates:
			for policy in ["routine","cycle3","aware"]:point_results.append(_duel(point,policy,0))
		if not point_candidates.is_empty():
			var deepest: Dictionary=point_candidates.back()
			for mask in range(1,8):
				for policy in ["routine","aware"]:point_results.append(_duel(deepest,policy,mask))
		OS.set_environment("QA_COMPARE_NO_TOOLS","0")
	natural.merge({"source":"fresh current run; no funds/cards granted","start":start,"acquisition":acquisition,
		"focus_family":FOCUS[gun],"seed":seed_value,"draw_seeds":draw_stream,"audits":audits,
		"point_candidates":point_candidates,"point_results":point_results,"checks":checks,"failures":failures,
		"scope":"natural acquired runs; point policies share state/RNG and no tools; masks are QA-only counterfactuals"},true)
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(natural,"  "))
	print("COMMON RULES ",gun,"/",acquisition," seed=",seed_value," completed=",natural.completed," points=",point_candidates.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
