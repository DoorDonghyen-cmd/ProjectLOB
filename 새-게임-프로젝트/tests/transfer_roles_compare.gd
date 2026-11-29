extends "res://tests/response_purchase_journey.gd"
const Hunters = preload("res://redesign/garden_hunters.gd")
const Forecast = preload("res://redesign/forecast.gd")
var policy_mode := "aware"
var entry_audits: Array = []

func _command(m: Model, action: Dictionary) -> bool:
	match str(action.kind):
		"fire":m.s.fire_heat_trial.rounds=int(action.rounds);return m.fire()
		"cool":return m.cool_magazine()
		"reload":return m.reload_magazine()
		"eject":return m.eject_magazine_rounds([0])
		"supply":return m.emergency_resupply()
	return false

func act(m: Model, action: Dictionary) -> bool:return _command(m,action)

func pick_action(m: Model) -> Dictionary:
	if policy_mode=="routine":
		if m.can_recycle() or m.s.magazine.is_empty():return {"kind":"reload"}
		var amount: int=mini(m.s.magazine.size(),int(Model.MagazineTrial.WEAPON_PULSES[m.s.gun])+Model.Roles.pulse_bonus(m.s))
		var trial:=Model.new();trial.s=Model.simulation_state(m.s)
		if _command(trial,{"kind":"fire","rounds":amount}) and int(m.s.heat)>0 and not trial.s.history.back().detail.get("forced_cooling",{}).is_empty():return {"kind":"cool"}
		return {"kind":"fire","rounds":amount}
	var chosen: Dictionary=super.pick_action(m)
	# One explicit public alternative: align the third cartridge with the landing,
	# if one manual cooling is currently safe. No future draw or sequence search.
	if policy_mode=="timed" and chosen.kind=="fire" and int(m.s.heat)>0 and m._recent_part_rounds().size()==2:
		var imminent: bool=m.s.enemies.any(func(e):return int(e.hp)>0 and Hunters.active(e) and not e.recovering and int(e.leap_left)==1)
		if imminent:
			var cool:=Model.new();cool.s=Model.simulation_state(m.s)
			if cool.cool_magazine() and cool.s.phase!="lost":return {"kind":"cool","reason":"public landing window before third cartridge"}
	return chosen

func entry(item: Dictionary, variant: int, shuffle: String):
	var c:=Live.new()
	if not check(c.restore(item.source),"earned entry restores "+item.id):return null
	var original: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(item.source)).combat
	var encounters: Array=original.history.filter(func(a):return a.action=="encounter")
	var seed_text: String=str(encounters.back().detail.draw_seed) if shuffle=="original" else shuffle
	c.draw_seed_for_replay=func():return seed_text
	if item.get("controlled_elite",false):
		var node: Dictionary=c.current_nodes().filter(func(n):return n.kind=="combat" and n.get("elite",false)).front()
		c.s.node=node.id;c.s.floor=node.floor
	Model.Engines.transfer_variant_for_qa=variant
	c._begin_combat(c.node())
	var copy:=Model.new()
	check(copy.restore_state(JSON.parse_string(c.model.serialized_state())),"candidate entry is save valid")
	if shuffle=="original" and variant==0 and not item.get("controlled_elite",false):
		var same: bool=JSON.parse_string(JSON.stringify(original.enemies))==JSON.parse_string(JSON.stringify(c.model.s.enemies)) and original.magazine==c.model.s.magazine and original.rng_state==c.model.s.rng_state
		entry_audits.append({"case":item.id,"source":item.source,"current_acquisition":item.current_acquisition,"same_baseline_foes_clip_rng":same})
		if item.current_acquisition:check(same,"current natural baseline rebuilt exactly")
	return c

