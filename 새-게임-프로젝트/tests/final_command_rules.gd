extends "res://tests/faction_pressure_rules.gd"
const CombatExport=preload("res://redesign/combat_log.gd")

func distant() -> Model:
	Guard.final_variant_for_qa=10
	var m: Model=Cases.make(4,1,"boss").model
	for enemy in m.s.enemies:enemy.distance+=100
	return m

func burst_rules() -> void:
	var m:=distant();var source: int=m.s.enemies.find_custom(Guard.final_command)
	check(source>=0,"only final ruler opts into march")
	var records: Array=[]
	for tick in range(1,11):
		var events: Array=m._advance(1)
		var moves: Array=events.filter(func(e):return e.kind=="move")
		var active: bool=tick in [4,5,6]
		check(moves.all(func(e):return int(e.get("command_bonus",0))==(3 if active else 0)),"exactly three marching movement ticks "+str(tick))
		check(Guard.march_remaining(m.s.enemies[source])==({4:2,5:1}.get(tick,0)),"public remaining clock excludes consumed movement tick "+str(tick))
		if tick==4:
			check(events.any(func(e):return e.kind=="central_command" and e.released and e.order=="advance"),"first command remains on action4")
			check(Guard.intent(m.s.enemies[source],false)=="진군 · 2행동","source intent is a usable future clock")
		if tick==10:
			check(events.any(func(e):return e.kind=="pull" and e.get("tactic","")=="rally" and e.amount==4),"rally remains action10 and4m")
			check(m.s.enemies[source].command_order=="advance" and m.s.enemies[source].command_left==6,"six-action alternation preserved")
		roundtrip(m,"burst tick "+str(tick));records.append({"tick":tick,"events":events,"remaining":Guard.march_remaining(m.s.enemies[source])})
	evidence.append({"rule":"burst and recovery clock","records":records})
	var stopped:=distant();source=stopped.s.enemies.find_custom(Guard.final_command)
	stopped._advance(4)
	var receipt: Dictionary=stopped._shot("disrupt",source)
	check(int(receipt.interrupted)>=1,"actual disruption works through leader shield")
	var held: int=stopped.s.enemies[source].command_left
	for tick in range(int(receipt.interrupted)):
		var events: Array=stopped._advance(1)
		check(not events.any(func(e):return e.kind=="move" and e.get("command_bonus",0)>0),"disruption suspends army march")
		check(stopped.s.enemies[source].command_left==held,"disruption also pauses source order clock")
	check(stopped._advance(1).any(func(e):return e.kind=="move" and e.get("command_bonus",0)==3),"remaining march can resume after interruption")
	roundtrip(stopped,"disrupted and resumed march")
	var killed:=distant();source=killed.s.enemies.find_custom(Guard.final_command);killed._advance(4)
	killed.s.enemies[source].hp=1;killed.s.enemies[source].burn=1
	var death_events: Array=killed._advance(1)
	check(killed.s.enemies[source].hp==0 and not death_events.any(func(e):return e.kind=="move" and e.get("command_bonus",0)>0),"burn kill cancels march before surviving escorts move")
	var slowed:=distant();source=slowed.s.enemies.find_custom(Guard.final_command);slowed._advance(3)
	var target: int=slowed.s.enemies.find_custom(func(e):return e.species==Guard.RUSHER)
	slowed.s.enemies[target].slow_left=2;slowed.s.enemies[target].slow_used=true
	var before: int=slowed.s.enemies[target].distance
	slowed._advance(1)
	check(before-int(slowed.s.enemies[target].distance)==2+ceili((int(slowed.s.enemies[target].speed)+3)*0.5),"slow reduces movement including the march bonus")
	var shown_before: String=slowed.serialized_state()
	var shown: Dictionary=Factions.view_enemy(slowed.s.enemies,target)
	check(shown.get("command_haste",0)==3 and shown.has("slow_left"),"derived view distinguishes march and slow")
	check(not slowed.s.enemies[target].has("command_haste") and slowed.serialized_state()==shown_before,"status inspection does not write derived fields into saved state")
	check(preload("res://redesign/enemy_status_icons.gd").entries(shown).any(func(e):return e.icon=="march"),"march has a shared status glyph")
	var saved: Dictionary=Model.simulation_state(slowed.s)
	for value in [true,1.5,2,-1,"1"]:
		var bad: Dictionary=saved.duplicate(true);bad.enemies[source].final_command_version=value
		check(not Model.new().restore_state(bad),"reject invalid final-command marker "+str(value))
	var bad: Dictionary=saved.duplicate(true);bad.enemies[target].final_command_version=1
	check(not Model.new().restore_state(bad),"non-ruler cannot claim final command")
	bad=saved.duplicate(true);bad.enemies[source].central_version=3
	check(not Model.new().restore_state(bad),"old ruler revision cannot claim new march")

