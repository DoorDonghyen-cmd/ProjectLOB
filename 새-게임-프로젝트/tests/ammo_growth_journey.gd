extends "res://tests/ammo_growth_investment.gd"
## Cumulative actual-economy comparison. Workshop strategy is the treatment;
## acquisitions/route/visible-action policy are shared. No funds or cards granted.
const STAR_PRIORITY := ["siege_drive","volley_drive","thermal_drive","third_striker","lens","magazine_tail","coil","support_link","capacitor","opening","cooling_breech","sequencer"]
const RESERVE := 12
var growth_arm := "keep"
var growth_case := ""
var preparing := false
var audits: Array=[]
var battle_model: Model
var shot_stats: Dictionary={}
var draw_rng := RandomNumberGenerator.new()
var draw_stream: Array=[]
var draw_mode := "stream"
var draw_seed := "17"

func _next_draw() -> String:
	var chosen:=draw_seed if draw_mode=="fixed" else str(draw_rng.randi())
	draw_stream.append(chosen)
	return chosen

func growth_status(c) -> Dictionary:
	var result: Dictionary=status(c)
	result.ammo_steps=c.model.s.deck.reduce(func(total,id):return int(total)+Live.Ammo.Growth.level(id,Live.Ammo.AMMO),0)
	result.grown_copies=c.model.s.deck.filter(func(id):return Live.Ammo.Growth.level(id,Live.Ammo.AMMO)>0).size()
	result.star_steps=c.equipped_parts().reduce(func(total,id):return int(total)+Live.Ammo.PartsV3.stars(c.model.s,id),0)
	return result

func reserve(c) -> int:
	var configured:=OS.get_environment("QA_WORKSHOP_RESERVE")
	return 0 if c.region_number()==6 else int(configured) if not configured.is_empty() else RESERVE

func _offer_legal(c,offer: Dictionary) -> bool:
	if offer.sold:return false
	if offer.type=="part":
		if c.s.parts.has(offer.id):return false
		return Live.Ammo.valid_part_set(str(c.s.gun),c.equipped_parts()+[offer.id],c.model.s)
	if offer.type!="ammo":return false
	if offer.has("rounds"):
		var removed: Array=c.shop_bundle_sources(offer)
		return not removed.is_empty() and not removed.any(func(id):return Live.Ammo.Growth.level(id,Live.Ammo.AMMO)>0)
	return c.can_acquire_ammo(str(offer.id),spare(c,str(offer.id)))

func _response_score(c,offer: Dictionary) -> int:
	var wanted: Array=["pierce","arc","bore","bypass","vent","shatter","disrupt","cool","charge"]
	var score := -100
	for id in offer.get("rounds",[offer.id]):
		var family:=Live.Ammo.source_id(id)
		if not wanted.has(family):continue
		var count:=family_count(c,family)
		if count>=3:continue
		score=maxi(score,100-6*wanted.find(family)-8*count)
	return score

func shop_step(c) -> bool:
	var offers: Array=c.s.offers.duplicate(true)
	var selected:=-1
	var part:=part_choice(c,offers.filter(func(o):return o.type=="part" and _offer_legal(c,o)).map(func(o):return o.id))
	if not part.is_empty():selected=offers.find_custom(func(o):return o.type=="part" and o.id==part)
	if selected<0:
		var best:=-100
		for i in range(offers.size()):
			var o: Dictionary=offers[i]
			if o.type!="ammo" or not _offer_legal(c,o):continue
			var score:=_response_score(c,o)
			if score>best:best=score;selected=i
	var reasons: Array=[]
	for o in offers:
		var legal:=_offer_legal(c,o)
		reasons.append({"id":o.id,"type":o.type,"price":o.price,"affordable":int(c.s.credits)>=int(o.price),"legal_policy":legal,"sold":o.sold,"rounds":o.get("rounds",[]),"reason":"owned_or_slots_full" if o.type=="part" and not legal else "growth_preservation_or_deck_limit" if not legal else "candidate"})
	var before:=int(c.s.credits)
	if selected>=0 and int(offers[selected].price)<=before:
		if not purchase(c,selected):return false
	else:selected=-1
	# Buy one useful missing tool, not duplicates merely to burn credits.
	var shelf: Dictionary=c.tool_shelf().duplicate(true)
	if not shelf.is_empty() and not c.s.tools.has(str(shelf.id)) and c.tool_purchase_block().is_empty() and int(c.s.credits)-int(shelf.price)>=RESERVE:
		var money:=int(c.s.credits)
		if not check(c.buy_tool(),"common useful tool purchase"):return false
		receipt(c,"tool_purchase",money,shelf)
	# Temporary final-area preparations: only when the corresponding own counters
	# are scarce. Strong builds do not automatically buy every available service.
	var kits: Array=c.boss_supply_options()
	for kit in kits:
		var useful: bool=(str(kit.id)=="shield" and family_count(c,"pierce")+family_count(c,"bypass")<4) or (str(kit.id)=="heat" and family_count(c,"cool")+family_count(c,"vent")<2)
		if useful and c.can_buy_boss_supply(str(kit.id)) and int(c.s.credits)-int(kit.price)>=RESERVE:
			var money:=int(c.s.credits)
			if not check(c.buy_boss_supply(str(kit.id)),"common conditional boss preparation"):return false
			receipt(c,"boss_preparation",money,kit);break
	audits.append({"kind":"shop","region":c.region_number(),"floor":c.s.floor,"credits_before":before,"credits_after":c.s.credits,"selected":selected,"offers":reasons,"tool":shelf,"tool_block":c.tool_purchase_block(),"kits":kits,"parts":c.equipped_parts(),"ammo_steps":growth_status(c).ammo_steps})
	return check(c.leave(),"common shop exit")

