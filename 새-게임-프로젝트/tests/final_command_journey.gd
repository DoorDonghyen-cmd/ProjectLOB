extends "res://tests/transfer_roles_journey.gd"
const Commands=preload("res://redesign/central_guard.gd")
var choices: Array=[]
const VisiblePolicy=preload("res://tests/final_command_policy.gd")

func pick_action(m: Model) -> Dictionary:
	var base: Dictionary=super.pick_action(m)
	return VisiblePolicy.choose(m,base) if OS.get_environment("QA_FINAL_POLICY")=="visible" else base

func act(m: Model, action: Dictionary) -> bool:
	if action.kind=="eject" and action.has("indices"):return m.eject_magazine_rounds(action.indices)
	return super.act(m,action)

func choose_owned(c, mode: String) -> String:
	var preferred: Array=["tag_hot_mult","afterburner","opening","magazine_tail","support_link","igniter","lens","ordinary_chain","tag_low_mult"] if mode=="offense" else ["reload_vent","radiator","cooling_breech","chain_sink","reclaimer"]
	for id in preferred:
		if not c.s.parts.has(id) or c.is_equipped(id) or Live.Ammo.part_grade(id,c.model.s)>=2:continue
		var proposed: Array=c.equipped_parts().duplicate();proposed[proposed.find("siege_drive")]=id
		if Live.Ammo.valid_part_set(c.s.gun,proposed,c.model.s):return str(id)
	return ""

func run() -> void:
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	var root_path: String=OS.get_environment("QA_OUTPUT_DIR")
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_FINAL_CASES")))
	var variants: Array=[0,6,7] if OS.get_environment("QA_FINAL_VARIANTS").is_empty() else Array(OS.get_environment("QA_FINAL_VARIANTS").split(",")).map(func(v):return int(v))
	for item in index.cases:
		for variant in variants:
			var shuffles: Array=["original","43"] if OS.get_environment("QA_FINAL_SHUFFLES").is_empty() else Array(OS.get_environment("QA_FINAL_SHUFFLES").split(","))
			for shuffle in shuffles:
				for loadout in ["keep","offense","cooling"]:
					reset_metrics();point_candidates=[];point_results=[];cooling_changes=[];audits=[];response_stats={};swapped_regions=[];preparation_choices=[]
					preparation_mode=false;natural_mode="timed";point_mode="";gun=item.gun;seed_value=394886
					acquisition="focus" if item.id.contains("_focus_") else "no_copy" if item.id.contains("_no_copy_") else "mixed"
					growth_arm="mixed";arm="build";output=root_path.path_join(item.id+"_"+str(variant)+"_"+shuffle+"_"+loadout)
					DirAccess.make_dir_recursive_absolute(output)
					var c:=Live.new();if not check(c.restore(item.prelude),"actual floor8 reward save restores"):continue
					check(c.s.phase=="reward" and c.can_manage_parts(),"legal public management before final entry")
					var old: Array=c.equipped_parts().duplicate();var owned: Array=c.s.parts.duplicate();var credits: int=c.s.credits
					var incoming: String=""
					if loadout!="keep":
						incoming=choose_owned(c,loadout)
						if incoming.is_empty():
							choices.append({"case":item.id,"loadout":loadout,"available":false,"owned":owned});continue
						if not check(c.replace_part("siege_drive",incoming),"actual legal owned rare replacement"):continue
						check(c.s.parts==owned and c.s.credits==credits,"part swap grants no card/credit/star")
					choices.append({"case":item.id,"variant":variant,"shuffle":shuffle,"loadout":loadout,"available":true,"incoming":incoming,"before":old,"after":c.equipped_parts(),"credits":credits})
					var seed_text: String=str(item.final_draw) if shuffle=="original" else shuffle
					c.draw_seed_for_replay=func():return seed_text
					Commands.final_variant_for_qa=variant
					var start: Dictionary=growth_status(c)
					var result: Dictionary=await journey(c,0)
					result.merge({"case":item.id,"variant":variant,"shuffle":shuffle,"loadout":loadout,"incoming":incoming,"start":start,"audits":audits.duplicate(true),"policy":OS.get_environment("QA_FINAL_POLICY")},true)
					check(not rows.any(func(r):return r.used_search),"no future-draw search in final continuation")
					if loadout!="keep":check(not c.equipped_parts().has("siege_drive"),"owned rare path stays without the drive")
					continued_runs.append(result)
					FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
					print("FINAL JOURNEY ",item.id," v",variant," ",shuffle," ",loadout," phase=",result.end.phase," battles=",rows.size())
	Commands.final_variant_for_qa=0
	FileAccess.open(root_path.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"runs":continued_runs,"choices":choices,"checks":checks,"failures":failures,"scope":"actual floor8 settled-combat reward save to final outcome; public owned rare swaps/rewards/route only, no grants, no tools/future draw search; absence in owned stock is recorded as unavailable"},"  "))
	print("FINAL COMMAND JOURNEY COMPLETE runs=",continued_runs.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
