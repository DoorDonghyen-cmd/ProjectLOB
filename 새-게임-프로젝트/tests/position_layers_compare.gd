extends "res://tests/transfer_roles_compare.gd"

func entry(item: Dictionary, layer: int, shuffle: String):
	var c=super.entry(item,5,shuffle)
	if c==null:return null
	if layer==0 and shuffle=="original" and item.current_acquisition:
		var original: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(item.source)).combat
		check(original.enemies==JSON.parse_string(JSON.stringify(c.model.s.enemies)) and original.magazine==c.model.s.magazine and original.rng_state==c.model.s.rng_state,"current earned entry recreates exact foes/clip/RNG")
	for id in (["opening"] if layer&1 else [])+(["third_striker"] if layer&2 else [])+(Live.Ammo.DRIVE_PARTS if layer&8 else []):
		c.model.s.equipped_parts.erase(id);c.s.equipped_parts.erase(id)
		if c.model.s.part==id:c.model.s.part="none"
	if layer&4:c.model.s.mastery={}
	var restored:=Model.new()
	check(restored.restore_state(JSON.parse_string(c.model.serialized_state())),"subtracted combat state is valid; diagnostic only, no purchase")
	return c

func run() -> void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_POSITION_CASES")))
	var filter: String=OS.get_environment("QA_POSITION_FILTER")
	for item in index.cases:
		if not filter.is_empty() and not item.id.contains(filter):continue
		var layers: Array=[0,1,2,4,3,7,8] if OS.get_environment("QA_POSITION_VARIANTS").is_empty() else Array(OS.get_environment("QA_POSITION_VARIANTS").split(",")).map(func(v):return int(v))
		for layer in layers:
			for shuffle in ["original","43"]:
				for policy in ["routine","aware"]:
					var row: Dictionary=measure(item,layer,shuffle,policy)
					row.layer=layer;row.provenance=item.provenance
					comparisons.append(row)
		print("POSITION LAYERS ",item.id," comparisons=",comparisons.size())
		await process_frame
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"comparisons":comparisons,"checks":checks,"failures":failures,"scope":"current topology5 always active; mask1 remove opening,2 third,4 mastery,3 position pair,7 all three,8 drives; combat-only same-state subtraction, not paid/acquired choices"},"  "))
	print("POSITION LAYERS COMPLETE comparisons=",comparisons.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
