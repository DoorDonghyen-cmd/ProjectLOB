extends "res://tests/reward_flow_production.gd"
const World = preload("res://redesign/world_regions.gd")
const Chief = preload("res://redesign/slum_chieftain.gd")
const Art = preload("res://redesign/ascent_background.gd")
var report: Array = []

func new_world(gun: String = "single") -> Live:
	var c := Live.new()
	c.draw_seed_for_replay = func() -> String: return "17"
	c.start(gun,17,0,"balanced",6,"work",true)
	c.advance_departure(true)
	return c

func roundtrip(c: Live, label: String) -> void:
	c.normalize_for_save()
	var copy := Live.new()
	check(copy.restore_state(JSON.parse_string(JSON.stringify({"campaign":c.s,"combat":JSON.parse_string(c.model.serialized_state()),"profile":c.profile}))),"six-region restore "+label)

func save_fixture(c: Live, label: String) -> void:
	check(c.save(audit_output.path_join(label+".json"))==OK,"write fixture "+label)
	roundtrip(c,label)

func test_maps() -> void:
	# Captured from the unmodified v5 generator before six-region integration.
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/legacy_route_hashes.json"))
	for version in range(2,6):
		var identical := true
		for region in range(5):
			for seed_value in [17,43,251107]:
				if old["%d/%d/%d" % [version,region,seed_value]] != JSON.stringify(Live.Content.RouteMap.generate(region,seed_value,version)).sha256_text(): identical=false
		check(identical,"legacy graph remains identical v%d" % version)
	var coherent := true
	var density := true
	var workshops := true
	for seed_value in range(1,41):
		for region in World.ORDER:
			var nodes: Array = Live.Content.nodes(region,seed_value,6)
			var boss: Dictionary = nodes.back()
			if int(boss.floor)!=int(World.LENGTHS[region]) or boss.kind!="boss": coherent=false
			var ids := {}
			for n in nodes: ids[int(n.id)]=n
			var states := {}
			for n in nodes:
				var cost := int(n.kind=="combat")
				var low := cost if int(n.floor)==1 else 999
				var lo_work := int(n.get("workshop",false)) if int(n.floor)==1 else 999
				var hi_work := lo_work if int(n.floor)==1 else -999
				for prior in nodes:
					if prior.next.has(n.id):
						low=mini(low,int(states[int(prior.id)][0])+cost)
						lo_work=mini(lo_work,int(states[int(prior.id)][1])+int(n.get("workshop",false)))
						hi_work=maxi(hi_work,int(states[int(prior.id)][2])+int(n.get("workshop",false)))
				states[int(n.id)]=[low,lo_work,hi_work]
				for nid in n.next:
					if not ids.has(int(nid)) or int(ids[int(nid)].floor)<=int(n.floor):coherent=false
			if int(states[int(boss.id)][0])<3:density=false
			if states[int(boss.id)].slice(1)!=[1,1]:workshops=false
	check(coherent,"40 seeds × 6 districts have valid increasing links and one gate")
	check(density,"even shortcut routes retain at least three combats per district")
	check(workshops,"every route retains exactly one pre-gate workshop")
	check(new_world().total_floors()==45,"six districts redistribute the same 45 floors")
	check(Live.Content.nodes(4,17,6).any(func(n):return int(n.floor)==8 and n.get("elite",false)),"final district retains the eighth-floor elite reward before its workshop")

func route_fixture() -> Live:
	# Structural integration test only: enemy HP is cleared to traverse every gate.
	# Combat playability is measured separately below with unmodified enemies.
	var c := new_world()
	c.begin_ascension()
	c.profile.lore=[1,4,8]
	var region_seen: Array = []
	for step in range(220):
		var key := int(c.s.region)
		if not region_seen.has(key):
			region_seen.append(key)
			check(c.region_number()==region_seen.size(),"display order matches district entry")
			save_fixture(c,"entry_%d" % c.region_number())
		match str(c.s.phase):
			"map":
				if c.opening_supply_ready():
					check(c.open_field_shop(),"opening package opens")
					check(c.reward(str(c.reward_options()[0])),"opening package taken")
					continue
				var options := c.choices()
				options.sort_custom(func(a,b):return int(a.floor)>int(b.floor) if a.floor!=b.floor else int(a.lane)<int(b.lane))
				if not check(not options.is_empty() and c.enter(int(options[0].id)),"reachable six-region node enters"):break
			"combat":
				if c.node().kind=="boss" or int(c.s.region)==5:
					save_fixture(c,"combat_%d_%d" % [c.region_number(),c.s.floor])
				for e in c.model.s.enemies+c.model.s.reinforcements:
					e.hp=0
					e.erase("wreckage")
					e.erase("wreckage_stacks")
					e.erase("wreckage_armed")
				for e in c.model.s.reinforcements:
					e.lane=0
					c.model.s.enemies.append(e)
					c.model.s.deployed+=1
				c.model.s.reinforcements.clear()
				c.model.s.projectiles.clear()
				c.model._advance(1,true)
				c.sync_combat()
			"reward":
				if not check(c.reward("skip"),"reward continues"):break
			"gate":
				if not c.s.resolved: check(c.gate("skip"),"gate can skip an upgrade")
				save_fixture(c,"gate_%d" % c.region_number())
				if not check(c.depart_gate(),"gate enters the next district"):break
			"shop","supply","event","bypass":
				if c.s.phase in ["supply","event"]: c.resolve("skip")
				if not check(c.leave(),"optional place can be left"):break
			"won":
				save_fixture(c,"won")
				check(region_seen==World.ORDER,"new run visits all six districts in the approved order")
				check(c.profile.lore.has(24) and c.profile.lore.has(20),"new patrol and final records both collected")
				check([1,4,8,21].all(func(id):return c.profile.lore.has(id)),"collected legacy records survive and patrol entry record is obtainable")
				check(c.profile.ascension_best.get("single:0",[])==[6,0],"six-region clear records an unambiguous ascension result")
				check(c.restore_supply(),"six-region ending permits restoration")
				save_fixture(c,"homecoming")
				return c
			_: check(false,"unexpected progression "+str(c.s.phase));break
	print("ROUTE STOP ",c.s.phase," region=",c.s.region," floor=",c.s.floor," model=",c.model.s.phase," hp=",c.model.s.enemies.map(func(e):return e.hp))
	check(false,"structural route reaches ending")
	return c

