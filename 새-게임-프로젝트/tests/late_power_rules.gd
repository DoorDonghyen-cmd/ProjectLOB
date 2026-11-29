extends SceneTree
const Live = preload("res://redesign/live_campaign.gd")
const Model = preload("res://redesign/model.gd")
const Engines = preload("res://redesign/damage_engines.gd")
const Forecast = preload("res://redesign/forecast.gd")
var checks := 0
var failures: Array = []
func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:failures.append(label);print("FAIL: "+label)
	return ok
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var sample:={"parts_version":1,"combat_revision":2,"engine":{"levels":{"siege_drive":0}}}
	for star in range(3):
		sample.engine.levels.siege_drive=4*star
		check(Engines.percent(sample,["siege_drive"],1,false)==200+30*star,"current siege star factor "+str(star))
		check(Engines.percent(sample,["siege_drive"],2,false)==100,"multi-hit still excludes siege factor "+str(star))
		check(Engines.value(sample,"siege_drive")=="단타 ×"+Engines.factor(200+30*star),"shared card value follows actual factor")
	var legacy:=sample.duplicate(true);legacy.erase("parts_version")
	check(Engines.percent(legacy,["siege_drive"],1,false)==320,"older revised drive retains x3.2")
	legacy.combat_revision=0
	check(Engines.percent(legacy,["siege_drive"],1,false)==400,"old unrevised drive retains x4")
	sample.growth_structure_version=2
	check(Engines.siege_overflow(sample,10)==8 and Engines.siege_overflow(sample,1)==1,"75 percent one-time carry unchanged")
	for gun in ["single","amplifier","deadbolt"]:
		for seed in [17,43]:
			var folder:=OS.get_environment("QA_JOURNEY_ROOT").path_join("response_release/mid_%s_r3_keep_%d" % [gun,seed])
			var original: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("result.json")))
			var final_battle: Dictionary=original.battles.back()
			var source:=folder.path_join("entry_4_10_%d.json" % int(final_battle.before.node))
			var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(source))
			var before:=JSON.stringify(data)
			var c:=Live.new()
			if not check(c.restore_state(data),"actual existing final source loads "+gun+str(seed)):continue
			check(JSON.stringify(data)==before,"loading leaves caller save unchanged")
			check(c.model.s.engine.levels==data.combat.engine.levels and c.model.s.mastery==data.combat.mastery and c.s.credits==data.campaign.credits and c.model.s.deck==data.combat.deck,"existing stars, mastery, money and rounds preserved")
			check(Engines.percent(c.model.s,["siege_drive"],1,false)==260,"existing star2 uses the shared current factor")
			var serialized:=c.model.serialized_state()
			var preview:=Forecast.analyze(c.model.s,true)
			check(c.model.serialized_state()==serialized,"forecast does not consume state or RNG")
			check(c.model.fire() and c.model.s.enemies==preview.enemies,"actual fire matches forecast at earned final entry")
			check(Model.new().restore_state(JSON.parse_string(c.model.serialized_state())),"real post-fire model round trip")
			c.sync_combat()
			var saved:=OS.get_environment("QA_OUTPUT_DIR").path_join("%s_%d.json" % [gun,seed])
			check(c.save(saved)==OK and Live.new().restore(saved),"full campaign round trip after adjusted firing")
	print("LATE POWER RULES checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