func _ammo_choice(c) -> String:
	var candidates: Array=c.growable_ammo_ids()
	var order: Array=["basic","precise","pierce","arc","bore","bypass","vent","charge","cool"]
	var owned: Array=c.equipped_parts()
	if owned.has("lens"):order=["pierce","basic","precise","arc","bore","bypass","vent","charge","cool"]
	elif owned.has("coil") or owned.has("inferno"):order=["bore","basic","arc","pierce","precise","vent","bypass","charge","cool"]
	elif owned.has("capacitor"):order=["arc","basic","pierce","precise","bore","bypass","vent","charge","cool"]
	candidates.sort_custom(func(a,b):
		var fa:=order.find(Live.Ammo.source_id(a));var fb:=order.find(Live.Ammo.source_id(b))
		if fa!=fb:return (fa if fa>=0 else 99)<(fb if fb>=0 else 99)
		var ga:=Live.Ammo.Growth.level(a,Live.Ammo.AMMO);var gb:=Live.Ammo.Growth.level(b,Live.Ammo.AMMO)
		if ga!=gb:return ga>gb # Finish a focused copy before starting the next one.
		var ha:=Live.Ammo.heat_delta(a,c.model.s);var hb:=Live.Ammo.heat_delta(b,c.model.s)
		if ha!=hb:return ha<hb
		return str(a)<str(b))
	for id in candidates:
		if int(c.s.credits)-c.ammo_growth_price(id)>=reserve(c):return str(id)
	return ""

func _star_choice(c) -> String:
	var options: Array=c.workshop_part_options()
	for id in STAR_PRIORITY+options:
		var price := _star_price(c,str(id))
		if options.has(id) and (price == 0 or int(c.s.credits)-price>=reserve(c)):return str(id)
	return ""

func _star_price(c,id: String) -> int:
	return c.workshop_part_price(id) if c.has_method("workshop_part_price") else c.workshop_work_price()

func workshop_step(c) -> bool:
	var start:=growth_status(c)
	var choices: Array=[]
	for step in range(3):
		if not c.workshop_open():break
		var choice:="";var id:=""
		if growth_arm in ["parts","mixed"]:
			id=_star_choice(c)
			if not id.is_empty():choice="part_tune"
		if choice.is_empty() and growth_arm in ["ammo","mixed"]:
			id=_ammo_choice(c)
			if not id.is_empty():choice="grow_ammo"
		if choice.is_empty():break
		var before:=int(c.s.credits)
		var quote: int=c.ammo_growth_price(id) if choice=="grow_ammo" else _star_price(c,id)
		if not check(c.resolve(choice,id),"quoted cumulative investment "+choice):return false
		check(before-int(c.s.credits)==quote,"cumulative price matches actual wallet")
		var result: Dictionary={"kind":choice,"id":id,"price":quote,"after":growth_status(c)}
		choices.append(result);receipt(c,"growth_"+choice,before,result)
	if not c.s.resolved:
		if not check(c.resolve("skip"),"pass unused workshop opportunity"):return false
	audits.append({"kind":"workshop","region":c.region_number(),"floor":c.s.floor,"before":start,"after":growth_status(c),"choices":choices,"remaining_ammo_options":c.growable_ammo_ids(),"remaining_part_options":c.workshop_part_options(),"works":c.workshop_works(),"reserve":reserve(c)})
	return check(c.leave(),"cumulative workshop exit")

