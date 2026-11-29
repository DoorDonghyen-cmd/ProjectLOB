extends "res://tests/common_rules_audit.gd"

func run() -> void:
	qa_model=load("res://redesign/model.gd");qa_model.qa_flags=0
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival")
	OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both");OS.set_environment("QA_COMPARE_NO_TOOLS","1")
	output=OS.get_environment("QA_OUTPUT_DIR")
	var cases: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_SUPPLY_POINTS")))
	var results: Array=[]
	for item in cases.points:
		for mask in item.get("masks",[0,1,2,3,8,16,32,59]):
			for policy in ["routine","aware"]:
				var value: Dictionary=_duel(item.point,policy,mask)
				value.case=item.id;value.gun=item.gun;results.append(value)
		print("SUPPLY ABLATION ",item.id," probes=",results.size())
		await process_frame
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"comparisons":results,"checks":checks,"failures":failures,"scope":"post-faction actual earned states; masks0 original,1 position parts,2 engine transfer,3 both,8 drive unequip,16 mastery0,32 owned growth reverted,59 combined; combat-only diagnostic copies, not purchases or player win rates"},"  "))
	print("SUPPLY IDENTITY ABLATION COMPLETE comparisons=",results.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
