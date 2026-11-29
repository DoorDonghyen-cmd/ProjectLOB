extends "res://tests/faction_campaign_journey.gd"
## Investment study: actual acquisitions, every legal owned option, shared shuffle inputs.
## No HP/deck/wallet grants and no future-draw sequence search. Outcomes are observations.
var study_root := ""
var study_cases: Array = []
var study_observations: Array = []
var study_branches: Array = []

func _new_study_campaign():
	return preload("res://tests/ammo_growth_price_trial.gd").new() if OS.get_environment("QA_GROWTH_CANDIDATE")=="opportunity" else Live.new()

func _candidate_profile() -> void:
	# Experiment-only content table. Production files and existing raw spec IDs are untouched.
	var profile:=OS.get_environment("QA_GROWTH_CANDIDATE")
	if profile not in ["legacy1","damage2","impact2","focus"]:return
	Live.Ammo.AMMO=Live.Ammo.AMMO.duplicate(true)
	for id in Live.Ammo.AMMO:
		var spec: Dictionary=Live.Ammo.AMMO[id]
		var tier:=Live.Ammo.Growth.level(str(id),Live.Ammo.AMMO)
		if tier<=0:continue
		var original: Dictionary=Live.Ammo.AMMO[spec.growth_base]
		if str(spec.growth_axis)=="damage":spec.dmg=int(original.dmg)+(1 if profile=="legacy1" else 3 if profile=="focus" else 2)*tier
		elif str(spec.growth_axis)=="relay" and profile in ["legacy1","impact2","focus"]:spec.value=int(original.value)+(1 if profile=="legacy1" else 2)*tier
		elif profile=="focus" and str(spec.growth_axis)=="effect":spec.value=int(original.value)+2*tier
		elif profile=="focus" and str(spec.growth_axis)=="duration":spec.value=mini(6,int(original.value)+2*tier)

func _save_case(c, id: String, source: String) -> void:
	var path := study_root.path_join("states/" + id + ".json")
	check(c.save(path) == OK, "save naturally earned " + id)
	study_cases.append({"id":id,"path":path,"source":source,"gun":c.s.gun,"region":c.region_number(),"floor":c.s.floor,"credits":c.s.credits,"parts":c.equipped_parts(),"deck":c.model.s.deck.duplicate(),"part_options":c.workshop_part_options(),"ammo_options":c.growable_ammo_ids()})

func _walk_to_workshops(c, prefix: String, count: int) -> void:
	var reached := 0
	for step in range(150):
		if c.workshop_open():
			reached += 1
			_save_case(c,prefix+"_r%d" % c.region_number(),"fresh current production" if prefix.begins_with("fresh") else prefix)
			if reached >= count: break
			var parts: Array = c.workshop_part_options()
			check(c.resolve("part_tune",str(parts[0])) if not parts.is_empty() else c.resolve("skip"),"earned prefix workshop")
			check(c.leave(),"leave earned prefix work")
		match str(c.s.phase):
			"map":
				if c.field_shop_ready():
					check(c.open_field_shop(),"earned field shop")
					continue
				var room := selected_room(c)
				if room.is_empty() or not check(c.enter(int(room.id)),"earned route input"): break
			"combat":
				if not await fight_step(c): break
			"reward":
				if not reward_step(c): break
			"shop":
				if not shop_step(c): break
			"gate":
				var choice := "mastery_basic" if c.gate_options().has("mastery_basic") else "mastery" if c.gate_options().has("mastery") else "skip"
				if not check(c.gate(choice),"earned gate progression"): break
				var part: String = c.gate_part_offer()
				if not Live.Ammo.DRIVE_PARTS.has(part) and c.can_buy_gate_part(part) and c.equipped_parts().size() < 5: check(c.buy_gate_part(part),"earned gate part")
				if not check(c.depart_gate(),"earned gate departure"): break
			"supply","event","bypass":
				if c.s.phase in ["supply","event"] and not c.s.resolved: check(c.resolve("skip"),"prefix optional service")
				if not check(c.leave(),"leave prefix service"): break
			_: break
		await process_frame
	study_observations.append({"prefix":prefix,"workshops":reached,"phase":c.s.phase,"region":c.region_number(),"floor":c.s.floor,"loss":c.model.s.get("loss_reason","")})

