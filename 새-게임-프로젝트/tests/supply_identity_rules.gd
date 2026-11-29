extends "res://tests/garden_pressure_rules.gd"
const Supply=preload("res://redesign/ammo_supply.gd")
const Work=preload("res://tests/ammo_growth_fixture.gd")

func shop_fixture(legacy: bool = false):
	Supply.legacy_for_qa=legacy
	var c:=Live.new();c.draw_seed_for_replay=func():return "17"
	c.start("amplifier",17,0,"balanced",6,"work",true);c.advance_departure(true)
	var rooms: Array=c.current_nodes()
	var target: Dictionary=rooms.filter(func(n):return n.kind=="shop")[0]
	var walk: Dictionary=rooms.filter(func(n):return n.next.has(target.id))[0]
	var path: Array=[walk.id]
	while int(walk.floor)>1:
		walk=rooms.filter(func(n):return n.next.has(walk.id))[0];path.push_front(walk.id)
	c.s.node=path.back();c.s.floor=int(target.floor)-1;c.s.visited=path
	for i in range(c.model.s.deck.size()):c.model.s.deck[i]="arc_starter"
	c.model.s.deck[0]="arc_starter_g2"
	c.normalize_for_save();c.s.credits=120
	check(c.enter(int(target.id)),"controlled legal-route shop enters")
	Supply.legacy_for_qa=false
	return c

func profiles() -> void:
	var c=Cases.make(5)
	var state: Dictionary=c.model.s.duplicate(true)
	for id in Model.Content.AMMO:
		var spec: Dictionary=Model.Content.AMMO[id]
		if Model.Content.Growth.level(id,Model.Content.AMMO)==0:continue
		var base: String=str(spec.growth_base)
		var supplied:=Supply.profile(id,state,Model.Content.AMMO)
		check(supplied==base,"factory keeps physical growth parent "+id)
		check(Model.Content.slot_cost(supplied)==Model.Content.slot_cost(id) and Model.Content.heat_cost(supplied)==Model.Content.heat_cost(id),"factory profile keeps slot/heat costs "+id)
		check(Model.Content.Growth.level(supplied,Model.Content.AMMO)==0,"factory removes only growth "+id)
	state.deck=["arc_starter_g2","arc_starter","arc"]
	check(Model.FocusBuild.main_round(state)=="arc_starter_g2","build inspector still recognizes strongest owned grown round")
	check(Model.FocusBuild.supply_round(state)=="arc","factory chooses strongest ungrown owned profile in the family")
	check(Model.GrowthV2.mastery_family(state)=="arc","mastery family unchanged")
	state.deck=["arc_starter_g2","arc_starter","arc_starter"]
	var before: String=JSON.stringify(state)
	check(Model.FocusBuild.supply_round(state)=="arc_starter","starter profile is not promoted to a different cartridge")
	check(not Model.FocusBuild.rewards(state,{"id":201,"region":1,"floor":2},["bore","cool"]).has("arc_starter_g2"),"ordinary rewards do not copy workshop growth")
	check(JSON.stringify(state)==before,"supply and reward inspection preserve owned deck/state")
	state.erase("ammo_supply_version")
	check(Model.FocusBuild.supply_round(state)=="arc_starter_g2","unmarked legacy supply preserves exact grown stock")
	for value in [true,1.5,2,-1,"1"]:
		var bad:=Model.simulation_state(c.model.s);bad.ammo_supply_version=value
		check(not Model.new().restore_state(bad),"reject invalid supply marker "+str(value))
	var bad:=Model.simulation_state(c.model.s);bad.ammo_growth_version=0
	check(not Model.new().restore_state(bad),"supply marker requires current owned growth model")

