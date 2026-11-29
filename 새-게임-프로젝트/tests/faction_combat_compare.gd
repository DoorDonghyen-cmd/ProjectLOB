extends "res://tests/recycle_economy_journey.gd"
## Reuse the existing public next-volley policy. No future-draw sequence search.
const Factions=preload("res://redesign/faction_combat.gd")
const Cases=preload("res://tests/faction_combat_cases.gd")
var sources: Dictionary={}
var prefixes: Array=[]
var comparisons: Array=[]
var base_output:=""

func part_choice(c, ids: Array) -> String:
	# The inherited 11-18 policy excluded every former built-in drive. Current
	# parts-v3 offers those as earned epics; excluding them starves all prefixes.
	var preferred: Array=["siege_drive","thermal_drive","volley_drive","lens","magazine_tail","support_link","opening","radiator","third_striker","resonator"]
	for id in preferred+ids:
		if not ids.has(id) or c.s.parts.has(id) or str(id).begins_with("tag_"):continue
		if Live.Ammo.valid_part_set(str(c.s.gun),c.equipped_parts()+[id],c.model.s):return str(id)
	return ""

func fight_step(c) -> bool:
	var label:="entry_%d_%d_%d.json"%[int(c.s.region),int(c.s.floor),int(c.s.node)]
	var path:=output.path_join(label)
	check(c.save(path)==OK,"earned prefix encounter saves")
	if not sources.has(gun+"/"+str(int(c.s.region))):
		sources[gun+"/"+str(int(c.s.region))]=path
	var role:="boss" if c.node().kind=="boss" else "elite" if c.node().get("elite",false) else "normal"
	var key:=gun+"/"+str(int(c.s.region))+"/"+role
	if not sources.has(key):sources[key]=path
	return await super.fight_step(c)

