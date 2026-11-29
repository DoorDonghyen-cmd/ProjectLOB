extends SceneTree
const Live = preload("res://redesign/live_campaign.gd")
const Stock = preload("res://redesign/late_response_stock.gd")
const Model = preload("res://redesign/model.gd")
const Builder = preload("res://redesign/campaign_content.gd")
const Noble = preload("res://redesign/noble_house.gd")
const Central = preload("res://redesign/central_guard.gd")
var checks := 0
var failures: Array = []
func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)
func snap(c) -> String: return JSON.stringify([c.s,c.model.s,c.profile])
func _initialize() -> void:
	var fresh_path := OS.get_environment("QA_RESPONSE_SHOP_V2")
	var c := Live.new()
	check(c.restore(fresh_path),"actual earned node0 field shop restores")
	var before := snap(c)
	var offer: Dictionary = c.s.offers.back().duplicate(true)
	check(offer.type=="ammo" and Stock.tagged(offer) and offer.price==24 and Live.Ammo.Growth.level(offer.id,Live.Ammo.AMMO)==1,"single grown response round at actual price")
	check(not Stock.selection(c,c.node()).is_empty() and snap(c)==before,"node0 intel sees first floor without mutating RNG or wallet")
	var legacy := Live.new()
	check(legacy.restore(OS.get_environment("QA_RESPONSE_SHOP_V1")),"actual old unpurchased late terminal still loads")
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_RESPONSE_SHOP_V1")))
	check(legacy.s.offers==original.campaign.offers and legacy.s.credits==original.campaign.credits,"loading old shop keeps its exact stock and wallet")
	for changed in [{"price":1},{"id":"basic"},{"response_role":"unknown"},{"response_stock_version":true},{"rounds":[offer.id]},{"response_role":"shields"}]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fresh_path))
		data.campaign.offers[-1].merge(changed,true)
		check(not Live.new().restore_state(data),"malformed response stock rejected " + str(changed))
	var index: int = c.s.offers.size()-1
	var outgoing: String = c.replaceable_ammo().filter(func(id):return Live.Ammo.source_id(id)=="basic").front()
	c.s.credits=23; before=snap(c)
	check(not c.buy(index,outgoing) and snap(c)==before,"insufficient response funds atomic")
	c.s.credits=91
	var deck: Array = c.model.s.deck.duplicate()
	check(c.buy(index,outgoing) and c.s.credits==67 and c.model.s.deck.size()==deck.size() and c.model.s.deck.has(offer.id),"actual round exchange preserves size and pays once")
	check(c.field_shop_purchased(),"one field purchase still enforced")
	before=snap(c)
	check(not c.buy(index,outgoing) and snap(c)==before,"duplicate purchase atomic")
	var path := OS.get_environment("QA_OUTPUT_DIR").path_join("purchased.json")
	check(c.save(path)==OK,"actual paid response save")
	var restored := Live.new()
	check(restored.restore(path) and restored.s.offers[index].sold and restored.s.credits==67 and restored.model.s.deck==c.model.s.deck,"paid round and sold flag resume")
	check(restored.field_shop_purchased() and not restored.buy(0),"reload keeps shared field-purchase lock")
	check(c.restore(fresh_path),"same earned source for part alternative")
	var pi: int = c.s.offers.find_custom(func(o):return o.type=="part" and Stock.tagged(o))
	check(pi>=0,"counter-part is a real offer")
	var part: String = c.s.offers[pi].id
	var cost: int = c.s.offers[pi].price
	before=snap(c)
	check(not c.buy(pi,"not_equipped") and snap(c)==before,"invalid selected slot cannot spend credits")
	check(c.buy(pi,"opening") and c.s.credits==91-cost,"actual atomic counter-part payment and selected slot")
	check(c.is_equipped(part) and not c.is_equipped("opening") and c.s.parts.has("opening"),"swap keeps displaced part in inventory")
	check(c.save(path)==OK and restored.restore(path) and restored.is_equipped(part),"equipped counter-part survives resume")
	# Profile versions describe stored layers, so old active combats are untouched.
	var node := {"kind":"combat","elite":false}
	var old_guard: Dictionary = Builder._enemy(Noble.unit(Noble.NOBLE,12,40))
	Noble.tune_shields(node,[old_guard])
	var new_guard: Dictionary = Builder._enemy(Noble.unit(Noble.NOBLE,12,40))
	Noble.tune_shields(node,[new_guard],true)
	check(old_guard.barrier==1 and Noble.valid(old_guard),"old escort layer remains save-valid")
	check(new_guard.barrier==2 and Noble.valid(new_guard),"new escort has two stored layers")
	var old_shield: Dictionary = Builder._enemy(Central.unit(Central.SHIELD,12,40,2))
	var new_shield: Dictionary = old_shield.duplicate(true)
	Central.tune_response_shields([new_shield])
	check(Central.valid(old_shield) and old_shield.barrier==2,"old central shield remains valid")
	check(Central.valid(new_shield) and new_shield.barrier==3,"new central shield has three layers")
	for parts in [[],["breaker"]]:
		var m := Model.new(); m.s = restored.model.s.duplicate(true)
		m.s.equipped_parts=parts; m.s.enemies=[new_guard.duplicate(true)]; m.s.reinforcements=[]; m.s.encounter_total=1; m.s.deployed=1
		m._shot("basic_p2",0)
		check(m.s.enemies[0].barrier==(1 if parts.is_empty() else 0),"breaker changes actual escort opening " + str(parts))
		m.s.enemies=[new_shield.duplicate(true)]
		m._shot("arc",0)
		check(m.s.enemies[0].barrier==(1 if parts.is_empty() else 0),"ordinary electric retains its original layer count " + str(parts))
		m.s.enemies=[new_shield.duplicate(true)]
		m._shot("arc_g1",0)
		check(m.s.enemies[0].barrier==0,"grown electric opens three central layers " + str(parts))
		var chief: Dictionary = Builder._enemy(Noble.unit(Noble.ELITE,30,40))
		chief.shield_trial=Noble.PIERCE_ONLY;chief.shield_open_left=2
		m.s.enemies=[chief]
		m._shot("arc_g1",0)
		check(m.s.enemies[0].barrier==3,"grown electric does not bypass pierce-only rule " + str(parts))
	check(preload("res://redesign/readability.gd")._description("arc_g1",restored.model.s).contains("3회분"),"counter-round detail names its real layer count")
	var actual := Model.new();actual.s=restored.model.s.duplicate(true)
	actual.s.deck[0]="arc_g1";actual.begin_encounter(1,"24");actual.trial_load_magazine()
	actual.s.enemies=[new_shield.duplicate(true),Builder._enemy(["runner",20,0,1,45])]
	actual.s.reinforcements=[];actual.s.encounter_total=2;actual.s.deployed=2
	actual.s.magazine=["arc_g1"];actual.s.magazine_loaded=["arc_g1"];actual.s.hand=[];actual.s.draw=actual.s.deck.duplicate();actual.s.draw.erase("arc_g1");actual.s.discard=[]
	before=JSON.stringify(actual.s)
	var prediction := preload("res://redesign/forecast.gd").analyze(actual.s,true)
	check(JSON.stringify(actual.s)==before,"grown-arc forecast preserves state and RNG")
	check(actual.fire() and actual.s.enemies==prediction.enemies,"grown-arc real firing matches predicted layers and rear HP")
	check(Model.new().restore_state(JSON.parse_string(actual.serialized_state())),"new three-layer fight saves after real firing")
	check(Live.Ammo.damage("arc_g1",actual.s)==Live.Ammo.damage("arc",actual.s),"response layer bonus does not raise direct damage")
	# Earned grown interruption under Spike used to exceed a hard-coded save cap2.
	var bad_path := OS.get_environment("QA_JOURNEY_ROOT").path_join("response_final/mid_amplifier_r3_ammo_17/continuation.json")
	var earned: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(bad_path))
	var source := JSON.stringify(earned)
	check(Live.new().restore_state(earned),"actual Spike victory with interruption3 resumes")
	check(JSON.stringify(earned)==source,"interruption restore leaves caller save unchanged")
	var probe := Model.new()
	check(probe.restore_state(earned.combat) and probe._maximum_interrupt(probe.s)==6,"current grown Spike interruption bound follows actual definitions")
	for value in [3,6,7,-1,1.5,true]:
		var data: Dictionary = earned.duplicate(true)
		data.combat.enemies[4].jammed=value
		check(Live.new().restore_state(data)==(value in [3,6] and not value is bool),"interruption bound validates type/range " + str(value))
	print("LATE RESPONSE RULES checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
