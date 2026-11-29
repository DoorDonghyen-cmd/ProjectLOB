extends "res://tests/position_layers_compare.gd"
const Probe=preload("res://tests/position_layer_config.gd")
const CombatExport=preload("res://redesign/combat_log.gd")

func semantic(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary={}
		for key in value:
			if key in ["mastery","ordinal_factor"] and value.has("subtotal") and value.has("per_hit"):continue
			result[key]=semantic(value[key])
		return result
	if value is Array:return value.map(func(v):return semantic(v))
	return value

func receipt_rules() -> void:
	for gun_id in Model.Content.GUNS:
		for id in ["pierce_p1","precise_p1","charge"]:
			for ordinal in [0,1,2]:
				var c=Cases.make(0,1,"normal",gun_id)
				var m: Model=c.model
				m.s.equipped_parts=["opening","third_striker"];m.s.part="none"
				m.s.mastery={"pierce":2,"precise":2}
				m.s.enemies[0].hp=999;m.s.enemies[0].max_hp=999;m.s.enemies[0].barrier=0
				var r: Dictionary=m._shot(id,0,{"profile":m.shot_profile(id,m.s),"first":ordinal==0,"fired_count":ordinal,"last_attack":false})
				var attack: bool=Model.Content.is_attack(id)
				check(r.math.mastery==(4 if id=="pierce_p1" else 2 if id=="precise_p1" else 0),"ledger names the exact single/multi/support mastery input "+gun_id+id)
				check(r.math.ordinal_factor==((2 if ordinal==0 else 3 if ordinal==2 else 1) if attack else 1),"opening and third are separate and support carries no damage factor")
				check(r.math.part_factor==r.math.ordinal_factor,"combined factor has no imaginary opening-times-third stack")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	Probe.mode=0
	output=OS.get_environment("QA_OUTPUT_DIR")
	OS.set_environment("QA_POLICY","survival");OS.set_environment("QA_ASSISTED","0")
	OS.set_environment("QA_COMPARE_NO_TOOLS","1");OS.set_environment("QA_OWNED_TOOLS","0");OS.set_environment("QA_COUNTER_DECISIONS","both")
	receipt_rules()
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_POSITION_CASES")))
	var baseline: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_POSITION_BASELINE")))
	for item in index.cases:
		for policy in ["routine","aware"]:
			var row: Dictionary=measure(item,0,"original",policy)
			var old: Dictionary=baseline.comparisons.filter(func(b):return b.layer==0 and b.case==row.case and b.shuffle==row.shuffle and b.policy==row.policy)[0]
			for key in ["phase","loss","shots","turns","counts","minimum_distance","timeline","patterns"]:
				check(semantic(old[key])==semantic(JSON.parse_string(JSON.stringify(row[key]))),"ledger preserves exact semantic replay "+key)
			comparisons.append(row)
		var c:=Live.new();check(c.restore(item.source),"old earned save restores without filling historical math fields")
		var before: Dictionary=JSON.parse_string(c.model.serialized_state())
		var path: String=output.path_join("roundtrip.json")
		check(c.save(path)==OK,"existing save suspends unchanged")
		var resumed:=Live.new();check(resumed.restore(path) and JSON.parse_string(resumed.model.serialized_state())==before,"existing action history/clip/RNG roundtrip exactly")
		check(c.model.fire(),"actual earned public fire after ledger patch")
		var actual: Array=c.model.s.history.back().detail.results
		check(actual.all(func(r):return not r.get("hit",false) or r.math.has("mastery") and r.math.has("ordinal_factor")),"new public fire includes both factor inputs")
		var exported: Dictionary=JSON.parse_string(CombatExport.snapshot(c.s,c.model.s))
		check(exported.actions.back().detail.results==JSON.parse_string(JSON.stringify(actual)),"export preserves exact new receipts")
		check(c.save(path)==OK and resumed.restore(path) and JSON.parse_string(resumed.model.serialized_state())==JSON.parse_string(c.model.serialized_state()),"new receipt fields survive campaign resume")
		await process_frame
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"comparisons":comparisons,"scope":"numeric probe mode0;7 guns/attack+support/first+third+normal, exact existing44 combat replays ignoring only two new metadata fields; old/new campaign saves and log export"},"  "))
	print("POSITION LEDGER RULES COMPLETE comparisons=",comparisons.size()," checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
