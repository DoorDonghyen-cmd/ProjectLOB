extends "res://tests/garden_pressure_rules.gd"
const Engines=preload("res://redesign/damage_engines.gd")
const Builder=preload("res://redesign/campaign_content.gd")
var evidence: Array=[]

func fixture(mask: int, parts: Array = ["siege_drive"]) -> Model:
	Engines.transfer_variant_for_qa=mask
	var m: Model=Cases.make(0).model
	m.s.equipped_parts=parts.duplicate();m.s.part="none"
	m.s.enemies=[Builder._enemy(["runner",5,0,0,20]),Builder._enemy(["wall",80,0,0,30]),Builder._enemy(["runner",80,0,0,40])]
	m.s.reinforcements=[];m.s.encounter_total=3;m.s.deployed=3
	Cases.load_deck(m,Array(["basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2"]),17)
	return m

func hit(m: Model,id: String = "basic_p2", target: int = 0, pen: int = 0, context: Dictionary = {}) -> Dictionary:
	var profile: Dictionary=m.shot_profile(id,m.s);profile.damage=10;profile.pen=pen
	var params: Dictionary={"profile":profile,"first":false,"last":false,"last_attack":false,"fired_count":0}
	params.merge(context,true)
	return m._shot(id,target,params)

func boost(m: Model,factor: int = 1, hot: bool = false) -> void:
	m.s.buff=Model.AttackBoosts.prepare({},2 if factor==1 else 0,factor,2,false,hot)

func math_rules() -> void:
	var records: Array=[]
	for prepared in [false,true]:
		for mask in [0,7]:
			var m:=fixture(mask)
			if prepared:boost(m)
			var r:=hit(m)
			check(r.math.raw==(24 if prepared else 20) and r.engine_percent==200,"first-target single factor unchanged "+str(mask)+str(prepared))
			check(r.damage==5,"first target receives same HP damage")
			check(r.relay_damage==(15 if prepared else 12) if mask==0 or prepared else r.relay_damage==0,"overflow requires support in new rules only")
			records.append({"mask":mask,"prepared":prepared,"receipt":r})
	var m:=fixture(7);boost(m,2)
	check(hit(m).relay_damage>0,"real factor layer also prepares overflow")
	m=fixture(7);boost(m,1,true)
	var cold:=hit(m)
	check(cold.get("boost_hot_failed",false) and cold.relay_damage==0,"unmet hot support does not falsely prepare transfer")
	m=fixture(7,["siege_drive","third_striker"])
	var automatic:=hit(m,"basic_p2",0,0,{"fired_count":2})
	check(automatic.math.raw>=60 and automatic.relay_damage==0,"automatic third-cartridge factor keeps direct force without granting preparation")
	for armor in [0,5]:
		for penetration in [0,5]:
			m=fixture(7);boost(m);m.s.enemies[1].def=armor
			var r:=hit(m,"pierce_p2",0,penetration)
			check(r.secondary[0].damage==(7 if armor==5 and penetration==0 else 15),"receiver armor and original penetration still apply")
	m=fixture(7);boost(m);m.s.enemies[1].barrier=1
	var shield:=hit(m)
	check(shield.relay_damage==0 and shield.secondary[0].blocked_hits==1 and m.s.enemies[1].barrier==0 and m.s.enemies[2].hp==80,"shield absorbs the carry including the last layer; no continuation behind it")
	m=fixture(7);boost(m)
	m.s.enemies[1].hp=0;m.s.enemies[1].species="mold_worker";m.s.enemies[1].wreckage=2
	var debris:=hit(m)
	check(debris.secondary[0].get("wreckage_hit",0)==1 and m.s.enemies[2].hp==80,"wreckage absorbs prepared carry before a rear living target")
	# Remainder-hit engine is a separate mechanic, unaffected by all overflow rules.
	var volleys: Array=[]
	for mask in [0,7]:
		m=fixture(mask,["volley_drive"])
		volleys.append(hit(m,"precise_p2"))
	check(same(volleys[0],volleys[1]) and volleys[1].secondary.any(func(e):return e.kind=="relay"),"volley remainder is byte-equivalent in resolved receipts")
	evidence.append({"case":"direct and prepared carry","shots":records,"blocked":shield,"debris":debris})

func topology_rules() -> void:
	for mask in [0,5]:
		var m:=fixture(mask)
		m.s.enemies[0].hp=80;m.s.enemies[0].distance=10
		m.s.enemies[1].hp=1;m.s.enemies[1].distance=20
		m.s.enemies[2].distance=30
		var r:=hit(m,"bypass",1)
		check(r.target==1 and r.secondary[0].target==(0 if mask==0 else 2),"bypass carry cannot bounce toward player under new rules")
		check(r.secondary[0].impact_distance==20 and r.secondary[0].target_distance==(10 if mask==0 else 30),"receipt identifies actual carry geometry")
	var m:=fixture(5);m.s.enemies[1].distance=20
	check(hit(m).secondary[0].target==1,"same-depth formation is still a valid carry target")
	check(hit(fixture(5)).relay_damage==12,"production preserves unprepared ordinary single-hit overflow")
	check(hit(fixture(5,["siege_drive","third_striker"]),"basic_p2",0,0,{"fired_count":2}).relay_damage>0,"production preserves automatic part-enhanced overflow")

