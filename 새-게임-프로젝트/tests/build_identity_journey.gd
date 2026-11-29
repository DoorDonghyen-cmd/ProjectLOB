extends "res://tests/common_rules_audit.gd"
## Actual production acquisitions. Shared route/draw stream and visible combat policy.
## Profiles express a purchase intention, never grant an item or reroll an offer.
const VisibleFinal=preload("res://tests/final_command_policy.gd")
const Hunters=preload("res://redesign/garden_hunters.gd")
const PROFILES={
	"direct":{"families":["pierce","bypass"],"supports":["charge","charge_hot","cool","disrupt"],"parts":["siege_drive","lens","opening","third_striker","magazine_tail","sequencer","radiator","support_link"]},
	"chain":{"families":["precise","arc"],"supports":["cool","charge","disrupt"],"parts":["resonator","arc_splitter","volley_drive","duplex","capacitor","breaker","third_striker","ordinary_chain","radiator"]},
	"control":{"families":["bore","spread"],"supports":["disrupt","push","cool"],"parts":["inferno","thermal_drive","coil","igniter","rammer","momentum","tag_control_mult","cooling_breech","radiator"]}
}
var intent:="direct"
var samples:Array=[]
var decisions_log:Array=[]

func plan()->Dictionary:return PROFILES[intent]
func _signature()->Array:return plan().parts
func _part_order()->Array:return plan().parts+["radiator","support_link","magazine_tail","breaker","reload_vent"]

func retention(c,id:String)->int:
	var index:int=_part_order().find(id)
	var value:int=300-index*10 if index>=0 else 10
	if id in ["coil","igniter","inferno"] and not Live.Ammo.has_incendiary_round(c.model.s):value=0
	if id in ["resonator","duplex"] and family_count(c,"precise")==0:value=0
	if id in ["arc_splitter","capacitor"] and family_count(c,"arc")==0:value=0
	if id in ["momentum","rammer","tag_control_mult"] and family_count(c,"disrupt")+family_count(c,"push")==0:value=0
	if intent=="chain" and id=="resonator" and value>0:value=160+35*family_count(c,"precise")
	if intent=="chain" and id=="arc_splitter" and value>0:value=160+35*family_count(c,"arc")
	return value+5*Live.Ammo.PartsV3.stars(c.model.s,id)

func outgoing(c,incoming:String)->String:
	var best:="";var rank:=100000
	for owned in c.equipped_parts():
		var proposed:Array=c.equipped_parts().duplicate();proposed[proposed.find(owned)]=incoming
		if not Live.Ammo.valid_part_set(gun,proposed,c.model.s):continue
		if retention(c,owned)<rank:best=owned;rank=retention(c,owned)
	return best

func part_choice(c,ids:Array)->String:
	var candidates:Array=ids.filter(func(id):return not c.s.parts.has(id))
	candidates.sort_custom(func(a,b):return retention(c,a)>retention(c,b) if retention(c,a)!=retention(c,b) else str(a)<str(b))
	for id in candidates:
		if Live.Ammo.valid_part_set(gun,c.equipped_parts()+[id],c.model.s):return id
		var removed:String=outgoing(c,id)
		if not removed.is_empty() and retention(c,id)>retention(c,removed):return id
	return ""

func _round_score(c,id:String)->int:
	var family:String=Live.Ammo.source_id(id)
	var count:int=family_count(c,family)
	var spec:Dictionary=Live.Ammo.AMMO[id]
	var value:int=int(spec.dmg)+int(spec.get("value",0))+5*Live.Ammo.Growth.level(id,Live.Ammo.AMMO)
	if family in plan().families:return value+100-12*count
	if family in plan().supports:return value+45-22*count
	# Accept an available answer without treating the desired family as guaranteed.
	return value+15-10*count

func mount_received(c,id:String)->bool:
	if c.is_equipped(id):return true
	if c.can_equip(id):return check(c.equip(id),"equip genuinely acquired part")
	var removed:String=outgoing(c,id)
	return check(not removed.is_empty() and c.replace_part(removed,id),"replace legal slot with acquired part")

