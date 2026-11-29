extends "res://tests/deadbolt_decision_journey.gd"
## Controlled card x actual progression x public heat policy at identical encounters.
## The copied card/progression state is a declared diagnostic, not a paid run.
const ZONES := ["deck","hand","draw","discard","magazine","plan","plan_load_order","prepared","held_front","magazine_loaded"]
func run()->void:
	study_root=OS.get_environment("QA_JOURNEY_ROOT")
	var base: String=OS.get_environment("QA_OUTPUT_DIR")
	var findings: Array=[]
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_OWNED_TOOLS","0")
	for seed in [17,43]:
		var one_dir:=study_root.path_join("counter_release/mid_deadbolt_r3_mixed_%d" % seed)
		var two_dir:=study_root.path_join("counter_release/mid_deadbolt_r3_ammo_%d" % seed)
		var one: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(one_dir.path_join("result.json")))
		var two: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(two_dir.path_join("result.json")))
		for site in [[4,7],[5,2],[6,8]]:
			var at: int=one.battles.find_custom(func(b):return int(b.display_region)==site[0] and int(b.before.floor)==site[1])
			var reference: Dictionary=one.battles[at]
			var filename:="entry_%d_%d_%d.json" % [int(reference.raw_region),int(reference.before.floor),int(reference.before.node)]
			var raw_one: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(one_dir.path_join(filename)))
			var raw_two: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(two_dir.path_join(filename)))
			check(raw_one.combat.enemies==raw_two.combat.enemies and raw_one.combat.rng_state==raw_two.combat.rng_state and raw_one.combat.weapon_role_trial==raw_two.combat.weapon_role_trial,"reference enemy/RNG/seal positions match")
			for zone in ZONES:
				var normalized: Array=raw_two.combat.get(zone,[]).duplicate()
				for i in range(normalized.size()):
					if normalized[i]=="pierce_p1_g1":normalized[i]="pierce_p1"
				check(normalized==raw_one.combat.get(zone,[]),"reference differs by the one cartridge in "+zone)
			for mask in range(8):
				reset_metrics();response_stats={};cooling_changes=[];gun="deadbolt";arm="build";seed_value=int(raw_one.campaign.seed)
				var c:=Live.new()
				if not check(c.restore_state(raw_one),"actual one-purchase encounter restores"):continue
				if mask&1:
					for zone in ZONES:
						if c.model.s.has(zone):c.model.s[zone]=raw_two.combat.get(zone,[]).duplicate()
				if mask&2:
					c.model.s.engine.levels=raw_two.combat.engine.levels.duplicate(true)
					c.model.s.shop_upgraded_parts=raw_two.combat.shop_upgraded_parts.duplicate()
				OS.set_environment("QA_DEADBOLT_HEAT","1" if mask&4 else "0")
				OS.set_environment("QA_DEADBOLT_BUDGET","0")
				check(Model.new().restore_state(JSON.parse_string(c.model.serialized_state())),"controlled model remains save valid")
				var start: Dictionary=growth_status(c)
				var profile: Dictionary={}
				for id in ["pierce_p1","pierce_p1_g1"]:
					profile[id]={"damage":Live.Ammo.damage(id,c.model.s),"heat":Live.Ammo.heat_delta(id,c.model.s),"hits":Live.Ammo.hit_count(id,c.model.s),"penetration":Live.Ammo.penetration(id,c.model.s)}
				output=base.path_join("seed%d_r%d_f%d_mask%d" % [seed,site[0],site[1],mask]);DirAccess.make_dir_recursive_absolute(output)
				var won: bool=await fight_step(c)
				var battle: Dictionary=rows.back().duplicate(true)
				if mask==0:check(battle.shots==reference.shots and battle.turns==reference.turns and battle.phase==reference.phase,"original one-purchase replay matches recorded encounter")
				findings.append({"seed":seed,"site":site,"mask":mask,"source_one":one_dir.path_join(filename),"source_two":two_dir.path_join(filename),"start":start,"profile":profile,"won":won,"battle":battle,"cooling_changes":cooling_changes.duplicate(true)})
				print("SECOND DIAG ",seed," ",site," mask",mask," ",won," shots=",battle.shots," turns=",battle.turns)
	FileAccess.open(base.path_join("diagnostic.json"),FileAccess.WRITE).store_string(JSON.stringify({"findings":findings,"checks":checks,"failures":failures,"scope":"same one-purchase enemy/tool/RNG start; independently copy only the second cartridge, actual alternative star progression, and visible cooling choice; counterfactual diagnostic, not natural acquisition"},"  "))
	print("SECOND COUNTER DIAGNOSTIC checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