func prefix(weapon: String, baseline: bool) -> void:
	rows=[];transactions=[];milestones={};route=[];works=[]
	gun=weapon;seed_value=17;arm="build"
	output=base_output.path_join("prefix_%s_%s"%[weapon,"before" if baseline else "after"])
	DirAccess.make_dir_recursive_absolute(output)
	var c:=Live.new()
	c.draw_seed_for_replay=func():return "17"
	c.start(weapon,17,0,"balanced",6,"work",true)
	c.begin_ascension()
	check(c.advance_departure(true),"natural prefix departure")
	Factions.disabled_for_qa=baseline
	var result: Dictionary=await journey(c,6) # raw ID5 is the new third region.
	Factions.disabled_for_qa=false
	result.gun=weapon;result.baseline=baseline
	result.assisted=false;result.scope="real new-run rewards/purchases, public next-volley policy, no draw search"
	prefixes.append(result)
	FileAccess.open(output.path_join("prefix.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	# The after prefix is preferred when it naturally reaches the third entry.
	var continued:=Live.new()
	if continued.restore(output.path_join("continuation.json")) and int(continued.s.region)==5 and int(continued.s.floor)==0:
		sources[weapon+"/5"]=output.path_join("continuation.json")

func variant_deck(deck: Array, kind: String) -> Array:
	var changed:=deck.duplicate()
	if kind=="no_iron":
		for i in range(changed.size()):
			var spec: Dictionary=Live.Ammo.AMMO[str(changed[i])]
			if Live.Ammo.source_id(str(changed[i])) in ["pierce","shatter"]:
				changed[i]="basic_p%d"%clampi(int(spec.get("power",2)),1,5)
		return changed
	var replacements: Array={"iron":["pierce_p2","pierce_p2","pierce_p2"],"shatter":["shatter"],"fire":["bore","bore"],"support":["bypass","disrupt","arc"]}.get(kind,[])
	for i in range(changed.size()):
		if replacements.is_empty():break
		if Live.Ammo.source_id(str(changed[i]))=="basic" and not Live.Ammo.is_compressed(str(changed[i])):
			var next: String=replacements.pop_front()
			if next=="pierce_p2":
				next="pierce_p%d"%clampi(int(Live.Ammo.AMMO[str(changed[i])].get("power",2)),1,5)
			changed[i]=next
	return changed

func setup(weapon: String, region: int, role: String, baseline: bool, floor_value: int = 1):
	var key:=weapon+"/"+str(region)
	var source: String=sources.get(key+"/"+role,sources.get(key,sources.get(weapon+"/1/boss",sources.get(weapon+"/1",""))))
	var c:=Live.new()
	var source_kind:="naturally earned six-region entry"
	if not source.is_empty() and c.restore(source):
		if not sources.has(key):source_kind="controlled extension of actual second-region boss-entry deck; third-region growth not earned"
		c.s.region=region;c.s.map_version=6
		var choices: Array=c.current_nodes().filter(func(n):
			return n.kind=="boss" if role=="boss" else n.kind=="combat" and bool(n.get("elite",false))==(role=="elite") and int(n.floor)>=floor_value)
		if choices.is_empty():return null
		var room: Dictionary=choices.front()
		c.s.node=room.id;c.s.floor=room.floor
		Factions.disabled_for_qa=baseline;c._begin_combat(room);Factions.disabled_for_qa=false
	else:
		c=Cases.make(region,1,role,weapon,17,baseline)
		source_kind="authored encounter with controlled starting deck; natural prefix did not reach region two"
	return {"campaign":c,"source":source,"source_kind":source_kind}

func measured(m) -> Dictionary:
	var shots: int=m.s.shots
	var turns: int=m.s.turns
	var cycles: int=m.s.get("recycles",0)
	var counts:={"reload":0,"cool":0,"supply":0,"eject":0,"forced":0}
	var actions: Array=[]
	var minimum:=10000
	for step in range(220):
		if m.s.phase!="ready":break
		var action:=pick_action(m)
		var ok:=act(m,action)
		check(ok,"comparison accepts public action")
		if not ok:break
		if action.kind=="fire":
			var detail: Dictionary=m.s.history.back().detail
			counts.forced+=int(not detail.get("forced_cooling",{}).is_empty())
			actions.append({"action":"fire","rounds":action.rounds,"hits":detail.get("results",[]).map(func(r):return [r.id,r.target,r.damage])})
		else:
			counts[str(action.kind)]+=1;actions.append(action.duplicate())
		for e in m.s.enemies:
			if int(e.hp)>0:minimum=mini(minimum,int(e.distance))
	return {"won":m.s.phase in ["reward","won"],"phase":m.s.phase,"shots":int(m.s.shots)-shots,"turns":int(m.s.turns)-turns,"recycles":int(m.s.get("recycles",0))-cycles,"counts":counts,"minimum_distance":minimum,"actions":actions}

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/faction_counters_20261120/"):quit(2);return
	base_output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival")
	for weapon in ["single","amplifier","deadbolt"]:
		await prefix(weapon,true)
		await prefix(weapon,false)
	output=base_output
	for weapon in ["single","amplifier","deadbolt"]:
		for region in [1,5]:
			for role in ["normal","boss" if region==1 else "elite"]:
				for baseline in [true,false]:
					var prepared=setup(weapon,region,role,baseline)
					if not check(prepared!=null,"comparison encounter prepares"):continue
					var initial: Dictionary=prepared.campaign.model.s.duplicate(true)
					for shuffle in [17,43,60]:
						for kind in ["keep","no_iron","iron","shatter","fire","support"]:
							var m:=Model.new();m.s=initial.duplicate(true)
							var deck:=variant_deck(m.s.deck,kind)
							Cases.load_deck(m,deck,shuffle)
							var key:="%s_%d_%s_%s_%d_%s"%[weapon,region,role,"before" if baseline else "after",shuffle,kind]
							if shuffle==17 and kind in ["keep","iron"]:
								FileAccess.open(output.path_join(key+"_initial.json"),FileAccess.WRITE).store_string(m.serialized_state())
							var result:=measured(m)
							result.merge({"gun":weapon,"region":region,"display_region":Live.Content.World.ordinal(region,6)+1,"role":role,"baseline":baseline,"shuffle":shuffle,"variant":kind,"deck":deck,"parts":m.s.get("equipped_parts",[]),"source":prepared.source,"source_kind":prepared.source_kind})
							comparisons.append(result)
							if comparisons.size()%36==0:print("COMPARE progress=",comparisons.size())
		FileAccess.open(output.path_join("compare.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"prefixes":prefixes,"comparisons":comparisons,"sources":sources,"scope":"paired deck substitutions are controlled and unpaid; prefix journeys use actual rewards/purchases; all comparison actions use public next-volley/reload information"},"  "))
	print("FACTION COMBAT COMPARE checks=%d failures=%d battles=%d"%[checks,failures.size(),comparisons.size()])
	quit(0 if failures.is_empty() else 1)