func entrant_rules() -> void:
	for left in [6,4]:
		var m:=distant();var source: int=m.s.enemies.find_custom(Guard.final_command)
		m.s.enemies[source].command_order="shield";m.s.enemies[source].command_left=left
		var front: int=m.s.enemies.find_custom(func(e):return e.species==Guard.RUSHER)
		for enemy in m.s.enemies:enemy.distance=180
		m.s.enemies[front].distance=10;m.s.enemies[front].hp=1
		for i in range(m.s.enemies.size()):
			if i!=front and i!=source:
				m.s.enemies[i].hp=0
				break
		var deck: Array=[]
		for i in range(14):deck.append("basic_p2")
		Cases.load_deck(m,deck,17);m.s.fire_heat_trial.rounds=1
		var count: int=m.s.enemies.size()
		check(m.fire(),"public fire can release an authored reserve")
		check(m.s.enemies.size()>count,"a real pending escort enters after the shot")
		if m.s.enemies.size()>count:
			check(Guard.march_bonus(m.s.enemies,count)==(3 if left==6 else 0),"entrant receives only currently remaining march")
		roundtrip(m,"entrant march window "+str(left))

func scope_and_saves() -> void:
	for region in [0,1,5,2,3,4]:
		for role in ["normal","elite","boss"]:
			Guard.final_variant_for_qa=0;var old=Cases.make(region,1,role)
			Guard.final_variant_for_qa=10;var current=Cases.make(region,1,role)
			if old==null or current==null:continue
			var body: Dictionary=current.model.s.duplicate(true)
			for enemy in body.enemies+body.reinforcements:enemy.erase("final_command_version")
			for row in body.history:
				if row.action=="encounter":row.detail.erase("final_command")
			check(same(body,old.model.s),"entry unchanged except explicit final marker "+str(region)+role)
			check(current.model.s.enemies.any(Guard.final_command)==(region==4 and role=="boss"),"opt-in scope is only map6 final ruler")
	for gun in Model.Content.GUNS:
		var c=Cases.make(4,1,"boss",gun);var m: Model=c.model
		var source: int=m.s.enemies.find_custom(Guard.final_command)
		m.s.enemies[source].command_left=1
		var before: String=m.serialized_state();var prediction:=Forecast.analyze(m.s,true)
		check(before==m.serialized_state(),"march forecast preserves state and RNG "+gun)
		check(m.fire(),"public imminent-command fire accepted "+gun)
		if gun!="scatter":check(same(prediction.enemies,m.s.enemies) and prediction.phase==m.s.phase,"imminent command and damage forecast match "+gun)
		roundtrip(m,"public command fire "+gun)
	var cases: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_FINAL_CASES")))
	for item in cases.cases:
		var c:=Live.new();check(c.restore(item.source),"actual old final combat restores")
		var before: Dictionary=c.model.s.duplicate(true)
		var path: String=OS.get_environment("QA_OUTPUT_DIR").path_join("roundtrip.json")
		check(c.save(path)==OK,"old final saves without activation")
		var resumed:=Live.new();check(resumed.restore(path) and same(before,resumed.model.s),"old in-progress final retains old clocks/movement/RNG")
		check(not c.model.s.enemies.any(Guard.final_command),"restore never opts an active old fight in")
		c.draw_seed_for_replay=func():return "43"
		c._begin_combat(c.node())
		check(c.model.s.enemies.any(Guard.final_command),"next new final entry opts in")
		c.model._advance(4,true)
		check(c.save(path)==OK and resumed.restore(path) and same(c.model.s,resumed.model.s),"active march resumes with exact remaining clock")
		var payload: Dictionary=JSON.parse_string(CombatExport.snapshot(c.s,c.model.s))
		check(payload.rules.get("final_command",{}).get("march")==3 and payload.rules.get("final_command",{}).get("window")==3,"export identifies actual march parameters")
		check(payload.actions.filter(func(h):return h.action=="encounter").back().detail.get("final_command",{}).get("window")==3,"encounter history identifies the rule in force")
	Guard.final_variant_for_qa=10

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	burst_rules();entrant_rules();scope_and_saves()
	FileAccess.open(OS.get_environment("QA_OUTPUT_DIR").path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"scope":"selected burst3/+3; exact movement ticks/public remaining clock, source disruption/death, slow, reserve entry, opt-in boundaries,7-gun forecasts, actual old/new campaign saves and export"},"  "))
	print("FINAL COMMAND RULES COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
