extends "res://tests/faction_pressure_continuation.gd"
var preparation_mode := false
var preparation_choices: Array=[]

func reliable_boost(id: String) -> bool:
	var spec: Dictionary=Live.Ammo.AMMO.get(id,{})
	return spec.get("effect","")=="boost" and not spec.get("boost_hot",false)

func needs_boost(c) -> bool:
	return preparation_mode and c.equipped_parts().has("siege_drive") and not c.model.s.deck.any(func(id):return reliable_boost(id))

func round_choice(c, options: Array) -> String:
	if needs_boost(c):
		for id in options:
			if reliable_boost(id) and c.can_acquire_ammo(id,spare(c,id)):
				preparation_choices.append({"kind":"reward","region":c.region_number(),"floor":c.s.floor,"id":id})
				return str(id)
	return super.round_choice(c,options)

func reward_step(c) -> bool:
	if needs_boost(c) and c.combat_credit_receipt().is_empty():
		for id in c.reward_options():
			if reliable_boost(id) and c.can_acquire_ammo(id,spare(c,id)):
				var before: int=c.s.credits
				var offered: Dictionary={"parts":c.part_rewards(),"ammo":c.reward_options()}
				if not check(c.reward(id,spare(c,id)),"choose actual preparation instead of other boss reward"):return false
				preparation_choices.append({"kind":"reward_priority","region":c.region_number(),"floor":c.s.floor,"id":id,"offered":offered})
				receipt(c,"free_reward",before,{"id":id,"offered":offered})
				return true
	return super.reward_step(c)

func shop_step(c) -> bool:
	# One paid, public restock, never a search over later stock or future draws.
	if needs_boost(c) and not c.field_shop_active() and not c.s.offers.any(func(o):return o.type=="ammo" and not o.sold and reliable_boost(o.id)) and int(c.s.credits)-c.reroll_cost()>=reserve(c)+24:
		var before: int=c.s.credits
		var old_offers: Array=c.s.offers.duplicate(true)
		if not check(c.reroll(),"one legal paid preparation restock"):return false
		preparation_choices.append({"kind":"restock","region":c.region_number(),"floor":c.s.floor,"before":before,"after":c.s.credits,"old_offers":old_offers,"offers":c.s.offers.duplicate(true)})
	if needs_boost(c):
		for i in range(c.s.offers.size()):
			var o: Dictionary=c.s.offers[i]
			if o.type!="ammo" or o.sold or o.has("rounds") or not reliable_boost(o.id):continue
			if int(c.s.credits)-int(o.price)<reserve(c) or not c.can_acquire_ammo(o.id,spare(c,o.id)):continue
			var before: int=c.s.credits
			if not check(purchase(c,i),"legal existing boost stock purchase"):return false
			preparation_choices.append({"kind":"shop","region":c.region_number(),"floor":c.s.floor,"id":o.id,"price":o.price,"before":before,"after":c.s.credits})
			return check(c.leave(),"leave after one actual preparation purchase")
	return super.shop_step(c)

func pick_action(m: Model) -> Dictionary:
	var chosen: Dictionary=super.pick_action(m)
	if not preparation_mode or chosen.kind!="fire" or int(m.s.heat)==0 or not Live.Ammo.equipped_parts(m.s).has("siege_drive"):return chosen
	var boost: Dictionary=Model.AttackBoosts.resolve(m.s.buff,0,int(m.shot_profile(str(m.s.magazine[0]),m.s).hot_threshold))
	if int(boost.dmg)==0 and int(boost.factor)==1:return chosen
	var target: int=m.target_index()
	if target<0 or Model.Ranged.is_projectile(target):return chosen
	var foe: Dictionary=m.s.enemies[target]
	if int(foe.get("barrier",0))==0 or int(foe.get("shield_open_left",0))!=1:return chosen
	var cool:=Model.new();cool.s=Model.simulation_state(m.s)
	if cool.cool_magazine() and cool.s.phase!="lost":
		var after: int=cool.target_index()
		if after>=0 and not Model.Ranged.is_projectile(after) and int(cool.s.enemies[after].get("barrier",0))==0:
			return {"kind":"cool","reason":"preserve prepared hit while publicly timed shield opens"}
	return chosen

func run() -> void:
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var root_path: String=OS.get_environment("QA_OUTPUT_DIR")
	var cases: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_TRANSFER_STARTS")))
	for item in cases.cases:
		if item.start!="middle":continue
		var masks: Array=[0,5] if OS.get_environment("QA_TRANSFER_MASKS").is_empty() else Array(OS.get_environment("QA_TRANSFER_MASKS").split(",")).map(func(v):return int(v))
		for variant in masks:
			for prepared in ([false,true] if OS.get_environment("QA_TRANSFER_PREPARATION")=="1" else [false]):
				reset_metrics();point_candidates=[];point_results=[];cooling_changes=[];audits=[];response_stats={};swapped_regions=[];preparation_choices=[]
				preparation_mode=prepared;natural_mode="timed";point_mode="";gun=item.gun;seed_value=394886
				acquisition="focus" if item.id.contains("_focus_") else "no_copy" if item.id.contains("_no_copy_") else "mixed"
				growth_arm="mixed";arm="build";output=root_path.path_join(item.id+"_"+str(variant)+"_"+str(prepared))
				DirAccess.make_dir_recursive_absolute(output)
				var c:=Live.new()
				if not check(c.restore(item.source),"actual transfer acquisition source"):continue
				var first_seed: String=str(c.model.s.history.filter(func(h):return h.action=="encounter").back().detail.draw_seed)
				c.draw_seed_for_replay=func():return first_seed
				Model.Engines.transfer_variant_for_qa=variant;c._begin_combat(c.node())
				draw_rng.seed=43;draw_mode="stream";draw_stream=[];c.draw_seed_for_replay=_next_draw
				var start: Dictionary=growth_status(c)
				var result: Dictionary=await journey(c,0)
				result.merge({"case":item.id,"variant":variant,"prepared_policy":prepared,"start":start,"audits":audits.duplicate(true),"draw_seeds":draw_stream.duplicate(),"preparation_choices":preparation_choices.duplicate(true)},true)
				check(not rows.any(func(r):return r.used_search),"no future-draw search in transfer journey")
				continued_runs.append(result)
				FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
				print("TRANSFER JOURNEY ",item.id," v",variant," prepared=",prepared," phase=",result.end.phase," region=",result.end.display_region," battles=",rows.size())
	Model.Engines.transfer_variant_for_qa=5
	FileAccess.open(root_path.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"runs":continued_runs,"checks":checks,"failures":failures,"scope":"actual identical mid-run starts, old/new transfer and ordinary/preparation policies; existing offered boost reward/purchase only, no grant/future-draw search"},"  "))
	print("TRANSFER ROLES JOURNEY COMPLETE runs=",continued_runs.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
