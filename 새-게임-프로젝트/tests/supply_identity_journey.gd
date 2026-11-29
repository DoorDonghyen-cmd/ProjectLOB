extends "res://tests/faction_pressure_continuation.gd"

func supply_snapshot(c) -> Dictionary:
	var state: Dictionary=c.model.s
	return {"version":state.get("ammo_supply_version",0),"growth_total":state.deck.reduce(func(n,id):return n+Live.Ammo.Growth.level(id,Live.Ammo.AMMO),0),
		"grown_count":state.deck.filter(func(id):return Live.Ammo.Growth.level(id,Live.Ammo.AMMO)>0).size(),"main":Model.FocusBuild.main_round(state),"supply":Model.FocusBuild.supply_round(state),"deck":state.deck.duplicate()}

func run() -> void:
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var root_path: String=OS.get_environment("QA_OUTPUT_DIR")
	var cases: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_SUPPLY_CASES")))
	var filter: String=OS.get_environment("QA_SUPPLY_FILTER")
	for item in cases.cases:
		if not filter.is_empty() and not item.id.contains(filter):continue
		for mode in ["legacy","factory"]:
			reset_metrics();point_candidates=[];point_results=[];cooling_changes=[];audits=[];response_stats={};swapped_regions=[]
			natural_mode="timed";point_mode="";gun=item.gun;seed_value=394886
			acquisition="focus" if item.id.contains("_focus_") else "no_copy" if item.id.contains("_no_copy_") else "mixed"
			growth_arm="mixed";arm="build";output=root_path.path_join(item.id+"_"+mode)
			DirAccess.make_dir_recursive_absolute(output)
			var c:=Live.new()
			if not check(c.restore(item.source),"actual acquisition source restores"):continue
			var owned: Array=c.model.s.deck.duplicate();var before: String=c.model.serialized_state()
			var encounters: Array=c.model.s.history.filter(func(a):return a.action=="encounter")
			var first_seed: String=str(encounters.back().detail.draw_seed)
			c.draw_seed_for_replay=func():return first_seed
			Live.Ammo.Supply.legacy_for_qa=mode=="legacy"
			c._begin_combat(c.node())
			check(c.model.s.deck==owned,"supply opt-in preserves every owned grown round")
			var shuffle: String=OS.get_environment("QA_SUPPLY_SHUFFLE")
			draw_rng.seed=int(shuffle);draw_mode="stream";draw_stream=[]
			if item.start=="fresh" and shuffle=="394886":
				for step in range(int(item.get("draw_resume_skip",0))):_next_draw()
				draw_stream=[]
			c.draw_seed_for_replay=_next_draw
			var start: Dictionary=supply_snapshot(c)
			var result: Dictionary=await journey(c,0)
			var terminal:=Live.new()
			check(terminal.restore(output.path_join("continuation.json")),"actual terminal checkpoint restores")
			result.merge({"case":item.id,"mode":mode,"shuffle":shuffle,"start_scope":item.start,"supply_start":start,"supply_end":supply_snapshot(terminal),
				"audits":audits.duplicate(true),"draw_seeds":draw_stream.duplicate(),"cooling_changes":cooling_changes.duplicate(true)},true)
			check(not rows.any(func(r):return r.used_search),"no future-draw search in supply comparison")
			continued_runs.append(result)
			FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
			print("SUPPLY JOURNEY ",item.id," ",mode," phase=",result.end.phase," region=",result.end.display_region," battles=",rows.size())
	Live.Ammo.Supply.legacy_for_qa=false
	FileAccess.open(root_path.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"runs":continued_runs,"checks":checks,"failures":failures,"scope":"matched actual starts and legal transactions; unchanged player/foe math; supplies legacy/exact growth versus factory profile; no funds/cards/future draws granted"},"  "))
	print("SUPPLY IDENTITY JOURNEY COMPLETE runs=",continued_runs.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
