extends "res://tests/transfer_roles_compare.gd"

func run() -> void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_TRANSFER_CASES")))
	for item in index.cases:
		if item.region!=4 or item.role!="boss":continue
		for variant in [0,7]:
			for shuffle in ["original","43"]:
				comparisons.append(measure(item,variant,shuffle,"timed"))
		await process_frame
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"comparisons":comparisons,"checks":checks,"failures":failures,"scope":"garden boss only; exact same earned entry and existing public landing-cooling policy; no future draw search"},"  "))
	print("TRANSFER FOLLOWUP COMPLETE comparisons=",comparisons.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