func _prepare() -> void:
	DirAccess.make_dir_recursive_absolute(study_root.path_join("states"))
	for entry in [["single",17],["amplifier",17],["deadbolt",18]]:
		reset_metrics(); arm="build"; gun=str(entry[0]); seed_value=int(entry[1])
		output=study_root.path_join("prepare/"+gun);DirAccess.make_dir_recursive_absolute(output)
		var c := Live.new()
		c.draw_seed_for_replay=func():return str(seed_value)
		c.start(gun,seed_value,0,"balanced",6,"work",true);c.begin_ascension()
		check(c.advance_departure(true),"fresh departure")
		await _walk_to_workshops(c,"fresh_"+gun,2)
	# Previously acquired current middle and final-region states, retained as provenance.
	for pair in [["mid_deadbolt","res://tests/fixtures/faction_patrol_shop.json"],
		["late_spike",OS.get_environment("QA_ORIGINAL_REPO").path_join("qa_runtime/faction_campaign_20261120/amplifier_17/keep/entry_4_8_40801.json")]]:
		reset_metrics();arm="build"
		output=study_root.path_join("prepare/"+str(pair[0]));DirAccess.make_dir_recursive_absolute(output)
		var c := Live.new()
		if not check(c.restore(str(pair[1])),"restore acquired source "+str(pair[0])): continue
		c.draw_seed_for_replay=func():return "17"
		gun=str(c.s.gun);seed_value=int(c.s.seed)
		if c.s.phase=="shop":check(c.leave(),"leave acquired shop unchanged")
		await _walk_to_workshops(c,str(pair[0]),1)
	FileAccess.open(study_root.path_join("cases.json"),FileAccess.WRITE).store_string(JSON.stringify({"cases":study_cases,"prefix_observations":study_observations,"checks":checks,"failures":failures},"  "))

func _combat_observation(c) -> Dictionary:
	var m: Model = c.model
	var turns_before:=int(m.s.turns);var shots_before:=int(m.s.shots)
	var counts: Dictionary={"reload":0,"cool":0,"supply":0,"eject":0,"grown_fired":0,"forced":0}
	var minimum := 10000
	var inputs: Array=[]
	for step in range(300):
		if c.s.phase!="combat" or m.s.phase!="ready":break
		var action: Dictionary=pick_action(m)
		if not check(act(m,action),"legal study combat input"):break
		if action.kind=="fire":
			var detail: Dictionary=m.s.history.back().detail
			action.fired=detail.get("results",[]).map(func(r):return r.id)
			counts.grown_fired+=action.fired.filter(func(id):return Live.Ammo.Growth.level(id,Live.Ammo.AMMO)>0).size()
			counts.forced+=int(not detail.get("forced_cooling",{}).is_empty())
		else:counts[action.kind]=int(counts.get(action.kind,0))+1
		for e in m.s.enemies:
			if int(e.hp)>0:minimum=mini(minimum,int(e.distance))
		inputs.append(action);c.sync_combat()
	return {"region":c.region_number(),"floor":c.s.floor,"node":c.s.node,"phase":c.s.phase,"loss":m.s.get("loss_reason",""),"turns":int(m.s.turns)-turns_before,"shots":int(m.s.shots)-shots_before,"counts":counts,"recycles":m.s.get("recycles",0),"minimum_distance":minimum,"inputs":inputs}

func _window(c, shuffle: String) -> Array:
	var battles: Array=[]
	c.draw_seed_for_replay=func():return shuffle
	for step in range(40):
		if c.s.phase=="combat":
			battles.append(_combat_observation(c))
			if c.s.phase!="reward" or battles.size()>=2:break
		elif c.s.phase=="map":
			var room:=selected_room(c)
			if room.is_empty() or not check(c.enter(int(room.id)),"study next public room"):break
		elif c.s.phase=="reward":
			if not check(c.reward("skip"),"study fixed reward pass"):break
		elif c.s.phase=="gate":
			var choice: String="mastery_basic" if c.gate_options().has("mastery_basic") else "mastery" if c.gate_options().has("mastery") else "skip"
			if not check(c.gate(choice) and c.depart_gate(),"study fixed gate progression"):break
		elif c.s.phase in ["supply","event","bypass","shop"]:
			if c.s.phase in ["supply","event"] and not c.s.resolved:check(c.resolve("skip"),"study fixed service pass")
			if not check(c.leave(),"study service exit"):break
		else:break
		await process_frame
	return battles

