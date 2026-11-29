extends "res://tests/position_layers_compare.gd"
const Probe=preload("res://tests/position_layer_config.gd")

func semantic(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary={}
		for key in value:
			if key in ["mastery","ordinal_factor"] and value.has("subtotal") and value.has("per_hit"):continue
			result[key]=semantic(value[key])
		return result
	if value is Array:return value.map(func(v):return semantic(v))
	return value

func entry(item: Dictionary, variant: int, shuffle: String):
	Probe.mode=variant
	return super.entry(item,0,shuffle)

func run() -> void:
	Probe.mode=1
	if not check(Model.PartTuning.opening_factor({})==1.5,"numeric overlay is installed; production must not report unapplied probes"):
		Probe.mode=0;quit(2);return
	Probe.mode=0
	output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_POSITION_CASES")))
	var baseline: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_POSITION_BASELINE")))
	var variants: Array=[0,1,2,3] if OS.get_environment("QA_POSITION_VARIANTS").is_empty() else Array(OS.get_environment("QA_POSITION_VARIANTS").split(",")).map(func(v):return int(v))
	var filter: String=OS.get_environment("QA_POSITION_FILTER")
	for item in index.cases:
		if not filter.is_empty() and not item.id.contains(filter):continue
		for variant in variants:
			for shuffle in ["original","43"]:
				for policy in ["routine","aware"]:
					var row: Dictionary=measure(item,variant,shuffle,policy)
					if variant==0:
						var original: Dictionary=baseline.comparisons.filter(func(b):return b.layer==0 and b.case==row.case and b.shuffle==row.shuffle and b.policy==row.policy)[0]
						for key in ["phase","loss","shots","turns","counts","minimum_distance","timeline","patterns"]:
							check(semantic(original[key])==semantic(JSON.parse_string(JSON.stringify(row[key]))),"zero-probe exactly reproduces prior actual result "+key)
					comparisons.append(row)
		print("POSITION CANDIDATE ",item.id," comparisons=",comparisons.size())
		await process_frame
	Probe.mode=0
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"comparisons":comparisons,"checks":checks,"failures":failures,"scope":"current topology5; QA-only numeric0 baseline,1 opening2/2.5 to1.5/2 and third3/3.5 to2/2.5,2 single-hit special mastery +1/level,3 both; same earned state/paid upgrades/foes/RNG; no acquisition claim"},"  "))
	print("POSITION CANDIDATES COMPLETE comparisons=",comparisons.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
