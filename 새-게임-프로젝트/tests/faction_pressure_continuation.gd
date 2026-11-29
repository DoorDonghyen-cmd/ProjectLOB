extends "res://tests/common_rules_audit.gd"
const Hunters=preload("res://redesign/garden_hunters.gd")
var natural_mode:="aware"
var continued_runs: Array=[]

func pick_action(m: Model) -> Dictionary:
	var chosen: Dictionary=super.pick_action(m)
	if natural_mode=="timed" and chosen.kind=="fire" and int(m.s.heat)>0 and m._recent_part_rounds().size()==2:
		if m.s.enemies.any(func(e):return int(e.hp)>0 and Hunters.active(e) and not e.recovering and int(e.leap_left)==1):
			var cool:=Model.new();cool.s=Model.simulation_state(m.s)
			if cool.cool_magazine() and cool.s.phase!="lost":return {"kind":"cool","reason":"public landing before third cartridge"}
	return chosen

func selected_room(c) -> Dictionary:
	# Same legal route choice in both arms; take an elite if the actual links offer it.
	if c.region_number()==4:
		var elites: Array=c.choices().filter(func(n):return n.kind=="combat" and n.get("elite",false))
		if not elites.is_empty():return elites.front()
	return super.selected_room(c)

func run() -> void:
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var root_path: String=OS.get_environment("QA_OUTPUT_DIR")
	var cases: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_FACTION_CASES")))
	for item in cases.cases:
		if not item.current_acquisition or item.role!="normal" or int(item.region)!=3:continue
		for variant in [0,7]:
			for mode in ["timed"]:
				reset_metrics();point_candidates=[];point_results=[];cooling_changes=[];audits=[];response_stats={}
				natural_mode=mode;gun=item.gun;seed_value=394886;acquisition="focus" if item.id.contains("_focus_") else "no_copy" if item.id.contains("_no_copy_") else "mixed"
				growth_arm="mixed";arm="build";output=root_path.path_join(item.id+"_"+str(variant)+"_"+mode)
				DirAccess.make_dir_recursive_absolute(output)
				var c:=Live.new()
				if not check(c.restore(item.source),"actual region-three continuation source"):continue
				var encounters: Array=c.model.s.history.filter(func(a):return a.action=="encounter")
				var first_seed: String=str(encounters.back().detail.draw_seed)
				c.draw_seed_for_replay=func():return first_seed
				Factions.pressure_variant_for_qa=variant;c._begin_combat(c.node())
				draw_rng.seed=43;draw_mode="stream";draw_stream=[];c.draw_seed_for_replay=_next_draw
				var start: Dictionary=growth_status(c)
				var result: Dictionary=await journey(c,0)
				result.merge({"case":item.id,"variant":variant,"policy":mode,"start":start,"audits":audits.duplicate(true),"draw_seeds":draw_stream.duplicate(),"cooling_changes":cooling_changes.duplicate(true)},true)
				check(not rows.any(func(r):return r.used_search),"no future-draw search in natural continuation")
				continued_runs.append(result)
				FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
				print("FACTION CONTINUATION ",item.id," v",variant," ",mode," phase=",result.end.phase," region=",result.end.display_region," battles=",rows.size())
	Factions.pressure_variant_for_qa=7
	FileAccess.open(root_path.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"runs":continued_runs,"checks":checks,"failures":failures,"scope":"same actual region-three starts; legal rewards/purchases/workshops/route to final; garden landing policy identical; no funds/cards granted or future-draw search"},"  "))
	print("FACTION PRESSURE CONTINUATION COMPLETE runs=",continued_runs.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
