extends SceneTree
const Fixture = preload("res://tests/ammo_growth_fixture.gd")
const Live = preload("res://redesign/live_campaign.gd")
const Ammo = preload("res://redesign/content.gd")
const Plan = preload("res://redesign/ammo_upgrade.gd")
const Model = preload("res://redesign/model.gd")
var checks := 0
var failures: Array = []
var rows: Array = []
var output: String
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label); print("FAIL: " + label)
	return ok
func canonical(value): return JSON.parse_string(JSON.stringify(value))
func snapshot(c) -> String: return JSON.stringify([c.s, c.model.s, c.profile])
func saved(c, label: String) -> Dictionary:
	var path := output.path_join(label + ".json")
	check(c.save(path) == OK, "atomic save " + label)
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func transactions(gun: String) -> void:
	var c = Fixture.make(gun)
	check(c.workshop_open() and Ammo.Growth.enabled(c.model.s), "production service enabled " + gun)
	var before_data := saved(c, gun + "_before")
	var restored = Live.new()
	check(restored.restore_state(before_data), "fixture itself save-valid " + gun)
	var original: Array = c.model.s.deck.duplicate()
	var id: String = c.growable_ammo_ids()[0]
	# Select a genuine singleton from the mixed start deck when available.
	for candidate in c.growable_ammo_ids():
		if c.model.s.deck.count(candidate) == 1: id = candidate; break
	var target := Ammo.Growth.next_id(id, Ammo.AMMO)
	var proposal := Plan.inspect(c, id)
	var before := snapshot(c)
	check(proposal.valid and proposal.required == 1 and proposal.price == 10, "single-round quote " + gun)
	check(snapshot(c) == before, "preview preserves live arrays RNG wallet " + gun)
	c.s.credits = 9
	before = snapshot(c)
	check(not Plan.execute(c, id) and snapshot(c) == before, "insufficient funds atomic " + gun)
	c.s.credits = 120
	before = snapshot(c)
	check(not c.resolve("compress", id) and snapshot(c) == before, "no pair bypass in current run " + gun)
	check(Plan.execute(c, id), "upgrade singleton " + gun)
	var expected := original.duplicate()
	expected[expected.find(id)] = target
	check(c.model.s.deck == expected and c.s.credits == 110 and c.workshop_works() == 1, "one index only / full price once " + gun)
	check(Ammo.slot_cost(id) == Ammo.slot_cost(target) and Ammo.anchor(id) == Ammo.anchor(target) and Ammo.heat_delta(id,c.model.s) == Ammo.heat_delta(target,c.model.s), "no hidden slot anchor or heat change " + gun)
	check(c.ammo_growth_price(target) == 40, "tier two plus extra work quoted " + gun)
	check(Plan.execute(c, target) and c.s.credits == 70, "second stage charges 20 plus 20 " + gun)
	var max_id := Ammo.Growth.next_id(target, Ammo.AMMO)
	before = snapshot(c)
	check(not Plan.execute(c, max_id) and snapshot(c) == before, "max stage atomic " + gun)
	check(not Plan.execute(c, "not_owned") and snapshot(c) == before, "stale source atomic " + gun)
	var data := saved(c, gun + "_grown")
	restored = Live.new()
	check(restored.restore_state(data) and restored.model.s.deck == c.model.s.deck and restored.s.credits == c.s.credits, "grown stage wallet restore " + gun)
	for version in [0,2,0.5,"1",true]:
		var bad := data.duplicate(true)
		bad.campaign.ammo_growth_version = version
		bad.combat.ammo_growth_version = version
		var rejected = Live.new()
		check(not rejected.restore_state(bad), "reject invalid growth marker " + str(version))
	var mismatched := data.duplicate(true)
	mismatched.campaign.ammo_growth_version = 0
	check(not Live.new().restore_state(mismatched), "campaign/model version mismatch")
	var old := before_data.duplicate(true)
	old.campaign.erase("ammo_growth_version"); old.combat.erase("ammo_growth_version")
	# The pre-growth fixture also predates the factory-supply rule that depends on it.
	old.combat.erase("ammo_supply_version")
	restored = Live.new()
	check(restored.restore_state(old), "current old run opts in " + gun)
	var migrated: Dictionary = restored.model.s.duplicate(true)
	migrated.erase("ammo_growth_version")
	check(canonical(migrated) == canonical(old.combat), "migration retains piles heat RNG exact " + gun)
	# A new encounter/reload/recycle must keep the paid exact ID, not canonicalize it.
	var m = Model.new(); m.s = c.model.s.duplicate(true)
	m.begin_encounter(1,"171122")
	m.s.enemies = [{"kind":"runner", "name":"QA target", "hp":2000, "max_hp":2000, "def":0, "speed":0, "distance":100, "burn":0, "lane":0}]
	m.s.encounter_total = 1; m.s.deployed = 1
	check(m.trial_load_magazine(), "begin with normal magazine draw " + gun)
	var fired := false
	var recycled := false
	for step in range(90):
		if m.s.phase != "ready": break
		if m.s.magazine.is_empty():
			check(m.reload_magazine(), "reload legal " + gun)
		else:
			var previous := int(m.s.shots)
			var held: Array = m.s.magazine.duplicate()
			check(m.fire(), "fire legal " + gun)
			if held.has(max_id) and int(m.s.shots) > previous and not m.s.magazine.has(max_id): fired = true
			if m.s.heat >= Ammo.heat_limit(m.s): m.cool_magazine()
		if int(m.s.get("recycles",0)) > 0: recycled = true; break
	check(fired and recycled and m.s.deck.has(max_id), "paid ID fired and recycled " + gun)
	check(Model.new().restore_state(canonical(m.s)), "midcombat grown state restores " + gun)
	rows.append({"gun":gun,"source":id,"grown":max_id,"size":original.size(),"wallet":c.s.credits,"fired":fired,"recycled":recycled})

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\","/").contains("/qa_runtime/ammo_growth_20261122/"): quit(2); return
	for gun in Ammo.GUNS: transactions(gun)
	combat_effects()
	combat_thresholds()
	# Inspect every family through a public service, including support and existing variants.
	var eligible := 0
	for id in Ammo.TACTICAL_AMMO + ["basic", "basic_p3_power", "bore_starter", "pierce_c"]:
		var c = Fixture.make()
		c.model.s.deck[0] = id
		var quote := Plan.inspect(c,id)
		check(quote.valid, "family has useful first growth " + id)
		if not quote.valid: continue
		check(Plan.execute(c,id), "public family growth " + id)
		var target: String = quote.target
		check(Ammo.growth_stat(id,c.model.s) != Ammo.growth_stat(target,c.model.s), "benefit really changes " + id)
		check(c.model.s.deck.size() == quote.after.deck.size(), "family count held " + id)
		eligible += 1
	# Real acquired old save must load without rerolling its exact combat piles.
	var earned: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/faction_patrol_shop.json"))
	var live = Live.new()
	check(live.restore_state(earned), "earned current shop restore")
	check(Ammo.Growth.enabled(live.model.s), "earned run upgraded service")
	check(canonical(live.model.s.deck) == canonical(earned.combat.deck) and live.model.s.rng_state == earned.combat.rng_state, "earned deck RNG preserved")
	var legacy = preload("res://redesign/campaign.gd").new()
	legacy.start("burst",17,0,"balanced",4,"work",true)
	check(not Ammo.Growth.enabled(legacy.model.s), "historical campaign fixtures retain legacy service")
	var caps = Fixture.make("heavy")
	check(not Plan.inspect(caps,"charge_hot").valid, "cannot pay for factor already capped by gun")
	var spec_count := 0
	for id in Ammo.AMMO:
		if Ammo.Growth.level(id, Ammo.AMMO) <= 0: continue
		check(Ammo.source_id(id) == Ammo.source_id(str(Ammo.AMMO[id].growth_base)), "art mastery family preserved " + id)
		if Ammo.AMMO[id].effect == "boost": check(Ammo.boost_factor(id,caps.model.s) <= 3, "grown boost save bound " + id)
		spec_count += 1
	FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"transactions":rows,"families":eligible,"grown_specs":spec_count},"  "))
	print("AMMO GROWTH RULES checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)

func shot_model(id: String) -> Model:
	var c = Fixture.make()
	var m = c.model
	m.s.deck[0] = id
	m.begin_encounter(1,"171122")
	m.trial_load_magazine()
	m.s.enemies = [{"kind":"runner", "name":"QA target", "hp":100, "max_hp":100, "def":0, "speed":1, "distance":30, "burn":0, "lane":0}]
	m.s.encounter_total = 1; m.s.deployed = 1
	m.s.magazine = [id]
	m.s.magazine_loaded = [id]
	m.s.hand = []; m.s.draw = m.s.deck.duplicate(); m.s.draw.erase(id)
	return m

func combat_effects() -> void:
	for pair in [["basic_p2","basic_p2_g1"],["precise_p1","precise_p1_g1"],["bore_starter","bore_starter_g1"],["charge","charge_g1"],["charge_hot","charge_hot_g1"],["disrupt","disrupt_g1"]]:
		var results: Array = []
		for id in pair:
			var m = shot_model(id)
			var state_before := m.serialized_state()
			var forecast := preload("res://redesign/forecast.gd").analyze(m.s,true)
			check(m.serialized_state() == state_before, "grown preview no RNG mutation " + id)
			check(m.fire(), "grown public shot " + id)
			check(canonical(forecast.enemies) == canonical(m.s.enemies) and forecast.remaining == m.s.magazine, "grown forecast and actual agree " + id)
			check(Model.new().restore_state(canonical(m.s)), "effect-specific combat restore " + id)
			results.append({"hp":m.s.enemies[0].hp,"burn":m.s.enemies[0].burn,"slow":m.s.enemies[0].get("slow_left",0),"buff":m.s.buff})
		check(results[0] != results[1], "growth changes actual effect " + str(pair[0]))
	var m = shot_model("basic_p2_g1")
	m.s.magazine = ["basic_p2_g1", "pierce_p1"]
	m.s.magazine_loaded = m.s.magazine.duplicate()
	check(Model.MagazineBuild.compression_ready(m.s,"basic_p2_g1"), "strengthened-ammo part accepts grown copy")
	check(not Ammo.is_compressed("basic_p2_g1") and Ammo.slot_cost("basic_p2_g1") == 1, "part acceptance adds no physical compression")

func combat_thresholds() -> void:
	# A small unarmoured target is a genuine one-shot/two-shot decision; stronger
	# ordinary ammunition must still respect heavy armour rather than bypass it.
	var original := shot_model("basic_p2")
	var grown := shot_model("basic_p2_g1")
	for m in [original,grown]: m.s.enemies[0].hp=4; m.s.enemies[0].max_hp=4
	check(original.fire() and grown.fire(),"growth boundary fires legally")
	check(original.s.enemies[0].hp>0 and grown.s.enemies[0].hp==0,"paid ordinary growth crosses a real one-shot threshold")
	var ordinary := shot_model("basic_p3_g1")
	var piercing := shot_model("pierce_p3_g1")
	for m in [ordinary,piercing]:m.s.enemies[0].def=5
	check(ordinary.fire() and piercing.fire(),"armour comparison fires legally")
	var ordinary_damage:=100-int(ordinary.s.enemies[0].hp)
	var piercing_damage:=100-int(piercing.s.enemies[0].hp)
	check(ordinary_damage>0 and ordinary_damage<Ammo.damage("basic_p3_g1",ordinary.s) and piercing_damage>ordinary_damage,"growth retains armour counter value under the current percentage rule")
	var arcs: Array=[]
	for id in ["arc_starter","arc_starter_g1"]:
		var m := shot_model(id)
		var rear: Dictionary=m.s.enemies[0].duplicate(true)
		rear.distance=40;rear.lane=1
		m.s.enemies.append(rear);m.s.encounter_total=2;m.s.deployed=2
		check(m.fire(),"grown relay comparison fires legally")
		arcs.append(m.s.enemies.duplicate(true))
	check(arcs[0][0].hp==arcs[1][0].hp and int(arcs[0][1].hp)-int(arcs[1][1].hp)==2,"relay growth strengthens rear transfer and preserves primary hit")
