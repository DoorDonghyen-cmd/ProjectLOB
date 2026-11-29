extends "res://tests/transfer_roles_compare.gd"
const Commands=preload("res://redesign/central_guard.gd")
var no_core := false
const VisiblePolicy=preload("res://tests/final_command_policy.gd")

func _command(m: Model, action: Dictionary) -> bool:
	if action.kind=="eject" and action.has("indices"):return m.eject_magazine_rounds(action.indices)
	return super._command(m,action)

func pick_action(m: Model) -> Dictionary:
	var base: Dictionary=super.pick_action(m)
	return VisiblePolicy.choose(m,base) if OS.get_environment("QA_FINAL_POLICY")=="visible" and policy_mode!="routine" else base

func entry(item: Dictionary, variant: int, shuffle: String):
	Commands.final_variant_for_qa=variant
	var c=super.entry(item,5,shuffle)
	if c==null:return null
	if variant==0 and shuffle=="original":
		var original: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(item.source)).combat
		check(original.enemies==JSON.parse_string(JSON.stringify(c.model.s.enemies)) and original.magazine==c.model.s.magazine and original.rng_state==c.model.s.rng_state,"current final source rebuild preserves foes/clip/RNG")
	if no_core:
		for id in Live.Ammo.DRIVE_PARTS:
			c.model.s.equipped_parts.erase(id);c.s.equipped_parts.erase(id)
			if c.model.s.part==id:c.model.s.part="none"
	return c

func run() -> void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_FINAL_CASES")))
	var variants: Array=[0,1,2,3,4,5] if OS.get_environment("QA_FINAL_VARIANTS").is_empty() else Array(OS.get_environment("QA_FINAL_VARIANTS").split(",")).map(func(v):return int(v))
	for item in index.cases:
		for variant in variants:
			for shuffle in ["original","43","9811"]:
				for policy in ["routine","aware"]:
					var row: Dictionary=measure(item,variant,shuffle,policy)
					row.no_core=no_core
					comparisons.append(row)
		print("FINAL COMMAND ",item.id," comparisons=",comparisons.size())
		await process_frame
	Commands.final_variant_for_qa=0
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"comparisons":comparisons,"checks":checks,"failures":failures,"scope":"same earned map6 final entries; HP/resources/period4+6 unchanged; variants0 baseline,1 advance4,2 advance8,3 advance12,4 rally8,5 advance8+rally8; original/43/9811 draw, public policies, no tools or future draws"},"  "))
	print("FINAL COMMAND COMPLETE comparisons=",comparisons.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