func transactions() -> void:
	for legacy in [true,false]:
		var c=shop_fixture(legacy)
		var index: int=c.s.offers.find_custom(func(o):return o.type=="ammo" and Model.Content.source_id(o.id)=="arc")
		check(index>=0,"actual stock uses exact versus factory profile")
		if index<0:continue
		var wanted: String=c.s.offers[index].id
		check(wanted=="arc_starter_g2" if legacy else Model.Content.Growth.level(wanted,Model.Content.AMMO)==0,"factory removes growth while allowing an independently offered profile upgrade")
		var path: String=OS.get_environment("QA_OUTPUT_DIR").path_join("shop_%s.json" % str(legacy))
		var saved: Dictionary={"deck":c.model.s.deck.duplicate(),"offers":c.s.offers.duplicate(true),"credits":c.s.credits}
		check(c.save(path)==OK,"pending stock saves")
		check(c.save(OS.get_environment("QA_OUTPUT_DIR").path_join("shop_%s_pending.json" % ("legacy" if legacy else "factory")))==OK,"pending shop fixture for real UI")
		var resumed:=Live.new()
		var ok:=resumed.restore(path)
		check(ok and same(resumed.s.offers,saved.offers) and resumed.s.credits==saved.credits and resumed.model.s.deck==saved.deck,"pending legacy/new shop resumes without changing stock/owned growth")
		var count: int=c.model.s.deck.count("arc_starter_g2")
		var price: int=c.s.offers[index].price
		check(c.buy(index),"public purchase accepts offered profile")
		check(c.s.credits==saved.credits-price and c.model.s.deck.count(wanted)==saved.deck.count(wanted)+1,"actual cartridge and price paid once")
		check(c.model.s.deck.count("arc_starter_g2")==count+(1 if legacy else 0),"factory purchase does not duplicate owned growth")
		check(c.save(path)==OK and resumed.restore(path) and resumed.s.offers[index].sold,"paid stock survives restart")
		check(not resumed.buy(index),"sold growth/factory stock cannot be bought twice")
	# One-round work remains one-round work and its price/effect are preserved.
	var c=Work.make("amplifier")
	var id: String=c.growable_ammo_ids()[0]
	var deck: Array=c.model.s.deck.duplicate();var price: int=c.ammo_growth_price(id);var money: int=c.s.credits
	var target:=Model.Content.Growth.next_id(id,Model.Content.AMMO)
	check(c.resolve("grow_ammo",id),"existing one-round workshop growth remains legal")
	check(c.s.credits==money-price and c.model.s.deck.size()==deck.size() and c.model.s.deck.count(target)==deck.count(target)+1 and c.model.s.deck.count(id)==deck.count(id)-1,"workshop changes exactly one round and pays original quote")
	var path: String=OS.get_environment("QA_OUTPUT_DIR").path_join("workshop.json")
	check(c.save(path)==OK and Live.new().restore(path),"paid workshop growth resumes under new supply marker")
	var explicit:=Live.new()
	check(explicit.restore(OS.get_environment("QA_SUPPLY_RESPONSE_SHOP")),"actual fixed-response shop restores")
	explicit.model.s.ammo_supply_version=Supply.VERSION
	var original: String=JSON.stringify([explicit.s,explicit.model.s])
	var offers: Array=preload("res://redesign/late_response_stock.gd").offers(explicit,explicit.node())
	var grown_offer: Array=offers.filter(func(o):return o.type=="ammo")
	check(grown_offer.size()==1 and Model.Content.Growth.level(grown_offer[0].id,Model.Content.AMMO)==1 and int(grown_offer[0].price)==explicit.charge(24),"explicit fixed grown stock remains growth1 at its declared price under factory supply")
	check(JSON.stringify([explicit.s,explicit.model.s])==original,"fixed-response supply inspection is read-only")