func _evaluate() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(study_root.path_join("cases.json")))
	var wanted:=OS.get_environment("QA_STUDY_CASE")
	for entry in catalog.cases:
		if not wanted.is_empty() and str(entry.id)!=wanted:continue
		var raw: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(entry.path))
		var baseline=_new_study_campaign();if not check(baseline.restore_state(raw),"valid earned case "+str(entry.id)):continue
		var options: Array=[{"kind":"keep","id":""}]
		for id in baseline.growable_ammo_ids():options.append({"kind":"grow_ammo","id":id})
		for id in baseline.workshop_part_options():options.append({"kind":"part_tune","id":id})
		for id in baseline.growable_ammo_ids():
			var target:=Live.Ammo.Growth.next_id(id,Live.Ammo.AMMO)
			if not Live.Ammo.Growth.next_id(target,Live.Ammo.AMMO).is_empty():options.append({"kind":"two_ammo","id":id})
			if not baseline.workshop_part_options().is_empty():options.append({"kind":"part_plus_ammo","id":id,"part":baseline.workshop_part_options()[0]})
		for shuffle in ["171122","431122"]:
			for option in options:
				var c=_new_study_campaign();check(c.restore_state(raw),"same earned copy")
				var credits_before:=int(c.s.credits)
				# Quote on a clone, like the production comparison. Funding exists only
				# on this preview clone; no funded clone is saved or enters a fight.
				var quote=_new_study_campaign();check(quote.restore_state(raw),"quote clone")
				quote.s.credits=100000
				var quoted:=_apply_option(quote,option)
				if not quoted:
					study_branches.append({"case":entry.id,"shuffle":shuffle,"choice":option,"available":false,"reason":"later work has no remaining effect or reaches its cap"});continue
				var expected:=100000-int(quote.s.credits)
				if credits_before<expected:
					study_branches.append({"case":entry.id,"shuffle":shuffle,"choice":option,"affordable":false,"price":expected,"wallet":credits_before});continue
				var legal:=_apply_option(c,option)
				if not check(legal,"owned quoted investment accepted"):continue
				check(credits_before-int(c.s.credits)==expected,"actual investment price")
				var growth_after: Array=c.model.s.deck.duplicate()
				check(growth_after.size()==raw.combat.deck.size(),"investment never thins the deck")
				var savepath:=output.path_join(str(entry.id)+"_"+str(option.kind)+"_"+str(option.id)+"_"+shuffle+".json")
				check(c.save(savepath)==OK,"investment checkpoint")
				var resumed=_new_study_campaign();check(resumed.restore(savepath),"investment checkpoint restores")
				var wallet:=int(resumed.s.credits)
				var battles: Array=await _window(resumed,shuffle)
				study_branches.append({"case":entry.id,"shuffle":shuffle,"choice":option,"affordable":true,"price":expected,"wallet_before":credits_before,"wallet_after_work":wallet,"wallet_end":int(resumed.s.credits),"deck_after":growth_after,"battles":battles,"phase_end":resumed.s.phase})
				print("INVEST ",entry.id," ",option.kind,"/",option.id," seed=",shuffle," paid=",expected," battles=",battles.size())
	FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"profile":OS.get_environment("QA_GROWTH_CANDIDATE"),"cases":catalog.cases,"branches":study_branches,"checks":checks,"failures":failures,"policy":"current public next-volley survival; fixed gate and skip purchases/rewards within window; no future draw search; up to two fights; not a full economy/human win-rate test"},"  "))

func _apply_option(c,option: Dictionary) -> bool:
	match str(option.kind):
		"keep":return c.resolve("skip")
		"grow_ammo","part_tune":return c.resolve(str(option.kind),str(option.id))
		"two_ammo":
			var target:=Live.Ammo.Growth.next_id(str(option.id),Live.Ammo.AMMO)
			return c.resolve("grow_ammo",str(option.id)) and c.resolve("grow_ammo",target)
		"part_plus_ammo":return c.resolve("part_tune",str(option.part)) and c.resolve("grow_ammo",str(option.id))
	return false

func run() -> void:
	study_root=OS.get_environment("QA_STUDY_ROOT")
	output=OS.get_environment("QA_OUTPUT_DIR")
	if not study_root.replace("\\","/").contains("/qa_runtime/ammo_growth_investment_20261122"):quit(2);return
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival")
	_candidate_profile()
	if OS.get_environment("QA_STUDY_STAGE")=="prepare":await _prepare()
	else:await _evaluate()
	print("AMMO INVESTMENT checks=%d failures=%d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