func test_bosses() -> void:
	var c := new_world()
	for key in ["combat_1_7","combat_3_7"]:
		var boss_run := Live.new()
		if not check(boss_run.restore(audit_output.path_join(key+".json")),"boss fixture restores "+key):continue
		var enemies: Array = boss_run.model.s.enemies
		var species := str(enemies[0].species)
		check(species==(Chief.ID if key=="combat_1_7" else "closure_watch"),"new and moved bosses use the right identity")
		if species==Chief.ID:
			var m: Model = boss_run.model
			var before: int = enemies[0].distance
			for step in range(4): m._advance(1,true)
			check(before-int(enemies[0].distance)==5 and int(enemies[0].rush_phase)==0,"human boss telegraphs, rushes, then recovers")
		else:
			check(boss_run.model.BossSkills.salvo(enemies[0]),"moved boss retains its two-shot salvo")
			boss_run.model._advance(2,true)
			check(str(enemies[0].ranged_phase)=="prepare","moved boss opens its original guard")
			roundtrip(boss_run,"moved boss preparation")
			boss_run.model._advance(3,true)
			check(boss_run.model.Ranged.active(boss_run.model.s).size()==2,"moved boss actually launches both projectiles")
			roundtrip(boss_run,"moved boss two projectiles")
	check(Art.profile(0,1,7,6).path.ends_with("slum_lower.png"),"new first district selects shantytown art")
	check(Art.profile(5,1,7,6).path==Art.profile(0,1,8,5).path,"new third district inherits original city art")
	var old := Live.new()
	var path := "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/single_17/combat_single_17_r3_n20101.json"
	check(old.restore(path) and int(old.s.map_version)<6 and old.next_region_id()==3,"earned legacy save keeps original next district")

func test_preview() -> void:
	for region_entry in ["entry_1","entry_3"]:
		var base:=Live.new()
		if not check(base.restore(audit_output.path_join(region_entry+".json")),"preview entry restores"):continue
		var state: Dictionary=JSON.parse_string(JSON.stringify({"campaign":base.s,"combat":JSON.parse_string(base.model.serialized_state()),"profile":base.profile}))
		for room in base.current_nodes():
			if not room.kind in ["combat","boss"]:continue
			var probe:=Live.new()
			if not check(probe.restore_state(state.duplicate(true)),"fresh preview probe restores"):continue
			var before:=probe.model.serialized_state()
			var pressure:=2 if room.route=="duct" else int(probe.s.pressure)
			var preview:=probe.preview_encounter_formation(room,pressure)
			check(probe.model.serialized_state()==before,"preview does not alter combat or random streams")
			probe.s.node=room.id;probe.s.floor=room.floor;probe.s.pressure=pressure
			probe._begin_combat(room)
			var values:=func(e):return [str(e.get("species","")),int(e.hp),int(e.def),int(e.distance),int(e.speed),e.get("salvo_total",0)]
			check(preview.active.map(values)==probe.model.s.enemies.map(values) and preview.reserve.map(values)==probe.model.s.reinforcements.map(values),"new district preview matches actual encounter HP, approach and salvo")

func play_first_gate() -> void:
	var c := new_world()
	var fights: Array = []
	for step in range(45):
		if int(c.s.region)!=0 or c.s.phase in ["lost","won"]:break
		match str(c.s.phase):
			"map":
				if c.opening_supply_ready():
					c.open_field_shop();c.reward(str(c.reward_options()[0]));continue
				if c.field_shop_ready() and c.open_field_shop():
					var index: int=c.s.offers.find_custom(func(o):return o.type=="part" and int(o.price)<=int(c.s.credits))
					if index>=0:c.buy(index)
					c.leave()
				var choices := c.choices()
				choices.sort_custom(func(a,b):return int(a.floor)>int(b.floor) if a.floor!=b.floor else int(a.lane)<int(b.lane))
				if not check(c.enter(int(choices[0].id)),"play first district node"):break
			"combat":
				var summary := fight(c)
				fights.append(summary)
				check(c.s.phase=="reward","first district encounter clears through legal input")
			"reward":c.reward("skip")
			"gate":
				report.append({"case":"first_gate","fights":fights,"deck":c.model.s.deck,"parts":c.equipped_parts()})
				save_fixture(c,"played_first_gate")
				return
			"shop":c.leave()
			"supply","event","bypass":
				c.resolve("skip");c.leave()
	report.append({"case":"first_gate","phase":c.s.phase,"floor":c.s.floor,"fights":fights})
	check(false,"actual first-district play reaches the new boss victory")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/six_regions_"):quit(2);return
	audit_output=OS.get_environment("QA_OUTPUT_DIR")
	test_maps()
	route_fixture()
	test_bosses()
	test_preview()
	play_first_gate()
	var file:=FileAccess.open(audit_output.path_join("report.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"play":report},"  "))
	print("COMPLETE six_regions_rules checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
