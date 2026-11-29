extends "res://tests/common_rules_audit.gd"
## Preserve first-stage evidence; reproduce it, then investigate valid entry copies.
func run() -> void:
	qa_model=load("res://redesign/model.gd");qa_model.qa_flags=0
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival")
	OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1")
	output=OS.get_environment("QA_OUTPUT_DIR")
	var cases: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_FOLLOWUP_CASES")))
	var reproduced: Array=[];var additional: Array=[]
	for previous in cases.reproduce:
		var actual: Dictionary=_duel(previous.point,previous.policy,int(previous.mask))
		for key in ["phase","shots","turns","counts","minimum_distance","direct","excess","arc_damage","transfer_damage","arc_protected","trace"]:
			check(JSON.parse_string(JSON.stringify(actual[key]))==JSON.parse_string(JSON.stringify(previous[key])),"prior point replay matches "+key)
		reproduced.append({"point":previous.point,"policy":previous.policy,"mask":previous.mask,"matched":true})
	for item in cases.additional:
		for mask in item.masks:
			for policy in item.policies:
				var value: Dictionary=_duel(item.point,policy,int(mask))
				value.case=item.id;value.gun=item.gun;additional.append(value)
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"reproduced":reproduced,"additional":additional,"checks":checks,"failures":failures,
		"scope":"actual entries; combat-only masks8=unequip drives,16=mastery0,32=owned growth reverted,63=all; not acquisition branches"},"  "))
	print("COMMON RULES FOLLOWUP replay=",reproduced.size()," additional=",additional.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