func projectile_rules() -> void:
	for mask in [0,5]:
		Engines.transfer_variant_for_qa=mask
		var c=Cases.make(3,1,"boss")
		var m: Model=c.model
		m.s.equipped_parts=["siege_drive"]
		Cases.load_deck(m,Array(["basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2"]),17)
		var source: int=m.s.enemies.find_custom(func(e):return e.kind=="spitter")
		check(source>=0,"real pressure source exists")
		Model.Ranged._launch(m.s,source,0);m.s.projectiles[0].distance=10
		boost(m)
		var hp: int=m.s.enemies.reduce(func(n,e):return n+int(e.hp),0)
		var expected:=Forecast.analyze(m.s,true)
		check(m.fire(),"real intercept fire")
		var r: Dictionary=m.s.history.back().detail.results[0]
		check(r.get("intercept",false),"normal intercept damage and effect still work")
		check(int(m.s.enemies.reduce(func(n,e):return n+int(e.hp),0))==hp if mask==5 else int(m.s.enemies.reduce(func(n,e):return n+int(e.hp),0))<hp,"one-HP projectile does not become an enemy damage source")
		check(same(expected.enemies,m.s.enemies) and expected.phase==m.s.phase,"intercept plus transfer matches actual forecast")
		roundtrip(m,"public intercept "+str(mask))
		# Same valid source, but now an ordinary enemy is in front of the projectile.
		c=Cases.make(3,1,"boss");m=c.model;m.s.equipped_parts=["siege_drive"]
		Cases.load_deck(m,Array(["basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2","basic_p2"]),17)
		source=m.s.enemies.find_custom(func(e):return e.kind=="spitter")
		var front: int=m.s.enemies.find_custom(func(e):return int(e.get("barrier",0))==0 and e.kind!="spitter")
		for e in m.s.enemies:e.distance=50
		m.s.enemies[front].distance=10;m.s.enemies[front].hp=1
		Model.Ranged._launch(m.s,source,0);m.s.projectiles[0].distance=15
		boost(m)
		check(m.fire(),"real enemy hit in front of pressure")
		check(Model.Ranged.active(m.s).size()==(0 if mask==0 else 1),"enemy overflow cannot provide a free pressure interception")
		roundtrip(m,"pressure remains separate "+str(mask))

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	math_rules();topology_rules();projectile_rules()
	for gun in Model.Content.GUNS:
		for region in [0,1,5,2,3,4]:
			Engines.transfer_variant_for_qa=0
			var old=Cases.make(region,1,"normal",gun)
			Engines.transfer_variant_for_qa=5
			var current=Cases.make(region,1,"normal",gun)
			var body: Dictionary=current.model.s.duplicate(true);body.erase("engine_transfer_version")
			for row in body.history:
				if row.action=="encounter":row.detail.erase("engine_transfer_version")
			check(same(body,old.model.s),"same entry state/clip/RNG except transfer marker "+gun+str(region))
			roundtrip(old.model,"old transfer "+gun+str(region));roundtrip(current.model,"new transfer "+gun+str(region))
			var before: String=current.model.serialized_state();var expected:=Forecast.analyze(current.model.s,true)
			check(before==current.model.serialized_state(),"forecast does not consume state/RNG")
			check(current.model.fire(),"public current entry accepts fire")
			if gun!="scatter":check(same(expected.enemies,current.model.s.enemies) and expected.phase==current.model.s.phase,"actual entry fire equals forecast")
			roundtrip(current.model,"post-fire transfer "+gun+str(region))
	var c=Cases.make(0)
	for value in [true,1.5,2,-1,"1"]:
		var invalid: Dictionary=c.model.s.duplicate(true);invalid.engine_transfer_version=value
		check(not Model.new().restore_state(invalid),"reject malformed transfer revision "+str(value))
	var entries: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_TRANSFER_CASES")))
	for item in entries.cases:
		var actual:=Live.new();check(actual.restore(item.source),"old actual campaign restores")
		var before: Dictionary=actual.model.s.duplicate(true)
		var path: String=OS.get_environment("QA_OUTPUT_DIR").path_join("roundtrip.json")
		check(actual.save(path)==OK,"old earned campaign suspends")
		var resumed:=Live.new();check(resumed.restore(path) and same(resumed.model.s,before),"old campaign resumes exact transfer/clip/RNG")
		actual.draw_seed_for_replay=func():return "43"
		actual._begin_combat(actual.node())
		check(actual.model.fire(),"new earned entry actually fires")
		check(actual.save(path)==OK and resumed.restore(path) and same(resumed.model.s,actual.model.s),"new campaign keeps transfer revision across restart")
	Engines.transfer_variant_for_qa=5
	var final:=fixture(5)
	for star in [0,1,2]:
		final.s.engine.levels.siege_drive=4*star
		var spec: Dictionary=Model.Content.part_spec("siege_drive",final.s)
		check(spec.value.contains("뒤쪽으로 전달") and spec.text.contains("같은 위치나 뒤쪽") and spec.text.contains("요격하지 않습니다"),"final card and details explain actual transfer at every star")
		check(not spec.text.contains("증폭 후"),"rejected preparation requirement is not shown")
	var logger=preload("res://redesign/combat_log.gd")
	var campaign=Cases.make(0)
	var exported: Dictionary=JSON.parse_string(logger.snapshot(campaign.s,campaign.model.s))
	check(exported.rules.engine_transfer==1 and exported.actions.filter(func(row):return row.action=="encounter").back().detail.engine_transfer_version==1,"export includes current and per-encounter transfer rule")
	FileAccess.open(OS.get_environment("QA_OUTPUT_DIR").path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence},"  "))
	print("TRANSFER ROLES RULES COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