func pick_action(m: Model) -> Dictionary:
	var base: Dictionary=super.pick_action(m)
	if OS.get_environment("QA_COMPARE_NO_TOOLS") == "1": return base
	if m!=battle_model:return base
	var close: bool=m.s.enemies.any(func(e):return int(e.hp)>0 and int(e.distance)<=2*maxi(1,int(e.speed)))
	var urgent: bool=Model.Ranged.active(m.s).any(func(p):return Model.Ranged.arrival(p)<=1)
	for id in ["cooling_spray","brake_anchor","emergency_magazine"]:
		if not Model.FieldTools.usable(m.s,id,Live.Ammo):continue
		var wanted: bool=(id=="cooling_spray" and base.kind=="cool" and (close or urgent)) or (id=="brake_anchor" and (close or urgent)) or (id=="emergency_magazine" and int(m.s.turns)==battle_start_turn and active_campaign!=null and (active_campaign.node().kind=="boss" or active_campaign.node().get("elite",false)))
		if not wanted:continue
		var picks: Array=[]
		if id=="emergency_magazine":
			picks=Model.FieldTools.special_positions(m.s,Live.Ammo)
			picks.sort_custom(func(a,b):return selectable_round_score(str(m.s.draw[a]))>selectable_round_score(str(m.s.draw[b])))
			picks=picks.slice(0,1)
		var slot: int=m.s.tools.find(id)
		var probe:=Model.new();probe.s=Model.simulation_state(m.s)
		if probe.use_tool(slot,picks):return {"kind":"tool","slot":slot,"picks":picks,"reason":"public tool urgency or boss preparation"}
	return base

func act(m: Model,action: Dictionary) -> bool:
	var accepted:=super.act(m,action)
	if not accepted or m!=battle_model or preparing or action.kind!="fire":return accepted
	for shot in m.s.history.back().detail.get("results",[]):
		shot_stats.grown_fired+=int(Live.Ammo.Growth.level(str(shot.id),Live.Ammo.AMMO)>0)
		shot_stats.relay_damage+=int(shot.get("relay_damage",0))
		if shot.get("intercept",false) or not shot.has("math"):continue
		var math: Dictionary=shot.math
		var delivered:=int(math.get("delivered",0));var hp:=int(math.get("hp_before",0))
		shot_stats.delivered+=delivered
		shot_stats.primary_excess+=maxi(0,delivered-hp)
		shot_stats.direct_samples+=int(delivered>0)
	return accepted

func fight_step(c) -> bool:
	if preparing:return await super.fight_step(c)
	battle_model=c.model
	shot_stats={"grown_fired":0,"relay_damage":0,"delivered":0,"primary_excess":0,"direct_samples":0}
	var start:=growth_status(c)
	var before_reload:=int(c.model.s.reloads)
	var ok: bool=await super.fight_step(c)
	rows.back().growth_start=start
	rows.back().growth_end=growth_status(c)
	rows.back().growth_metrics=shot_stats.duplicate(true)
	rows.back().first_magazine=int(c.model.s.reloads)==before_reload
	rows.back().fast_clear=ok and int(rows.back().turns)<=2
	receipt(c,"combat_income",int(start.credits),{"payout":rows.back().payout})
	battle_model=null
	return ok

func _prepare_sources() -> void:
	preparing=true
	DirAccess.make_dir_recursive_absolute(study_root.path_join("states"))
	var repo:=OS.get_environment("QA_ORIGINAL_REPO")
	for id in ["fresh_single_r1","fresh_amplifier_r1","fresh_deadbolt_r1","mid_deadbolt_r3"]:
		var path:=repo.path_join("docs/qa/reports/ammo_growth_investment_2026-11-22/states/"+id+".json")
		var c:=Live.new()
		if not check(c.restore(path),"restore common actual fork "+id):continue
		_save_case(c,id,path)
	for weapon in ["single","amplifier"]:
		reset_metrics();arm="build";gun=weapon;seed_value=17
		output=study_root.path_join("prepare_"+weapon);DirAccess.make_dir_recursive_absolute(output)
		var source:=repo.path_join("qa_runtime/faction_campaign_20261120/"+weapon+"_17/prefix/shop_r6_f2.json")
		var c:=Live.new()
		if not check(c.restore(source),"restore common middle-game source"):continue
		c.draw_seed_for_replay=func():return "17"
		await _walk_to_workshops(c,"mid_"+weapon,1)
	FileAccess.open(study_root.path_join("cases.json"),FileAccess.WRITE).store_string(JSON.stringify({"cases":study_cases,"observations":study_observations,"checks":checks,"failures":failures},"  "))

