extends SceneTree
const Live=preload("res://redesign/live_campaign.gd")
const Model=preload("res://redesign/model.gd")
const Hunters=preload("res://redesign/garden_hunters.gd")
const Cases=preload("res://tests/faction_combat_cases.gd")
const Forecast=preload("res://redesign/forecast.gd")
const Threat=preload("res://redesign/enemy_threat.gd")
var checks:=0
var failures: Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures.append(label);printerr(label)
func same(a,b) -> bool:return JSON.parse_string(JSON.stringify(a))==JSON.parse_string(JSON.stringify(b))
func roundtrip(m: Model,label: String) -> void:
	var restored:=Model.new()
	check(restored.restore_state(JSON.parse_string(m.serialized_state())),label+" restores")
	check(same(restored.s,m.s),label+" preserves state/RNG")
func isolated(role: String) -> Model:
	var c=Cases.make(2,1,role)
	var m: Model=c.model
	var enemy: Dictionary=m.s.enemies[0] if role!="normal" else m.s.enemies.filter(Hunters.pursuer)[0]
	m.s.enemies=[enemy];m.s.reinforcements=[];m.s.encounter_total=1;m.s.deployed=1
	# Isolate movement; the real campaign summon reservation is tested separately.
	m.s.enemies[0].erase("summon_left");m.s.enemies[0].erase("summon_done")
	m.assign_opening_lanes();m.s.enemies[0].distance=100
	return m
func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	for gun in Model.Content.GUNS:
		for region in [0,1,5,2,3,4]:
			for role in ["normal","elite","boss"]:
				Hunters.pressure_variant_for_qa=0
				var old=Cases.make(region,1,role,gun)
				Hunters.pressure_variant_for_qa=7
				var current=Cases.make(region,1,role,gun)
				if old==null or current==null:continue
				if region!=2:check(same(old.model.s.enemies,current.model.s.enemies) and same(old.model.s.reinforcements,current.model.s.reinforcements),"other regions unchanged "+gun+str(region)+role)
				else:
					roundtrip(current.model,gun+role)
					var before: String=current.model.serialized_state()
					var pack: Dictionary=current.preview_encounter_formation(current.node(),0)
					check(same(pack.active,current.model.s.enemies) and same(pack.reserve,current.model.s.reinforcements),"map preview equals actual garden "+gun+role)
					check(before==current.model.serialized_state(),"map preview is read-only")
					var forecast: Dictionary=Forecast.analyze(current.model.s,true)
					check(before==current.model.serialized_state(),"firing preview is read-only")
					var m:=Model.new();m.s=Model.simulation_state(current.model.s)
					check(m.fire(),"public garden fire "+gun+role)
					if gun!="scatter":check(same(forecast.enemies,m.s.enemies) and forecast.phase==m.s.phase,"forecast actual garden shot "+gun+role)
					roundtrip(m,"after public "+gun+role)
					if role=="normal":check(current.model.s.enemies.filter(Hunters.pursuer).size()==1,"one marked pursuit source")
					else:check(current.model.s.enemies[0].garden_version==2 and int(current.model.s.enemies[0].leap_left)==3,"new leader public clock")
				# In-progress old encounters restore unchanged while new entries opt in.
				var restored:=Model.new()
				check(restored.restore_state(JSON.parse_string(old.model.serialized_state())),"legacy combat restores")
				check(same(restored.s.enemies,old.model.s.enemies),"legacy enemy clock/HP preserved")
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_GARDEN_CASES")))
	for item in index.cases:
		var c:=Live.new()
		check(c.restore(item.source),"actual earned legacy campaign restores")
		var before: Dictionary=c.model.s.duplicate(true)
		var path: String=OS.get_environment("QA_OUTPUT_DIR").path_join("legacy_roundtrip.json")
		check(c.save(path)==OK,"actual legacy campaign saves")
		var restored:=Live.new()
		check(restored.restore(path) and same(restored.model.s,before),"actual legacy progress/RNG retained")
		if not item.get("controlled_elite",false):
			c.draw_seed_for_replay=func():return "43"
			c._begin_combat(c.node())
			check(c.model.fire(),"actual new encounter accepts input before suspend")
			c.sync_combat()
			before=c.model.s.duplicate(true)
			check(c.save(path)==OK,"new pursuit/leap campaign suspends")
			restored=Live.new()
			check(restored.restore(path) and same(restored.model.s,before),"new campaign resumes exact clock/HP/clip/RNG")
	for role in ["elite","boss"]:
		var m:=isolated(role)
		var start: int=m.s.enemies[0].distance
		var leap: int=m.s.enemies[0].leap_distance
		for tick in range(1,7):
			m._advance(1)
			if tick==2:check(m.s.enemies[0].distance==start and not m.s.enemies[0].recovering,"third cartridge is before first landing")
			if tick==3:check(m.s.enemies[0].distance==start-leap and m.s.enemies[0].recovering,"first leap then recovery")
			if tick==6:check(m.s.enemies[0].distance==start-2*leap,"subsequent finite leap cadence")
			roundtrip(m,"leader tick "+str(tick))
		m=isolated(role);m.s.enemies[0].leap_left=1;m.s.enemies[0].jammed=1;m.s.enemies[0].disrupted=true
		m._advance(1);check(m.s.enemies[0].distance==100 and m.s.enemies[0].leap_left==1,"interrupt delays imminent leap")
		m.s.enemies[0].slow_left=2;m._advance(1)
		check(100-int(m.s.enemies[0].distance)==ceili(int(m.s.enemies[0].leap_distance)*0.5),"slow reduces actual leap")
		m=isolated(role);m.s.enemies[0].leap_left=1;m.s.enemies[0].distance=int(m.s.enemies[0].leap_distance)
		var before: String=m.serialized_state();var threat: Dictionary=Threat.snapshot(m.s,true)
		check(not threat.proximity.is_empty() and m.serialized_state()==before,"public lethal leap preview without mutation")
		m._advance(1);check(m.s.phase=="lost","contact remains lethal")
	var pursuit:=isolated("normal");pursuit._advance(1)
	check(pursuit.s.enemies[0].distance==98 and pursuit.s.enemies[0].pursuit_left==1,"pursuit has a visible preparation action")
	pursuit._advance(1);check(pursuit.s.enemies[0].distance==93,"pursuit has actual five-meter rush")
	pursuit=isolated("normal");pursuit.s.enemies[0].pursuit_left=1;pursuit.s.enemies[0].jammed=1;pursuit.s.enemies[0].disrupted=true
	pursuit._advance(1);check(pursuit.s.enemies[0].distance==98 and pursuit.s.enemies[0].pursuit_left==1,"interrupt holds rush but ordinary approach continues")
	pursuit.s.enemies[0].slow_left=1;pursuit._advance(1);check(pursuit.s.enemies[0].distance==95,"slow halves rush with integer rounding")
	for bad_value in [0,1.5,3,"bad"]:
		var bad:=Model.simulation_state(pursuit.s);bad.enemies[0].pursuit_version=bad_value
		check(not Model.new().restore_state(bad),"invalid pursuit revision rejected")
	var weak:=isolated("boss");weak.s.enemies[0].distance=20;weak.s.enemies[0].hp=1
	Cases.load_deck(weak,Array(["basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5"]),17)
	check(weak.fire() and weak.s.enemies[0].hp==0,"prepared preemptive kill remains legal before first leap")
	Hunters.pressure_variant_for_qa=7
	print("GARDEN PRESSURE RULES COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