func pending_rewards() -> void:
	var points: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_SUPPLY_POINTS")))
	var point: Dictionary=points.points.filter(func(item):return item.id=="amplifier_focus_394886_r3_normal_4_boss")[0]
	for activate in [false,true]:
		var c:=Live.new();check(c.restore(point.point.entry),"actual earned boss-entry reward source")
		if activate:
			var encounter: Dictionary=c.model.s.history.filter(func(h):return h.action=="encounter").back()
			var seed_text: String=str(encounter.detail.draw_seed)
			c.draw_seed_for_replay=func():return seed_text
			c._begin_combat(c.node())
		for step in range(100):
			if c.model.s.phase not in ["ready","plan"]:break
			if c.model.can_recycle() or c.model.s.magazine.is_empty():check(c.model.reload_magazine(),"public reward-source reload");continue
			var trial:=Model.new();trial.s=Model.simulation_state(c.model.s)
			if trial.fire() and int(c.model.s.heat)>0 and not trial.s.history.back().detail.get("forced_cooling",{}).is_empty():check(c.model.cool_magazine(),"public reward-source cool")
			else:check(c.model.fire(),"public reward-source fire")
		c.sync_combat()
		check(c.s.phase=="reward","real boss win reaches pending reward")
		var options: Array=c.reward_options()
		var grown: Array=options.filter(func(id):return Model.Content.AMMO.has(id) and Model.Content.Growth.level(id,Model.Content.AMMO)>0)
		check(grown.is_empty() if activate else not grown.is_empty(),"new reward supplies factory profiles; pending old reward retains growth")
		var path: String=OS.get_environment("QA_OUTPUT_DIR").path_join("pending_reward_%s.json" % str(activate))
		check(c.save(path)==OK,"pending reward saves")
		var model_before: Dictionary=JSON.parse_string(c.model.serialized_state())
		var resumed:=Live.new()
		check(resumed.restore(path) and same(resumed.reward_options(),options) and same(resumed.model.s,model_before),"pending reward resumes exact old/new options and invested inventory")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	for gun in Model.Content.GUNS:
		Supply.legacy_for_qa=true
		var old=Cases.make(5,1,"normal",gun)
		Supply.legacy_for_qa=false
		var current=Cases.make(5,1,"normal",gun)
		check(Supply.enabled(current.model.s) and not Supply.enabled(old.model.s),"only new encounters opt in "+gun)
		var copy: Dictionary=current.model.s.duplicate(true);copy.erase("ammo_supply_version")
		for item in copy.history:
			if item.action=="encounter":item.detail.erase("ammo_supply_version")
		check(same(copy,old.model.s),"same opening owned deck/foes/clip/RNG except supply marker "+gun)
		var log: Dictionary=JSON.parse_string(preload("res://redesign/combat_log.gd").snapshot(current.s,current.model.s))
		check(log.rules.ammo_supply==1 and log.actions.filter(func(h):return h.action=="encounter").back().detail.ammo_supply_version==1,"export identifies supply rule without changing the encounter "+gun)
		roundtrip(current.model,"new supply "+gun);roundtrip(old.model,"legacy supply "+gun)
		var expected:=Forecast.analyze(current.model.s,true)
		check(current.model.fire(),"new supply public fire "+gun)
		if gun!="scatter":check(same(expected.enemies,current.model.s.enemies) and expected.phase==current.model.s.phase,"supply does not change firing calculation "+gun)
		roundtrip(current.model,"post-fire supply "+gun)
	profiles();transactions();pending_rewards()
	var cases: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_SUPPLY_CASES")))
	for item in cases.cases:
		var c:=Live.new();check(c.restore(item.source),"actual old combat restores without opt-in")
		var before: Dictionary=c.model.s.duplicate(true)
		var path: String=OS.get_environment("QA_OUTPUT_DIR").path_join("actual.json")
		check(c.save(path)==OK,"old actual combat suspends")
		var resumed:=Live.new();check(resumed.restore(path) and same(resumed.model.s,before),"old actual combat resumes exact state")
		var owned: Array=c.model.s.deck.duplicate()
		c.draw_seed_for_replay=func():return "43"
		c._begin_combat(c.node())
		check(Supply.enabled(c.model.s) and c.model.s.deck==owned,"next entry opts in without altering invested inventory")
		check(c.save(path)==OK and resumed.restore(path) and same(resumed.model.s,c.model.s),"new actual encounter resumes supply marker/clip/RNG")
	Supply.legacy_for_qa=false
	FileAccess.open(OS.get_environment("QA_OUTPUT_DIR").path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures},"  "))
	print("SUPPLY IDENTITY RULES COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
