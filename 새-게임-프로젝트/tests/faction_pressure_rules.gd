extends "res://tests/garden_pressure_rules.gd"
const Factions=preload("res://redesign/faction_combat.gd")
const Guard=preload("res://redesign/central_guard.gd")
const Noble=preload("res://redesign/noble_house.gd")
var evidence: Array=[]

func support_rules() -> void:
	var m: Model=Cases.make(5).model
	var source: int=m.s.enemies.find_custom(Factions.supporter)
	var target:=Factions.link_target(m.s.enemies,source)
	check(source>=0 and target>=0,"support has a legal linked receiver")
	var before:=int(m.s.enemies[target].distance)
	var speed:=int(m.s.enemies[target].speed)
	var events: Array=[]
	for tick in range(3): events.append_array(m._advance(1))
	check(int(m.s.enemies[target].distance)==before-3*speed-Factions.SUPPORT_ADVANCE,"third support tick adds actual movement")
	check(events.any(func(e):return e.kind=="support_command" and e.released),"support publishes actual release")
	check(m.s.enemies[source].support_left==3,"support clock resets after effective release")
	roundtrip(m,"support release")
	var stopped: Model=Cases.make(5).model
	stopped.s.enemies[source].support_left=1
	var receipt:=stopped._shot("disrupt")
	check(int(receipt.target)==target and int(receipt.interrupted)>=2,"front auto-target disruption remains a support counter")
	events=stopped._advance(1)
	check(stopped.s.enemies[source].support_left==1 and not events.any(func(e):return e.kind=="support_command"),"disrupted receiver pauses linked clock")
	var killed: Model=Cases.make(5).model
	killed.s.enemies[source].support_left=1;killed.s.enemies[source].hp=1;killed.s.enemies[source].burn=1
	events=killed._advance(1)
	check(killed.s.enemies[source].hp==0 and not events.any(func(e):return e.kind=="support_command"),"burn kill resolves before support release")
	var lonely: Model=Cases.make(5).model
	for i in range(lonely.s.enemies.size()):
		if i!=source:lonely.s.enemies[i].hp=0
	var left: int=lonely.s.enemies[source].support_left
	lonely._advance(1)
	check(lonely.s.enemies[source].support_left==left,"unlinked support does not secretly charge")
	for key in ["support_left","support_command_version"]:
		for value in [0,1.5,4,"invalid"]:
			var bad:=Model.simulation_state(m.s);bad.enemies[source][key]=value
			check(not Model.new().restore_state(bad),"reject malformed support "+key+str(value))
	evidence.append({"rule":"support","release_events":events,"interruption":receipt})

func arc_rules() -> void:
	for region in [3,4]:
		for marker in [false,true]:
			var m: Model=Cases.make(region).model
			var shield: Dictionary=m.s.enemies.filter(func(e):return int(e.get("barrier",0))>0)[0].duplicate(true)
			var front: Dictionary=m.s.enemies[0].duplicate(true)
			front.barrier=0;front.hp=100;front.max_hp=100;front.distance=10
			shield.hp=100;shield.max_hp=100;shield.distance=30;shield.barrier=1
			if not marker:shield.erase("arc_shield_version")
			m.s.enemies=[front,shield];m.s.reinforcements=[]
			var receipt:=m._shot("arc",0)
			var arc: Dictionary=receipt.secondary.filter(func(e):return e.kind=="arc")[0]
			check(int(arc.damage)==0 if marker else int(arc.damage)>0,"arc shield / legacy HP behavior "+str(region)+str(marker))
			check(int(shield.barrier)==0 if marker else int(shield.barrier)==1,"arc strips exactly one only for new targets")
			if marker:
				check(arc.blocked_hits==1 and arc.barrier_removed==1 and arc.barrier_before==1,"real secondary receipt carries shield contact")
				check(int(m._shot("arc",0).secondary[0].damage)>0,"following arc damages exposed HP")
				evidence.append({"rule":"arc shield","region":region,"receipt":receipt})
	var strict: Model=Cases.make(3,1,"elite").model
	var chief: Dictionary=strict.s.enemies.filter(func(e):return e.get("species","")==Noble.ELITE)[0]
	var before: int=chief.barrier
	var front: Dictionary=strict.s.enemies.filter(func(e):return e!=chief)[0]
	front.distance=10;chief.distance=30;front.hp=100;front.barrier=0
	strict.s.enemies=[front,chief];strict.s.reinforcements=[]
	check(int(strict._shot("arc",0).secondary[0].damage)==0 and chief.barrier==before,"strict shield also blocks arc without stripping")
	strict._advance(2)
	check(chief.barrier==0,"strict shield still has automatic time opening")

