extends "res://tests/late_response_selective.gd"
## A single final terminal purchase, from the same naturally earned shop save.
## Preserve the original hold journey's next draw inputs; never search them.
func shop_step(c) -> bool:
	if growth_arm!="ammo": return super.shop_step(c)
	var index: int = c.s.offers.find_custom(func(o):return o.type=="ammo" and o.has("response_stock_version"))
	if not check(index>=0,"single response is actually offered"):return false
	var incoming: String = c.s.offers[index].id
	var removed := response_replacement(c,incoming)
	var money := int(c.s.credits)
	if not check(not removed.is_empty() and c.buy(index,removed),"one legal final response purchase"):return false
	receipt(c,"counter_ammo",money,{"id":incoming,"removed":removed})
	return check(c.leave(),"leave single-purchase final terminal")

func run() -> void:
	study_root=OS.get_environment("QA_JOURNEY_ROOT")
	var base := OS.get_environment("QA_OUTPUT_DIR")
	output=base
	var observations: Array=[]
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_WORKSHOP_RESERVE","12")
	for weapon in ["single","amplifier","deadbolt"]:
		for seed in [17,43]:
			var folder := study_root.path_join("response_release/mid_%s_r3_keep_%d" % [weapon,seed])
			var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("result.json")))
			var shops: Array = reference.audits.filter(func(a):return a.kind=="late_choice" and int(a.region)==6)
			var final_shop: Dictionary = shops.back()
			var at: int = reference.battles.find_custom(func(b):return int(b.before.node)==int(final_shop.node))
			if not check(at>=0,"real final-approach victory source"):continue
			var battle: Dictionary = reference.battles[at]
			var source := folder.path_join("exit_4_%d_%d.json" % [int(final_shop.floor),int(battle.before.node)])
			gun=weapon;arm="build"
			var c:=Live.new()
			if not check(c.restore(source),"earned final-approach source restores"):continue
			seed_value=int(c.s.seed)
			reset_metrics();growth_arm="keep"
			check(reward_step(c) and c.field_shop_ready() and c.open_field_shop(),"actual reward opens final counter terminal")
			var shop := base.path_join("%s_%d_shop.json" % [weapon,seed])
			check(c.save(shop)==OK,"common earned final shop saves")
			for choice in ["keep","parts","ammo"]:
				reset_metrics();audits=[];swapped_regions=[];draw_stream=[]
				growth_arm=choice;output=base.path_join("%s_%d_%s" % [weapon,seed,choice]);DirAccess.make_dir_recursive_absolute(output)
				c=Live.new()
				if not check(c.restore(shop),"same exact final shop restores"):continue
				draw_mode="stream";draw_seed=str(seed);draw_rng.seed=seed
				for i in range(at+1):draw_rng.randi()
				c.draw_seed_for_replay=_next_draw
				var start:=growth_status(c)
				var result: Dictionary=await journey(c,0)
				if choice=="keep" and OS.get_environment("QA_FORK_CHANGED_RULES")!="1":
					var expected: Array=reference.battles.slice(at+1).map(func(b):return [int(b.before.node),int(b.shots),int(b.turns),str(b.phase)])
					check(result.battles.map(func(b):return [int(b.before.node),int(b.shots),int(b.turns),str(b.phase)])==expected,"hold replay reproduces original remaining battles")
				observations.append({"gun":weapon,"shuffle":seed,"choice":choice,"source":shop,"start":start,"result":result,"audits":audits.duplicate(true),"draw_seeds":draw_stream.duplicate()})
	FileAccess.open(base.path_join("forks.json"),FileAccess.WRITE).store_string(JSON.stringify({"observations":observations,"checks":checks,"failures":failures,"changed_rules":OS.get_environment("QA_FORK_CHANGED_RULES")=="1","scope":"single purchase at exact final terminal, followed by common workshop policy; public survival actions; hold replay asserted when rules match the reference"},"  "))
	print("LATE RESPONSE FORKS checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
