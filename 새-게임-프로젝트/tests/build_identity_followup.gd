extends "res://tests/build_identity_journey.gd"
## Replay observed traces through the real campaign; one declined edit is causal QA.
var decline_first_edit:=false
var declined:=false
var edit_observations:Array=[]

func pick_action(m:Model)->Dictionary:
	var selected:Dictionary=super.pick_action(m)
	if decline_first_edit and not declined and selected.kind=="eject":
		declined=true
		var previous:String=point_mode;point_mode="routine"
		var replacement:Dictionary=super.pick_action(m);point_mode=previous
		edit_observations.append({"turn":m.s.turns,"heat":m.s.heat,"magazine":m.s.magazine.duplicate(),"declined":selected,"instead":replacement,"enemies":m.s.enemies.duplicate(true)})
		return replacement
	return selected

func replay_campaign(item:Dictionary,observed:Dictionary,label:String)->Dictionary:
	var c:=Live.new()
	if not check(c.restore(item.entry),"campaign replay uses same earned save"):return {}
	var initial_shots:int=c.model.s.shots
	var initial_turns:int=c.model.s.turns
	for row in observed.trace:
		if not check(c.s.phase=="combat" and act(c.model,row.action),"observed trace is legal in actual campaign"):return {}
		c.sync_combat()
	check(int(c.model.s.shots)-initial_shots==int(observed.shots),"campaign and copied-model shot count match")
	check(int(c.model.s.turns)-initial_turns==int(observed.turns),"campaign and copied-model elapsed actions match")
	var payout:Dictionary=c.combat_credit_receipt().duplicate(true)
	var completed:=false
	if int(item.region)==6 and item.kind=="boss" and c.s.phase=="reward":
		check(c.model.s.enemies.all(func(e):return int(e.hp)<=0),"final boss and every deployed guard defeated")
		check(c.reward("skip"),"finish actual final reward")
		completed=c.s.phase=="won"
		check(completed,"real campaign reaches won")
		var path:String=output.path_join(label+"_won.json")
		check(c.save(path)==OK,"save actual completed continuation")
		var restored:=Live.new()
		check(restored.restore(path) and restored.s.phase=="won","completed continuation survives restore")
	return {"phase":c.s.phase,"completed":completed,"credits":c.s.credits,"payout":payout}

func run()->void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/build_identity_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	var input:String=OS.get_environment("QA_IDENTITY_RESULTS")
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival")
	OS.set_environment("QA_COUNTER_DECISIONS","both");OS.set_environment("QA_COMPARE_NO_TOOLS","1")
	var results:Array=[]
	for variant in ["direct","chain","control"]:
		for seed_number in [17,43]:
			intent=variant;seed_value=seed_number;gun="single"
			var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(input.path_join("%s_%d/result.json"%[variant,seed_number])))
			var selected:Array=[]
			for region_number in [3,4,6]:
				var wanted: Array=source.samples.filter(func(s):return int(s.region)==region_number and s.kind==("boss" if region_number==6 else "normal"))
				if not wanted.is_empty():selected.append(wanted[0])
			for sample in selected:
				var modes:Array=["routine","aware","decline_first_edit"] if sample.kind=="boss" else ["routine","aware"]
				for mode in modes:
					decline_first_edit=mode=="decline_first_edit";declined=false;edit_observations=[]
					var result:Dictionary=measure_entry(sample,"aware" if decline_first_edit else mode)
					result.intent=intent;result.seed=seed_number;result.requested_policy=mode
					result.declined_edit=edit_observations.duplicate(true)
					result.campaign_replay=replay_campaign(sample,result,"%s_%d_r%d_%s"%[intent,seed_number,int(sample.region),mode])
					results.append(result)
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"results":results,"checks":checks,"failures":failures,"scope":"same actual earned entries; real campaign trace replay and final won saves; decline one public edit then resume same policy; no grants or future draw search"},"\t"))
	print("BUILD IDENTITY FOLLOWUP COMPLETE comparisons=",results.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