func rally_rules() -> void:
	var m: Model=Cases.make(4,1,"boss").model
	var source: int=m.s.enemies.find_custom(Guard.rally)
	check(source>=0,"new boss has public rally version")
	for shield in [0,1,3]:
		var probe:=Model.new();probe.s=Model.simulation_state(m.s)
		var leader: Dictionary=probe.s.enemies[source]
		leader.command_order="shield";leader.command_left=1;leader.barrier=shield
		var before: String=probe.serialized_state()
		var threat:=Threat.snapshot(probe.s,false)
		check(before==probe.serialized_state() and threat.intents[source].text.contains("재집결"),"rally is publicly predicted without mutation")
		check(not threat.intents[source].detail.contains("1m"),"rally source does not mislabel the recipient's movement")
		var events: Array=probe._advance(1)
		var pulls: Array=events.filter(func(e):return e.kind=="pull" and e.get("tactic","")=="rally")
		check(pulls.size()==1 and pulls[0].amount==4 and pulls[0].target!=source,"one foremost moving escort rallied")
		check(int(leader.barrier)==(2 if shield==1 else shield),"only partial own shield refills; broken shield stays broken")
		check(leader.command_order=="advance" and leader.command_left==6,"rally keeps six-action alternating cadence")
		roundtrip(probe,"rally shield "+str(shield))
		evidence.append({"rule":"rally","initial_shield":shield,"events":events})
	var alone:=Model.new();alone.s=Model.simulation_state(m.s)
	for i in range(alone.s.enemies.size()):
		if i!=source:alone.s.enemies[i].hp=0
	alone.s.enemies[source].command_order="shield";alone.s.enemies[source].command_left=1;alone.s.enemies[source].barrier=0
	check(alone._advance(1).any(func(e):return e.kind=="pull" and e.get("tactic","")=="rally" and int(e.target)==source),"boss rallies itself after last escort")
	var stopped:=Model.new();stopped.s=Model.simulation_state(m.s)
	stopped.s.enemies[source].command_left=1;stopped.s.enemies[source].jammed=1
	stopped._advance(1)
	check(stopped.s.enemies[source].command_left==1,"interrupt holds rally/advance clock")
	var elite: Model=Cases.make(4,6,"elite").model
	check(elite.s.enemies.filter(Guard.leader).all(func(e):return int(e.central_version)==2),"other late elites keep effective legacy commands")
	var bad:=Model.simulation_state(m.s);bad.enemies[source].erase("faction_version");bad.enemies[source].erase("faction_region")
	check(not Model.new().restore_state(bad),"new rally revision requires its map-six faction marker")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	for gun in Model.Content.GUNS:
		for region in [0,1,5,2,3,4]:
			for role in ["normal","elite","boss"]:
				Factions.pressure_variant_for_qa=0
				var old=Cases.make(region,1,role,gun)
				Factions.pressure_variant_for_qa=7
				var current=Cases.make(region,1,role,gun)
				if old==null or current==null:continue
				if region in [0,1,2]:check(same(old.model.s.enemies,current.model.s.enemies) and same(old.model.s.reinforcements,current.model.s.reinforcements),"unaffected region "+gun+str(region)+role)
				else:
					roundtrip(current.model,gun+str(region)+role)
					var before: String=current.model.serialized_state()
					var preview: Dictionary=current.preview_encounter_formation(current.node(),0)
					check(same(preview.active,current.model.s.enemies) and same(preview.reserve,current.model.s.reinforcements),"map preview equals new formation")
					var forecast:=Forecast.analyze(current.model.s,true)
					check(current.model.serialized_state()==before,"map and shot preview preserve source/RNG")
					var copy:=Model.new();copy.s=Model.simulation_state(current.model.s)
					check(copy.fire(),"public new-region fire legal")
					if gun!="scatter":check(same(forecast.enemies,copy.s.enemies) and forecast.phase==copy.s.phase,"forecast equals actual new-region fire")
					roundtrip(copy,"after public fire")
				var legacy:=Model.new()
				check(legacy.restore_state(JSON.parse_string(old.model.serialized_state())) and same(legacy.s,old.model.s),"in-progress legacy rules retained")
	support_rules();arc_rules();rally_rules()
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_FACTION_CASES")))
	for item in index.cases:
		var c:=Live.new()
		check(c.restore(item.source),"actual earned legacy campaign restores")
		var path:=OS.get_environment("QA_OUTPUT_DIR").path_join("roundtrip.json")
		check(c.save(path)==OK,"legacy full campaign suspends")
		var resumed:=Live.new()
		check(resumed.restore(path) and same(c.model.s,resumed.model.s),"legacy full campaign resumes exact state")
		if item.get("controlled_elite",false):continue
		c.draw_seed_for_replay=func():return "43"
		c._begin_combat(c.node());check(c.model.fire(),"new earned entry fires before suspend")
		c.sync_combat();check(c.save(path)==OK,"new full campaign suspends")
		resumed=Live.new()
		check(resumed.restore(path) and same(c.model.s,resumed.model.s),"new full campaign resumes clock/shields/HP/clip/RNG")
	FileAccess.open(OS.get_environment("QA_OUTPUT_DIR").path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence},"  "))
	print("FACTION PRESSURE RULES COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
