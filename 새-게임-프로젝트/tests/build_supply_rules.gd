extends SceneTree
const Live=preload("res://redesign/live_campaign.gd")
const Ammo=preload("res://redesign/content.gd")
const Supply=preload("res://redesign/build_supply.gd")
var checks:=0
var failures:Array=[]
var output:String
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures.append(label);print("FAIL: "+label)
	return ok
func canonical(value):return JSON.parse_string(JSON.stringify(value))
func quotes(root:String)->Array:
	var result:Array=[]
	for name in DirAccess.get_files_at(root):
		if name.begins_with("shop_") and name.ends_with(".json"):result.append(root.path_join(name))
	return result
func run()->void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	if not OS.get_user_data_dir().replace("\\","/").contains("/build_supply_20261125/"):quit(2);return
	var repo:String=ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir()
	var root:String=repo.path_join("qa_runtime/build_supply_20261125/adopted_natural_new/control_17/qa_runtime/build_identity_20261125")
	var sources:Array=quotes(root)
	var tagged_source:=""
	for path in sources:
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
		if data.campaign.offers.any(func(o):return Supply.tagged(o)):tagged_source=path;break
	if not check(not tagged_source.is_empty(),"real earned tagged stock exists"):quit(1);return
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(tagged_source))
	var state:Dictionary=data.combat.duplicate(true)
	# Controlled unit fixtures below are not natural-acquisition evidence.
	state.equipped_parts=[];state.part="none";state.deck=[]
	for i in range(20):state.deck.append("arc")
	state.deck.append("bore_g1")
	var w:Dictionary=Supply.weights(state,Ammo)
	check(w.get("bore",0)==2 and not w.has("arc"),"paid fire growth counts; raw majority does not dictate the candidate")
	state.parts=["inferno"];state.equipped_parts=["coil"]
	w=Supply.weights(state,Ammo)
	check(w.bore>=5 and not w.has("spread"),"equipped specialization counts; stored parts do not")
	state.deck=[];state.equipped_parts=["tag_burning_mult"]
	check(Supply.weights(state,Ammo).get("bore",0)>=3,"burn-conditional rare part connects to incendiary supply")
	state.deck=[];state.equipped_parts=["rammer"]
	var empty_weight:int=Supply.weights(state,Ammo).disrupt
	state.deck=["disrupt","disrupt"]
	check(Supply.weights(state,Ammo).disrupt==1 and empty_weight>1,"support supply tapers after two copies")
	state.equipped_parts=["coil"];state.deck=["bore_g1"]
	var before:String=JSON.stringify(state)
	var generated:=0;var discoveries:=0
	for id in range(200):
		var node:Dictionary={"id":id}
		var family:String=Supply.candidate(data.campaign,state,node,["bore"],Ammo)
		check(family==Supply.candidate(data.campaign,state,node,["bore"],Ammo),"candidate deterministic at node %d"%id)
		if family=="bore":generated+=1
		else:discoveries+=1
	check(generated>100 and generated<170 and discoveries>30,"weighted connection coexists with ordinary discovery")
	check(JSON.stringify(state)==before,"quotes preserve live deck and RNG")
	check(Supply.candidate(data.campaign,state,{"id":1},["arc"],Ammo).is_empty(),"candidate respects unlocked pool")
	check(Supply.cartridge("bore",state,Ammo)=="bore","paid growth is not cloned into factory stock")
	var run:Dictionary=data.campaign.duplicate(true);run.region=0
	check(Supply.shop_offer(run,state,{"id":1},["bore"],Ammo).is_empty(),"opening specialist terminal preserved")
	Supply.legacy_for_qa=true
	check(Supply.candidate(data.campaign,state,{"id":1},["bore"],Ammo).is_empty(),"explicit old/new QA arm")
	Supply.legacy_for_qa=false
	var counter:Dictionary={"id":"arc","type":"ammo","response_stock_version":1}
	var part:Dictionary={"id":"coil","type":"part"}
	var bundle:Dictionary={"id":"bypass","type":"ammo","rounds":["bypass","vent"]}
	check(Supply.slot([counter,part,bundle])==2,"preserve explicit threat ammo and one part; replace generic bundle")
	check(Supply.slot([part,part,counter])==1,"one redundant part may yield to a connected round")
	check(Supply.slot([part,counter])==2,"field terminal can use its third row")
	check(Supply.slot([counter,part,counter])==-1,"no slot when existing threat choices require all rows")
	check(Supply.slot([{"id":"bore","type":"ammo"},part,bundle])==0,"replace ordinary ammo before part discovery")
	var c:=Live.new()
	check(c.restore(tagged_source),"actual pending contextual terminal cold-restores")
	check(canonical(c.s.offers)==data.campaign.offers,"pending rows are not rerolled")
	var index:int=c.s.offers.find_custom(func(o):return Supply.tagged(o))
	var offer:Dictionary=c.s.offers[index].duplicate(true)
	check(Supply.valid(c.s,offer,Ammo),"actual tagged round valid")
	for key in ["build_supply_version","build_family","id","price"]:
		var bad:Dictionary=data.duplicate(true)
		bad.campaign.offers[index][key]={"build_supply_version":2,"build_family":"not_a_family","id":"bore_g1","price":1}[key]
		check(not Live.new().restore_state(bad),"reject malformed stock "+key)
	for version in [true,0.5,"1",2]:
		var bad:Dictionary=data.duplicate(true);bad.campaign.build_supply_version=version
		check(not Live.new().restore_state(bad),"reject invalid run version "+str(version))
	var cash:int=c.s.credits
	var original:Array=c.model.s.deck.duplicate()
	var removed:String="" if c.can_acquire_ammo(offer.id) else str(original.front())
	check(c.buy(index,removed),"buy actual earned contextual round with actual credits")
	check(int(c.s.credits)==cash-int(offer.price) and c.s.offers[index].sold,"normal price charged once")
	var expected:Array=original.duplicate()
	if not removed.is_empty():expected.erase(removed)
	expected.append(offer.id)
	check(canonical(c.model.s.deck)==canonical(expected),"exactly one factory cartridge acquired; owned growth retained")
	check(c.save(output.path_join("purchased.json"))==OK,"purchased stock saves")
	var restored:=Live.new()
	check(restored.restore(output.path_join("purchased.json")),"purchased terminal restores")
	check(restored.s.credits==c.s.credits and restored.s.offers[index].sold and not restored.buy(index),"sold row cannot pay twice after reload")
	var legacy_root:String=repo.path_join("qa_runtime/build_supply_20261125/adopted_natural_old/control_17/qa_runtime/build_identity_20261125")
	for path in quotes(legacy_root):
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
		old.campaign.erase("build_supply_version")
		var pending:=Live.new()
		check(pending.restore_state(old) and canonical(pending.s.offers)==old.campaign.offers,"unmarked old pending stock retained")
	for name in DirAccess.get_files_at(root):
		if not name.begins_with("reward_") or not name.ends_with(".json"):continue
		var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(root.path_join(name)))
		old.campaign.erase("build_supply_version")
		Supply.legacy_for_qa=true
		var previous:=Live.new();var accepted:bool=previous.restore_state(old)
		var choices:Array=previous.boss_ammo_options().duplicate() if accepted else []
		Supply.legacy_for_qa=false
		var pending:=Live.new()
		check(accepted and pending.restore_state(old) and pending.boss_ammo_options()==choices and not pending.s.has("build_supply_version"),"unmarked old pending boss choice retained")
	FileAccess.open(output.path_join("rules.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"generated":generated,"ordinary_discovery":discoveries,"actual_source":tagged_source},"\t"))
	print("BUILD SUPPLY RULES COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