func journey(c,stop_region: int) -> Dictionary:
	for step in range(450):
		if stop_region>0 and c.region_number()==stop_region and int(c.s.floor)==0:break
		match str(c.s.phase):
			"map":
				if c.field_shop_ready():
					if not check(c.open_field_shop(),"open common earned field shop"):break
					continue
				var room:=selected_room(c)
				if room.is_empty() or not check(c.enter(int(room.id)),"enter shared route"):break
				route.append(int(room.id))
			"combat":
				if c.node().kind=="boss" and c.region_number()==6:milestones.before_final=growth_status(c)
				if not await fight_step(c):break
			"reward":
				if not reward_step(c):break
			"gate":
				var before:=int(c.s.credits)
				var choice:="mastery_basic" if c.gate_options().has("mastery_basic") else "mastery" if c.gate_options().has("mastery") else "skip"
				if not check(c.gate(choice),"shared gate growth"):break
				receipt(c,"gate_progression",before,choice)
				var id: String=c.gate_part_offer()
				if not Live.Ammo.DRIVE_PARTS.has(id) and c.can_buy_gate_part(id) and c.equipped_parts().size()<5:
					before=int(c.s.credits)
					if not check(c.buy_gate_part(id),"shared legal gate part"):break
					receipt(c,"gate_part",before,id)
				if not check(c.depart_gate(),"shared gate departure"):break
				milestones["entry_r%d" % c.region_number()]=growth_status(c)
			"shop":
				if not shop_step(c):break
			"supply","event","bypass":
				if c.s.phase=="supply" and c.node().get("workshop",false):
					if not workshop_step(c):break
				else:
					if c.s.phase in ["supply","event"] and not check(c.resolve("skip"),"shared optional service pass"):break
					if not check(c.leave(),"shared optional service exit"):break
			_:break
		if c.s.phase not in ["combat","lost"]:
			var copy=checkpoint(c,"continuation")
			if copy==null:break
			c=copy
		await process_frame
	var end:=growth_status(c)
	milestones.end=end
	return {"end":end,"completed":c.s.phase=="won","battles":rows.duplicate(true),"transactions":transactions.duplicate(true),"milestones":milestones.duplicate(true),"route":route.duplicate(),"workshops":works.duplicate(true)}

func run() -> void:
	study_root=OS.get_environment("QA_JOURNEY_ROOT")
	if not study_root.replace("\\","/").contains("/qa_runtime/ammo_growth_journey_20261122"):quit(2);return
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_OWNED_TOOLS","0")
	output=OS.get_environment("QA_OUTPUT_DIR")
	if OS.get_environment("QA_JOURNEY_STAGE")=="prepare":await _prepare_sources()
	else:
		var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(study_root.path_join("cases.json")))
		var case_id:=OS.get_environment("QA_JOURNEY_CASE")
		var matches: Array=index.cases.filter(func(row):return row.id==case_id)
		if not check(matches.size()==1,"one actual earned source selected"):quit(1);return
		var entry: Dictionary=matches[0]
		var c:=Live.new()
		if not check(c.restore(str(entry.path)),"restore identical journey fork"):quit(1);return
		growth_arm=OS.get_environment("QA_JOURNEY_ARM");growth_case=case_id
		gun=str(c.s.gun);seed_value=int(c.s.seed);arm="build"
		draw_seed=OS.get_environment("QA_JOURNEY_SHUFFLE")
		draw_rng.seed=int(draw_seed)
		draw_mode=OS.get_environment("QA_JOURNEY_DRAW_MODE")
		if draw_mode.is_empty():draw_mode="stream"
		c.draw_seed_for_replay=_next_draw
		var start:=growth_status(c)
		var result: Dictionary=await journey(c,0)
		result.merge({"source":entry,"start":start,"arm":growth_arm,"shuffle":draw_seed,"draw_mode":draw_mode,"draw_seeds":draw_stream,"workshop_reserve":int(OS.get_environment("QA_WORKSHOP_RESERVE")) if not OS.get_environment("QA_WORKSHOP_RESERVE").is_empty() else RESERVE,"audits":audits,"checks":checks,"failures":failures,"policy":"shared acquisition/route/public next-volley survival; workshop keep/ammo-only/parts-only/part-first mixed; configured reserve except final region0; up to3 works; no future draw search; owned public tool selections only"})
		FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print("GROWTH JOURNEY case=",growth_case," arm=",growth_arm," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