func measure(item: Dictionary, variant: int, shuffle: String, policy: String) -> Dictionary:
	var c=entry(item,variant,shuffle)
	if c==null:return {}
	var m: Model=c.model
	policy_mode=policy;active_campaign=c;battle_model=m;battle_start_turn=int(m.s.turns)
	var initial: Dictionary=Model.simulation_state(m.s)
	var start_shots: int=int(m.s.shots)
	var start_turns: int=int(m.s.turns)
	var counts: Dictionary={};var timeline: Array=[];var patterns: Array=[]
	var minimum:=10000;var predicted:=false
	for e in m.s.enemies:
		if int(e.hp)>0:minimum=mini(minimum,int(e.distance))
	for step in range(180):
		if m.s.phase not in ["ready","plan"]:break
		var before: String=m.serialized_state()
		var action: Dictionary=pick_action(m)
		check(before==m.serialized_state(),"decision preserves actual state and RNG")
		var expected: Dictionary={}
		if action.kind=="fire" and not predicted:
			m.s.fire_heat_trial.rounds=int(action.rounds)
			var preview_before: String=m.serialized_state()
			expected=Forecast.analyze(m.s,true,false)
			check(preview_before==m.serialized_state(),"production preview preserves source")
			predicted=true
		if not check(_command(m,action),"candidate accepts legal public input"):break
		counts[action.kind]=int(counts.get(action.kind,0))+1
		var detail: Dictionary=m.s.history.back().detail
		if not expected.is_empty():
			check(expected.enemies==m.s.enemies and expected.phase==m.s.phase,"production next-volley preview matches actual candidate")
		var es: Array=detail.get("advance_events",[])+detail.get("forced_cooling",{}).get("advance_events",[])
		for e in es:
			if e.kind in ["support_command","central_command","central_shield","pull","noble_state","projectile_launch"]:patterns.append({"elapsed":int(m.s.turns)-start_turns,"event":e})
			if e.kind in ["move","pull"] and e.has("to"):minimum=mini(minimum,int(e.to))
		for e in m.s.enemies:
			if int(e.hp)>0:minimum=mini(minimum,int(e.distance))
		timeline.append({"action":action,"turn":int(m.s.turns)-start_turns,"shots":int(m.s.shots)-start_shots,"heat":m.s.heat,
			"receipts":detail.get("results",[]),"fired":detail.get("results",[]).map(func(r):return r.id),"foes":m.s.enemies.filter(func(e):return int(e.hp)>0).map(func(e):return {"species":e.get("species",""),"hp":e.hp,"distance":e.distance}),
			"forced":not detail.get("forced_cooling",{}).is_empty()})
	var restored:=Model.new()
	check(restored.restore_state(JSON.parse_string(m.serialized_state())),"candidate terminal/intermediate snapshot restores")
	var result: Dictionary={"case":item.id,"gun":item.gun,"role":item.role,"region":item.region,"variant":variant,"shuffle":shuffle,"policy":policy,
		"source":item.source,"current_acquisition":item.current_acquisition,"phase":m.s.phase,"loss":m.s.get("loss_reason",""),
		"controlled_elite":item.get("controlled_elite",false),
		"shots":int(m.s.shots)-start_shots,"turns":int(m.s.turns)-start_turns,"counts":counts,"minimum_distance":minimum,
		"timeline":timeline,"patterns":patterns,"initial_foes":initial.enemies,"deck":initial.deck,"parts":initial.equipped_parts}
	active_campaign=null;battle_model=null
	Model.Engines.transfer_variant_for_qa=5
	return result

func run() -> void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_TRANSFER_CASES")))
	var filter: String=OS.get_environment("QA_TRANSFER_FILTER")
	for item in index.cases:
		if not filter.is_empty() and not item.id.contains(filter):continue
		var masks: Array=[0,5] if OS.get_environment("QA_TRANSFER_MASKS").is_empty() else Array(OS.get_environment("QA_TRANSFER_MASKS").split(",")).map(func(v):return int(v))
		for variant in masks:
			for shuffle in ["original","43"]:
				for policy in ["routine","aware"]:comparisons.append(measure(item,variant,shuffle,policy))
		print("TRANSFER ROLES case=",item.id," comparisons=",comparisons.size())
		await process_frame
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"comparisons":comparisons,"entry_audits":entry_audits,"checks":checks,"failures":failures,
		"scope":"actual earned loadouts, rebuilt same entry; original/43 draw, no tools/future draw search; old acquisitions labeled; masks0 old,1 exclude projectile overflow,2 support preparation,4 exclude frontward overflow,7 combined"},"  "))
	print("TRANSFER ROLES COMPLETE comparisons=",comparisons.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
