extends "res://tests/build_identity_journey.gd"
const Context=preload("res://redesign/build_supply.gd")
var supply_variant:="new"

func plan()->Dictionary:
	var result:Dictionary=super.plan().duplicate(true)
	# The actual burn-conditional rare part belongs to this acquisition intent.
	# Apply the same public choice to old and new supply; no combat policy change.
	if intent=="control":result.parts.insert(2,"tag_burning_mult")
	if intent=="control" and OS.get_environment("QA_SUPPLY_PLAN")=="control_first":
		result.families=["disrupt","push"]
		result.supports=["bore","cool","pierce","arc"]
		result.parts=["rammer","momentum","tag_control_mult","cooling_breech","radiator","coil","tag_burning_mult","igniter"]
	return result

func shop_step(c)->bool:
	var path:String=output.path_join("shop_r%d_f%d_%d.json"%[c.region_number(),int(c.s.floor),transactions.size()])
	check(c.save(path)==OK,"earned pending shop saves")
	var before:String=c.model.serialized_state()
	var restored:=Live.new()
	check(restored.restore(path),"earned shop cold-restores")
	check(JSON.parse_string(JSON.stringify(restored.s.offers))==JSON.parse_string(JSON.stringify(c.s.offers)) and JSON.parse_string(restored.model.serialized_state())==JSON.parse_string(before),"pending stock and combat RNG survive restore without reroll")
	decisions_log.append({"kind":"supply_quote","region":c.region_number(),"floor":c.s.floor,"node":c.s.node,"field":c.field_shop_active(),"weights":Context.weights(c.model.s,Live.Ammo),"offers":c.s.offers.duplicate(true),"source":path})
	return super.shop_step(c)

func reward_step(c)->bool:
	if c.boss_loot():
		var choices:Array=c.boss_ammo_options().duplicate()
		var path:String=output.path_join("reward_r%d_f%d.json"%[c.region_number(),int(c.s.floor)])
		check(c.save(path)==OK,"earned pending boss reward saves")
		var restored:=Live.new()
		check(restored.restore(path) and restored.boss_ammo_options()==choices,"pending boss options survive cold restore")
	return super.reward_step(c)

func journey(c,stop_region:int)->Dictionary:
	var result:Dictionary=await super.journey(c,stop_region)
	result.supply_variant=supply_variant
	return result

func run()->void:
	supply_variant=OS.get_environment("QA_SUPPLY_VARIANT")
	Context.legacy_for_qa=supply_variant=="old"
	var source:String=OS.get_environment("QA_SUPPLY_SOURCE")
	if source.is_empty():
		await super.run()
		return
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/build_identity_20261125/"):quit(2);return
	OS.set_environment("QA_ASSISTED","0");OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_COUNTER_DECISIONS","both")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_WORKSHOP_RESERVE","0")
	output=OS.get_environment("QA_OUTPUT_DIR");intent=OS.get_environment("QA_BUILD_INTENT");seed_value=int(OS.get_environment("QA_SEED"))
	gun="single";acquisition="mixed";growth_arm="mixed";arm="build";draw_rng.seed=seed_value
	var c:=Live.new()
	if not check(c.restore(source),"same genuinely earned region-three fork restores"):quit(1);return
	var encounter:Dictionary=c.model.s.history.filter(func(h):return h.action=="encounter").back()
	var wanted:String=str(encounter.detail.draw_seed)
	var found:=false
	for i in range(100):
		var seed_text:=str(draw_rng.randi())
		if seed_text==wanted:found=true;break
	check(found,"resume exact original future encounter-seed stream")
	c.draw_seed_for_replay=_next_draw
	var start:Dictionary=growth_status(c)
	var result:Dictionary=await journey(c,0)
	for sample in samples.filter(func(s):return s.kind=="boss"):
		for mode in ["routine","aware"]:comparisons.append(measure_entry(sample,mode))
	result.merge({"intent":intent,"seed":seed_value,"source":source,"start":start,"decisions":decisions_log,"audits":audits,"draw_stream":draw_stream,"samples":samples,"comparisons":comparisons,"checks":checks,"failures":failures,"scope":"same real earned fork, original next-encounter draw stream; actual priced acquisition commands; no grants/search"},true)
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("BUILD SUPPLY FORK COMPLETE ",intent,"/",seed_value," ",supply_variant," completed=",result.completed," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
