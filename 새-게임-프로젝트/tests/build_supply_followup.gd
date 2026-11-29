extends "res://tests/build_identity_followup.gd"
func run()->void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/build_supply_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival")
	OS.set_environment("QA_COUNTER_DECISIONS","both");OS.set_environment("QA_COMPARE_NO_TOOLS","1")
	var root_path:String=ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join("qa_runtime/build_supply_20261125")
	var results:Array=[]
	for label in ["adopted_natural_old","adopted_natural_new","adopted_fork_old","adopted_fork_new"]:
		for seed_number in [17,43]:
			intent="control";seed_value=seed_number;gun="single"
			var path:String=root_path.path_join(label+"/control_%d/qa_runtime/build_identity_20261125/result.json"%seed_number)
			var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
			var selected:Array=source.samples.filter(func(s):return int(s.region)==6 and s.kind=="boss")
			for sample in selected:
				for mode in ["routine","aware","decline_first_edit"]:
					decline_first_edit=mode=="decline_first_edit";declined=false;edit_observations=[]
					var result:Dictionary=measure_entry(sample,"aware" if decline_first_edit else mode)
					result.seed=seed_number;result.source_label=label;result.requested_policy=mode
					result.declined_edit=edit_observations.duplicate(true)
					result.campaign_replay=replay_campaign(sample,result,"%s_%d_%s"%[label,seed_number,mode])
					results.append(result)
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"results":results,"checks":checks,"failures":failures,"scope":"real campaign replay of same earned final entry; repeat/aware/decline one edit; no grants, draw search or rules overlay"},"\t"))
	print("BUILD SUPPLY FOLLOWUP COMPLETE comparisons=",results.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