func reward_step(c)->bool:
	if not c.combat_credit_receipt().is_empty():return check(c.reward("skip"),"close unchanged credit settlement")
	var offers:Dictionary={"parts":c.part_rewards().duplicate(),"ammo":c.reward_options().duplicate()}
	var part:String=part_choice(c,offers.parts)
	var chosen:String=part if not part.is_empty() else round_choice(c,offers.ammo)
	var removed:String=spare(c,chosen) if part.is_empty() and not chosen.is_empty() and not c.first_ammo_reward() else ""
	if chosen.is_empty():chosen="skip"
	var money:int=c.s.credits
	if not check(c.reward(chosen,removed),"choose actually offered reward"):return false
	if not part.is_empty() and not mount_received(c,part):return false
	decisions_log.append({"kind":"reward","region":c.region_number(),"floor":c.s.floor,"offered":offers,"chosen":chosen,"removed":removed,"reason":"available fit to "+intent,"parts_after":c.equipped_parts(),"deck_after":c.model.s.deck.duplicate()})
	receipt(c,"free_reward",money,decisions_log.back())
	return true

func shop_step(c)->bool:
	for purchase_index in range(3):
		if c.field_shop_purchased():break
		var offers:Array=c.s.offers.duplicate(true)
		var candidates:Array=[]
		var rejected:Array=[]
		var inventory_before:Dictionary={"parts":c.equipped_parts().duplicate(),"deck":c.model.s.deck.duplicate()}
		for i in range(offers.size()):
			var offer:Dictionary=offers[i]
			if offer.sold or int(offer.price)>int(c.s.credits) or offer.get("upgrade",false):
				rejected.append({"index":i,"reason":"sold" if offer.sold else "insufficient credits" if int(offer.price)>int(c.s.credits) else "legacy upgrade service"})
				continue
			var value:=-1000
			if offer.type=="part" and part_choice(c,[offer.id])==offer.id:value=retention(c,offer.id)
			elif offer.type=="ammo":
				if offer.has("rounds"):
					if c.shop_bundle_sources(offer).is_empty() or c.bundle_bought:
						rejected.append({"index":i,"reason":"bundle unavailable: basic replacement or already bought"});continue
					value=0
					for round_id in offer.rounds:value+=stock_score(c,round_id)
					value=int(value/maxi(1,offer.rounds.size()))
				elif c.can_acquire_ammo(offer.id,spare(c,offer.id)):value=stock_score(c,offer.id)
			if value>0:candidates.append({"index":i,"value":value})
			else:rejected.append({"index":i,"reason":"owned/non-improving part or unavailable round replacement"})
		candidates.sort_custom(func(a,b):return a.value>b.value if a.value!=b.value else a.index<b.index)
		var selected:int=candidates[0].index if not candidates.is_empty() else -1
		var before:int=c.s.credits
		if selected>=0:
			var offer:Dictionary=offers[selected]
			var remove:String=spare(c,offer.id) if offer.type=="ammo" and not offer.has("rounds") else ""
			if not check(c.buy(selected,remove),"buy legal visible stock"):return false
			if offer.type=="part" and not mount_received(c,offer.id):return false
			check(before-int(c.s.credits)==int(offer.price),"displayed purchase price charged once")
			receipt(c,"purchase",before,{"offer":offer,"removed":remove})
		decisions_log.append({"kind":"shop","region":c.region_number(),"floor":c.s.floor,"offers":offers,"scores":candidates,"rejected":rejected,"inventory_before":inventory_before,"chosen":selected,"before":before,"after":c.s.credits,"reason":"actual single or bundle; missing main/cooling coverage first; real terminal purchase limit; no reroll"})
		if selected<0:break
	return check(c.leave(),"leave actual shop")

func stock_score(c,id:String)->int:
	var family:String=Live.Ammo.source_id(id)
	var main_count:=0
	for main in plan().families:main_count+=family_count(c,main)
	var value:int=_round_score(c,id)+35
	if family in plan().families and main_count<6:value+=180
	if family in ["cool","vent"] and family_count(c,"cool")+family_count(c,"vent")==0:value+=360
	if family=="disrupt" and family_count(c,"disrupt")==0:value+=100
	return value

func _ammo_choice(c)->String:
	var ids:Array=c.growable_ammo_ids()
	ids.sort_custom(func(a,b):return _round_score(c,a)>_round_score(c,b) if _round_score(c,a)!=_round_score(c,b) else str(a)<str(b))
	for id in ids:
		if c.ammo_growth_price(id)<=int(c.s.credits):return id
	return ""

