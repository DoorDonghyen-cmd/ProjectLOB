extends "res://tests/ammo_growth_journey.gd"
## Controlled, single-fight ablation. This is not a naturally acquired run arm.
## Keep the exact loaded encounter and RNG; only remove equipment effects.
func run() -> void:
	study_root=OS.get_environment("QA_JOURNEY_ROOT")
	if not study_root.replace("\\","/").contains("/qa_runtime/ammo_growth_journey_20261122"):quit(2);return
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_OWNED_TOOLS","0")
	var reference:=OS.get_environment("QA_DIAG_FOLDER")
	var original: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(reference.path_join("result.json")))
	var final_battle: Dictionary=original.battles.back()
	var filename:="entry_4_10_%d.json" % int(final_battle.before.node)
	var source:=reference.path_join(filename)
	var base_output_dir:=OS.get_environment("QA_OUTPUT_DIR")
	var outcomes: Array=[]
	for variant in ["full","core_off","parts_off"]:
		var c:=Live.new()
		if not check(c.restore(source),"restore same final encounter"):continue
		var before_capacity:=c.model.capacity()
		var before_heat:=Live.Ammo.heat_limit(c.model.s)
		var before_magazine: Array=c.model.s.magazine.duplicate()
		var before_rng: String=c.model.s.rng_state
		if variant!="full":
			# Not an in-combat player command: this is a declared counterfactual
			# starting-equipment intervention. Do not change HP, cards, stars or money.
			c.s.equipped_parts=c.equipped_parts().filter(func(id):return not Live.Ammo.DRIVE_PARTS.has(id)) if variant=="core_off" else []
			c._sync_equipped_parts()
		# Removing the drive can increase capacity (its slot penalty is gone).
		# Keep the exact smaller loaded magazine; do not fill the new free slot.
		# Changed bounds are part of the intervention, and must remain save-valid.
		var bounds:={"capacity_before":before_capacity,"capacity_after":c.model.capacity(),"heat_before":before_heat,"heat_after":Live.Ammo.heat_limit(c.model.s)}
		check(c.model.s.magazine==before_magazine and c.model.s.rng_state==before_rng,"counterfactual preserves loaded rounds and RNG")
		if not Model.new().restore_state(JSON.parse_string(c.model.serialized_state())):
			outcomes.append({"variant":variant,"bounds":bounds,"skipped":"equipment removal cannot retain this exact initial state legally"});continue
		output=base_output_dir.path_join(variant);DirAccess.make_dir_recursive_absolute(output)
		var okay: bool=await fight_step(c)
		var observed: Dictionary=rows.back().duplicate(true)
		if variant=="full":check(observed.shots==final_battle.shots and observed.turns==final_battle.turns and observed.phase==final_battle.phase,"full final replay reproduces actual run")
		outcomes.append({"variant":variant,"bounds":bounds,"survived":okay,"equipped":c.equipped_parts(),"battle":observed})
	FileAccess.open(base_output_dir.path_join("diagnostic.json"),FileAccess.WRITE).store_string(JSON.stringify({"reference":reference,"source":source,"outcomes":outcomes,"checks":checks,"failures":failures,"scope":"controlled equipment ablation at exact final entry; full replay must match; not a natural-run win rate"},"  "))
	print("GROWTH DIAGNOSTIC checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
