extends SceneTree
const Live=preload("res://redesign/live_campaign.gd")
const Stock=preload("res://redesign/late_response_stock.gd")
var checks:=0
var failures: Array=[]
func check(ok: bool,label: String)->bool:
	checks+=1
	if not ok:failures.append(label);print("FAIL: "+label)
	return ok
func _initialize()->void:
	var root:=OS.get_environment("QA_JOURNEY_ROOT")
	var path:=root.path_join("counter_candidate/mid_single_r3_keep_17/continuation.json")
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	var original:=JSON.stringify(data)
	var c:=Live.new()
	if not check(c.restore_state(data),"actual v2 regular-shop JSON restores"):quit(1);return
	check(JSON.stringify(data)==original,"restore preserves caller document")
	check(c.s.credits==data.campaign.credits and c.model.s.deck==data.combat.deck and c.model.s.rng_state==data.combat.rng_state,"restore preserves wallet, rounds and RNG")
	check(c.s.offers==data.campaign.offers,"restore does not reroll actual stock")
	for role in Stock.ROUNDS:
		var offer:={"id":Stock.ROUNDS[role],"type":"ammo","price":24,"sold":false,"response_stock_version":2,"response_role":role,"intel":"대응"}
		check(Stock.valid(c.s,c.model.s,offer) and Stock.valid(c.s,c.model.s,JSON.parse_string(JSON.stringify(offer))),"v2 live and JSON offer "+role)
		check(Live.Ammo.is_attack(offer.id),"current stocked counter keeps an attack role "+role)
		offer.response_stock_version=1;offer.id=Stock.LEGACY_ROUNDS[role]
		check(Stock.valid(c.s,c.model.s,JSON.parse_string(JSON.stringify(offer))),"legacy v1 counter preserved "+role)
	var old_path:=OS.get_environment("QA_RESPONSE_SHOP_V1")
	var old: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(old_path))
	var legacy:=Live.new()
	check(legacy.restore_state(old) and legacy.s.offers==old.campaign.offers and legacy.s.credits==old.campaign.credits,"real old field shop retains exact stock and money")
	for value in [true,0,3,1.5,2.1,"2"]:
		var bad: Dictionary=data.duplicate(true);bad.campaign.offers[0].response_stock_version=value
		check(not Live.new().restore_state(bad),"reject malformed/future stock version "+str(value))
	for changed in [{"id":"shatter_g1"},{"price":1},{"response_role":"pressure"},{"rounds":["pierce_p1_g1"]}]:
		var bad: Dictionary=data.duplicate(true);bad.campaign.offers[0].merge(changed,true)
		check(not Live.new().restore_state(bad),"reject mismatched v2 item/price/bundle "+str(changed))
	var before:=JSON.stringify([c.s,c.model.s])
	check(not Stock.selection(c,c.node()).is_empty() and JSON.stringify([c.s,c.model.s])==before,"stock intel query is pure")
	var deck: Array=c.model.s.deck.duplicate()
	var money: int=c.s.credits
	check(c.buy(0,"pierce_p1") and c.s.credits==money-24 and c.model.s.deck.size()==deck.size(),"actual attacking counter exchange pays once")
	deck[deck.find("pierce_p1")]="pierce_p1_g1"
	check(c.model.s.deck==deck,"only selected owned round is replaced")
	before=JSON.stringify([c.s,c.model.s])
	check(not c.buy(0,"pierce_p1") and JSON.stringify([c.s,c.model.s])==before,"second confirmation cannot spend twice")
	var paid:=OS.get_environment("QA_OUTPUT_DIR").path_join("paid.json")
	var restored:=Live.new()
	check(c.save(paid)==OK and restored.restore(paid) and restored.s.credits==money-24 and restored.s.offers[0].sold and restored.model.s.deck==c.model.s.deck,"paid regular shop round trip")
	print("COUNTER STOCK RULES checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