func reserve(_c)->int:return 0

func act(m:Model,action:Dictionary)->bool:
	if action.kind!="eject":return super.act(m,action)
	# The older inherited policy only pulled index 0; the current visible policy
	# may deliberately choose a middle cartridge. Apply exactly the chosen indices.
	var indices:Array=action.get("indices",[0]).duplicate();indices.sort()
	var accepted:bool=m.eject_magazine_rounds(indices)
	if accepted and m==battle_model:
		check(m.s.history.back().detail.positions==indices,"executed ejection positions match public choice")
	return accepted

func pick_action(m:Model)->Dictionary:
	var chosen:Dictionary=super.pick_action(m)
	if point_mode in ["routine","cycle3"]:return chosen
	# Same public timing/leader alternatives for every acquisition intent.
	if chosen.kind=="fire" and int(m.s.heat)>0 and m._recent_part_rounds().size()==2:
		if m.s.enemies.any(func(e):return int(e.hp)>0 and Hunters.active(e) and not e.recovering and int(e.leap_left)==1):
			var cool:=Model.new();cool.s=Model.simulation_state(m.s)
			if cool.cool_magazine() and cool.s.phase!="lost":chosen={"kind":"cool","reason":"visible landing before third cartridge"}
	return VisibleFinal.choose(m,chosen)

func fight_step(c)->bool:
	var file:String=output.path_join("identity_entry_%d_%d_%d.json"%[c.region_number(),int(c.s.floor),int(c.s.node)])
	if not check(c.save(file)==OK,"preserve earned encounter entry"):return false
	var entry:Dictionary={"region":c.region_number(),"floor":c.s.floor,"entry":file,"kind":"boss" if c.node().kind=="boss" else "elite" if c.node().get("elite",false) else "normal"}
	samples.append(entry)
	return await super.fight_step(c)

func gate_step(c)->bool:
	var options:Array=c.gate_options().duplicate()
	# Choose by visible owned composition, not the future boss result.
	var order:Array=["efficiency","mastery","cadence","mastery_support","mastery_basic","drive","skip"]
	if intent=="direct":order=["mastery","cadence","efficiency","mastery_basic","drive","skip"]
	if intent=="control":order=["efficiency","mastery_support","mastery","cadence","drive","skip"]
	var mastery_family:String=Model.GrowthV2.mastery_family(c.model.s)
	if not mastery_family in plan().families:order.erase("mastery")
	var support_family:String=Model.GrowthV2.support_family(c.model.s)
	if not support_family in plan().supports:order.erase("mastery_support")
	var choice:="skip"
	for id in order:
		if options.has(id):choice=id;break
	var before:int=c.s.credits
	if not check(c.gate(choice),"choose actual gate progression"):return false
	decisions_log.append({"kind":"gate","region":c.region_number(),"options":options,"chosen":choice,"mastery_target":mastery_family,"support_target":support_family,"mastery":c.model.s.get("mastery",{}).duplicate(),"mods":c.model.s.get("gate_mods",{}).duplicate()})
	receipt(c,"gate_progression",before,decisions_log.back())
	return check(c.depart_gate(),"depart earned gate")

func journey(c,stop_region:int)->Dictionary:
	for step in range(450):
		match str(c.s.phase):
			"map":
				if c.field_shop_ready():
					if not check(c.open_field_shop(),"open actual field terminal"):break
					continue
				var room:Dictionary=selected_room(c)
				if room.is_empty() or not check(c.enter(int(room.id)),"same public route priority"):break
				route.append(int(room.id))
			"combat":
				if c.node().kind=="boss" and c.region_number()==6:milestones.before_final=growth_status(c)
				if not await fight_step(c):break
			"reward":
				if not reward_step(c):break
			"gate":
				if not gate_step(c):break
				milestones["entry_r%d"%c.region_number()]=growth_status(c)
			"shop":
				if not shop_step(c):break
			"supply","event","bypass":
				if c.s.phase=="supply" and c.node().get("workshop",false):
					if not workshop_step(c):break
				else:
					if c.s.phase in ["supply","event"] and not c.s.resolved and not check(c.resolve("skip"),"pass optional service"):break
					if not check(c.leave(),"leave optional place"):break
			_:break
		if c.s.phase not in ["combat","lost"]:
			var restored=checkpoint(c,"continuation")
			if restored==null:break
			c=restored
		await process_frame
	var end:Dictionary=growth_status(c);milestones.end=end
	return {"end":end,"completed":c.s.phase=="won","battles":rows.duplicate(true),"transactions":transactions.duplicate(true),"milestones":milestones.duplicate(true),"route":route.duplicate()}

