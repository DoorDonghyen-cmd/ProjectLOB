extends "res://tests/late_response_selective.gd"
## Declared counterfactual factorial, not naturally acquired alternative builds.
## Same active encounter/cards/HP/RNG: core, other modules, and mastery separately.
var samples: Array = []
func act(m: Model, action: Dictionary) -> bool:
	var accepted: bool = super.act(m,action)
	if accepted and m==battle_model and action.kind=="fire":
		for shot in m.s.history.back().detail.get("results",[]):
			if shot.has("math") and not shot.get("intercept",false): samples.append(shot.duplicate(true))
	return accepted

func run() -> void:
	study_root=OS.get_environment("QA_JOURNEY_ROOT")
	var base:=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_OWNED_TOOLS","0")
	var outcomes: Array=[]
	for weapon in ["single","amplifier","deadbolt"]:
		for shuffle in [17,43]:
			var folder:=study_root.path_join("response_release/mid_%s_r3_keep_%d" % [weapon,shuffle])
			var original: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("result.json")))
			var chosen: Array=[]
			for region in [4,5,6]:
				var candidates: Array=original.battles.filter(func(b):return int(b.display_region)==region and (b.kind=="boss" if region==6 else b.kind!="boss"))
				chosen.append(candidates.front() if region!=5 else candidates[mini(1,candidates.size()-1)])
			for reference in chosen:
				var filename:="entry_%d_%d_%d.json" % [int(reference.raw_region),int(reference.before.floor),int(reference.before.node)]
				var source:=folder.path_join(filename)
				for mask in range(8):
					reset_metrics(); samples=[]; gun=weapon; arm="build"
					var c:=Live.new()
					if not check(c.restore(source),"actual same late encounter restores"):continue
					var before: Dictionary=growth_status(c)
					var original_magazine: Array=c.model.s.magazine.duplicate()
					var rng: String=c.model.s.rng_state
					var original_enemies: Array=c.model.s.enemies.duplicate(true)
					if mask&1 or mask&2:
						c.s.equipped_parts=c.equipped_parts().filter(func(id):return (not Live.Ammo.DRIVE_PARTS.has(id) if mask&1 else true) and (Live.Ammo.DRIVE_PARTS.has(id) if mask&2 else true))
						c._sync_equipped_parts()
					if mask&4:c.model.s.mastery={}
					check(c.model.s.magazine==original_magazine and c.model.s.rng_state==rng and c.model.s.enemies==original_enemies,"intervention preserves loaded rounds, RNG and enemies")
					if not check(Model.new().restore_state(JSON.parse_string(c.model.serialized_state())),"counterfactual remains model-valid"):continue
					seed_value=int(c.s.seed)
					output=base.path_join("%s_%d_r%d_%d" % [weapon,shuffle,int(reference.display_region),mask]);DirAccess.make_dir_recursive_absolute(output)
					var won: bool=await fight_step(c)
					var battle: Dictionary=rows.back().duplicate(true)
					if mask==0:check(battle.shots==reference.shots and battle.turns==reference.turns and battle.phase==reference.phase,"full replay matches primary reference")
					outcomes.append({"gun":weapon,"shuffle":shuffle,"region":reference.display_region,"source":source,"mask":mask,"remove_core":bool(mask&1),"remove_modules":bool(mask&2),"remove_mastery":bool(mask&4),"start":before,"after_intervention":growth_status(c),"won":won,"battle":battle,"samples":samples.duplicate(true)})
					print("POWER DIAG ",weapon,"/",shuffle," r",reference.display_region," mask",mask," won=",won," shots=",battle.shots," turns=",battle.turns)
	FileAccess.open(base.path_join("diagnostic.json"),FileAccess.WRITE).store_string(JSON.stringify({"outcomes":outcomes,"checks":checks,"failures":failures,"scope":"2^3 factorial at exact active encounters; no natural acquisition claim; full replay matches reference"},"  "))
	print("LATE POWER DIAGNOSTIC checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
