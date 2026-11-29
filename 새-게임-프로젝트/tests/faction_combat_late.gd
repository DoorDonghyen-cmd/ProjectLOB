extends "res://tests/faction_combat_compare.gd"
## Targeted follow-up: the late absorber+support pack stacks two defenses.
func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/faction_counters_20261120/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	var previous: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../qa_runtime/faction_counters_20261120/compare/compare.json"))
	sources=previous.sources
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival")
	var results: Array=[]
	for weapon in ["single","amplifier","deadbolt"]:
		for baseline in [true,false]:
			var prepared=setup(weapon,5,"normal",baseline,4)
			if not check(prepared!=null,"late authored pack prepares"):continue
			var initial: Dictionary=prepared.campaign.model.s.duplicate(true)
			check(initial.enemies.any(func(e):return e.get("species","")=="patrol_absorber"),"late pack actually contains the shield-bearing receiver")
			for shuffle in [17,43,60]:
				for kind in ["keep","no_iron","iron","shatter","fire","support"]:
					var m:=Model.new();m.s=initial.duplicate(true)
					Cases.load_deck(m,variant_deck(m.s.deck,kind),shuffle)
					var result:=measured(m)
					result.merge({"gun":weapon,"baseline":baseline,"shuffle":shuffle,"variant":kind,"source":prepared.source,"deck":m.s.deck,"parts":m.s.get("equipped_parts",[])})
					results.append(result)
	FileAccess.open(output.path_join("late.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"comparisons":results,"scope":"paired direct-entry late third-region absorber/support formation using actual earned entry deck; no progression or free purchases claimed"},"  "))
	print("FACTION COMBAT LATE checks=%d failures=%d battles=%d"%[checks,failures.size(),results.size()])
	quit(0 if failures.is_empty() else 1)