func measure_entry(item:Dictionary,mode:String)->Dictionary:
	var c:=Live.new()
	if not check(c.restore(item.entry),"same earned point restores"):return {}
	var m:=Model.new();m.s=Model.simulation_state(c.model.s)
	active_campaign=c;battle_model=m;battle_start_turn=int(m.s.turns);point_mode=mode
	var start_turn:int=m.s.turns;var start_shots:int=m.s.shots
	var trace:Array=[];var counts:Dictionary={};var effects:Dictionary={};var minimum:=10000
	for step in range(240):
		if m.s.phase!="ready":break
		var before:String=m.serialized_state()
		var selected:Dictionary=pick_action(m)
		check(m.serialized_state()==before,"visible policy leaves live state/RNG untouched")
		if not check(act(m,selected),"legal matched combat action"):break
		counts[selected.kind]=int(counts.get(selected.kind,0))+1
		var detail:Dictionary=m.s.history.back().detail
		for shot in detail.get("results",[]):
			var family:String=Live.Ammo.source_id(shot.id)
			effects[family]=int(effects.get(family,0))+1
		for enemy in m.s.enemies:
			if int(enemy.hp)>0:minimum=mini(minimum,int(enemy.distance))
		trace.append({"action":selected.duplicate(true),"turn":m.s.turns,"heat":m.s.heat,"fired":detail.get("results",[]).map(func(r):return r.id),"phase":m.s.phase})
	var result:Dictionary={"entry":item,"policy":mode,"phase":m.s.phase,"shots":int(m.s.shots)-start_shots,"turns":int(m.s.turns)-start_turn,"counts":counts,"fired_families":effects,"minimum_distance_after_action":minimum,"trace":trace,"loss":m.s.get("loss_reason","")}
	point_mode="";battle_model=null;active_campaign=null
	return result

func run()->void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/build_identity_20261125/"):quit(2);return
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_COUNTER_DECISIONS","both")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_WORKSHOP_RESERVE","0")
	output=OS.get_environment("QA_OUTPUT_DIR");intent=OS.get_environment("QA_BUILD_INTENT");seed_value=int(OS.get_environment("QA_SEED"))
	if not PROFILES.has(intent):quit(2);return
	gun="single";acquisition="mixed";growth_arm="mixed";arm="build";draw_rng.seed=seed_value
	var c:=Live.new();c.draw_seed_for_replay=_next_draw
	c.start(gun,seed_value,0,"balanced",6,"work",true);c.begin_ascension()
	check(c.advance_departure(true),"fresh rivet and worn workwear departure")
	var start:Dictionary=growth_status(c)
	var result:Dictionary=await journey(c,0)
	check(not rows.any(func(r):return r.used_search),"no hidden sequence search in natural run")
	# Compare first normal/elite/boss per region actually reached, including losing entries.
	var selected_keys:Array=[]
	for sample in samples:
		var key:String="%d/%s"%[int(sample.region),sample.kind]
		if selected_keys.has(key):continue
		selected_keys.append(key)
		for mode in ["routine","aware"]:comparisons.append(measure_entry(sample,mode))
	result.merge({"intent":intent,"seed":seed_value,"start":start,"profile":plan(),"decisions":decisions_log,"audits":audits,"draw_stream":draw_stream,"samples":samples,"comparisons":comparisons,"checks":checks,"failures":failures,"scope":"actual acquisitions, shared route priority and public current-action policy; no item/wallet grants, reroll, hidden draw search, tools or QA rule masks; fixed policy outcomes are not human winrates"},true)
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("BUILD IDENTITY COMPLETE ",intent,"/",seed_value," completed=",result.completed," region=",result.end.display_region," battles=",rows.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
