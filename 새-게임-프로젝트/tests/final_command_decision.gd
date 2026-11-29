extends "res://tests/final_command_compare.gd"
## One causal alternative at the first edit selected by the existing public policy.
## No future-draw search; the earned entry and all later decisions stay the same.
var decline_edit := false
var declined := false
var decision_points: Array=[]

func entry(item: Dictionary, variant: int, _shuffle: String):
	Commands.final_variant_for_qa=variant
	var c:=Live.new()
	if not check(c.restore(item.source),"same earned rare-loadout final entry restores"):return null
	if variant==0:
		for enemy in c.model.s.enemies+c.model.s.reinforcements:enemy.erase("final_command_version")
	return c

func pick_action(m: Model) -> Dictionary:
	var selected: Dictionary=super.pick_action(m)
	if policy_mode!="routine" and selected.kind=="eject" and not declined:
		var path: String=output.path_join("choice_%d_%s.json" % [Commands.final_variant_for_qa,"decline" if decline_edit else "accept"])
		check(active_campaign.save(path)==OK,"actual choice point is save valid")
		decision_points.append({"variant":Commands.final_variant_for_qa,"decline":decline_edit,"elapsed":int(m.s.turns)-battle_start_turn,"magazine":m.s.magazine.duplicate(),"heat":m.s.heat,"foes":m.s.enemies.duplicate(true),"offered_action":selected.duplicate(true),"source":path})
		declined=true
		if decline_edit:return {"kind":"fire","rounds":1,"reason":"decline this edit only; fire the current first cartridge"}
	return selected

func run() -> void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var study: String=OS.get_environment("QA_FINAL_CASES").get_base_dir()
	var item: Dictionary={"id":"earned_spike_focus_owned_rare","gun":"amplifier","role":"boss","region":4,"current_acquisition":true,"source":study.path_join("burst_owned1/amplifier_focus_394886_r3_normal_6_boss_10_original_offense/entry_4_10_41002.json")}
	for variant in [0,10]:
		for mode in ["routine","aware","decline_first_edit"]:
			decline_edit=mode=="decline_first_edit";declined=false
			var row: Dictionary=measure(item,variant,"original","routine" if mode=="routine" else "aware")
			row.mode=mode;comparisons.append(row)
	Commands.final_variant_for_qa=10
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"comparisons":comparisons,"decision_points":decision_points,"checks":checks,"failures":failures,"scope":"same actual earned final entry after public owned rare replacement; repeat, public aware policy, decline exactly its first edit then return to that policy; no hidden draw/tool use"},"  "))
	print("FINAL COMMAND DECISION COMPLETE comparisons=",comparisons.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
