extends "res://tests/foundry_live_rules_runner.gd"
const Guard=preload("res://redesign/central_guard.gd")

func check_eighth_floor_reward_fit() -> void:
	var campaign := Campaign.new()
	campaign.start("amplifier", 17, 0, "balanced", 4, "carrier", true)
	campaign.s.region = 4
	var room: Dictionary = campaign.current_nodes().filter(func(node): return int(node.floor) == 8 and node.get("elite", false))[0]
	campaign.s.node = room.id
	campaign.s.floor = room.floor
	campaign.s.phase = "reward"
	campaign.s.parts = ["lens", "magazine_tail", "opening", "tag_hot_mult", "rammer", "sequencer", "cooling_breech", "afterburner", "third_striker", "support_link"]
	var piercing := ["pierce_p2", "pierce_p2_power_c", "pierce_p2_power_c", "pierce_p2_power_c", "charge_hot", "basic_p3"]
	campaign.model.s.deck = piercing
	var ammo: Array = campaign.reward_options()
	var offered: Array = campaign.part_rewards()
	check(offered.size() == 2 and offered.has("chain_sink") and offered.any(func(id): return Campaign.Ammo.DRIVE_PARTS.has(id)), "floor eight pairs third-shot cooling with the existing drive: %s" % [offered])
	check(campaign.part_rewards() == offered and campaign.reward_options() == ammo, "reopening the reward is deterministic and keeps the round choices")
	campaign.model.s.deck = ["precise", "precise_p2", "charge", "basic_p2"]
	check(campaign.part_rewards().has("duplex") and not campaign.part_rewards().has("igniter"), "a multi-hit deck receives a fitting alternative")
	campaign.model.s.deck = piercing
	campaign.s.parts.append("chain_sink")
	check(not campaign.part_rewards().has("chain_sink") and campaign.part_rewards().has("reclaimer"), "owned parts are skipped in favor of another useful high-grade part")
	campaign.s.parts.erase("chain_sink")
	check(not campaign.reward("tally") and campaign.reward("chain_sink"), "only the offered high-grade alternative can be taken")
	check(campaign.s.phase == "map" and campaign.s.parts.has("chain_sink") and not campaign.reward("siege_drive"), "the two part choices consume the same reward")

func guard(id:String=Guard.RULER,gun:String="single",ammo:Array=["basic_p3"]):
	return fixture(ammo,[Guard.unit(id,80 if id==Guard.RULER else 38 if id==Guard.CAPTAIN else 14,60)],gun)

func check_chain_sink() -> void:
	const Noble = preload("res://redesign/noble_house.gd")
	var model = guard(Guard.RULER, "single", ["precise"])
	model.s.growth_structure_version = 2
	model.s.equipped_parts = ["chain_sink"]
	for version in [2, 1]:
		model.s.growth_structure_version = version
		model.s.enemies[0].barrier = 6
		model.s.heat = 4
		var shot: Dictionary = model._shot("precise", 0, {"fired_count": 2})
		check(shot.barrier_removed == shot.blocked_hits + int(version == 2) and shot.damage == 0, "extra strip on the third round is once per round and never bypasses a hit")
		check(shot.chain_cooled == 3, "both rules retain third-round cooling")
		check(shot.part_effects.filter(func(item): return item.id == "chain_sink").size() == 1, "HUD counts the part once for the round")
	model.s.growth_structure_version = 2
	model.s.enemies[0].barrier = 6
	var first: Dictionary = model._shot("basic_p3", 0, {"fired_count": 0})
	check(first.barrier_removed == 1 and first.chain_cooled == 0, "the first round behaves as an ordinary hit")
	var second: Dictionary = model._shot("basic_p3", 0, {"fired_count": 1})
	check(second.barrier_removed == 2 and second.damage == 0 and second.chain_cooled == 0, "the second round also strips extra, with cooling still on the third")
	for fired_count in [1, 2]:
		for id in ["basic_p3", "pierce"]:
			model.s.enemies[0].barrier = 6
			model.s.enemies[0].shield_trial = Noble.PIERCE_ONLY
			var strict: Dictionary = model._shot(id, 0, {"fired_count": fired_count})
			check(strict.barrier_removed == (2 if id == "pierce" else 0), "strict shield retains the original ammo rule")
			check(not strict.part_effects.any(func(item): return item.id == "chain_sink" and item.label.contains("차폐")), "no false extra strip label for a strict shield")
	check(Campaign.Ammo.part_spec("chain_sink", model.s).text.contains("두 번째와 세 번째"), "current part card describes both shots")
	var ready = guard(Guard.RULER, "single", ["basic_p3"])
	ready.s.growth_structure_version = 2
	ready.s.equipped_parts = ["chain_sink"]
	ready.s.enemies[0].barrier = 3
	ready.s.phase = "ready"
	ready.s.magazine = ["basic_p3"]
	ready._record("load", {"load_order": ["cool", "basic_p3"]})
	ready._record("fire", {"results": [{"id": "cool"}]})
	var predicted := Forecast.analyze(ready.s, true)
	check(predicted.shots.size() == 1 and predicted.shots[0].barrier_removed == 2, "the next-shot preview includes the extra strip")
	check(Forecast.outcome(predicted.shots[0]).contains("−2"), "the preview displays stacks removed rather than blocked hits")
	check(ready.fire() and ready.s.enemies[0].barrier == predicted.enemies[0].barrier, "the next-shot preview matches the live shield")

func check_first_patrol_artillery() -> void:
	var campaign := Campaign.new()
	campaign.start("amplifier", 17, 0, "balanced", 4, "carrier", true)
	campaign.s.region = 4
	var first: Dictionary = campaign.choices().filter(func(node): return int(node.id) == 40101)[0]
	check(campaign.enter(int(first.id)), "enter the production first patrol")
	var m = campaign.model
	var gunner: Dictionary = m.s.enemies[2]
	check(gunner.species == Guard.ARTILLERY and gunner.ranged_left == 2 and gunner.ranged_rearm == 18, "current patrol keeps the two-action opening and records the longer follow-up")
	var opening: Dictionary = m.s.duplicate(true)
	var previous := opening.duplicate(true)
	previous.enemies[2].erase("ranged_rearm")
	var invalid := opening.duplicate(true)
	invalid.enemies[2].ranged_rearm = 17
	check(not Model.new().restore_state(invalid), "unexpected follow-up lengths are rejected")
	invalid = opening.duplicate(true)
	invalid.enemies[2].ranged_left = 18
	check(not Model.new().restore_state(invalid), "the longer interval cannot be used as the first preparation")
	var old := Model.new()
	check(old.restore_state(previous), "older artillery saves still load")
	check(Model.new().restore_state(opening), "current artillery saves preserve the opening clock")

	m._advance(1)
	check(Ranged.active(m.s).is_empty(), "the first round has not launched after one action")
	m._advance(1)
	check(Ranged.active(m.s).size() == 1 and m.s.projectiles[0].distance == 38, "first launch retains the original distance")
	old._advance(2)
	check(old.s.projectiles == m.s.projectiles, "first projectile is identical in the old and new encounters")
	var ignored := Model.new()
	check(ignored.restore_state(m.s), "the live first projectile restores")
	ignored._advance(7)
	check(ignored.s.phase == "lost" and ignored.s.loss_reason == "projectile", "ignoring the unchanged first round is lethal")

	var setup = preload("res://redesign/samples/campaign_trial_setup.gd")
	for model in [m, old]:
		model.s.projectiles[0].distance = 2
		setup.load_magazine(model, ["basic_p2"])
		check(model.fire() and Ranged.active(model.s).is_empty(), "a real shot intercepts the pressure round")
	check(old.s.enemies[2].ranged_left == 2 and gunner.ranged_left == 18, "interception starts the saved encounter's own follow-up")
	check(Ranged.intent(gunner) == "발사까지 18행동" and Model.new().restore_state(m.s), "the extended clock is public and survives restore")
	var expected := Forecast.reload_now(m.s)
	check(m.reload_magazine() and m.s.enemies == expected.enemies, "reload forecast advances the extended clock exactly")
	var safe_clock: Dictionary = m.s.duplicate(true)
	for enemy in safe_clock.enemies:
		if enemy.species != Guard.ARTILLERY: enemy.distance = 100
	var until_followup: int = safe_clock.enemies[2].ranged_left
	for action in range(until_followup - 1): Ranged.advance(safe_clock, 0)
	check(Ranged.active(safe_clock).is_empty(), "no follow-up projectile before the countdown expires")
	check(Ranged.advance(safe_clock,0).any(func(event): return event.kind == "projectile_launch"), "second projectile launches at the end of the new countdown")
	var later := first.duplicate(true)
	later.floor = 2
	var stock: Array = [Data._enemy(Guard.unit(Guard.ARTILLERY, 11, 38, 2))]
	Guard.tune_first_patrol(later, stock)
	check(not stock[0].has("ranged_rearm"), "later artillery patrol keeps its original timing")

func check_captain_orders(floor_number: int) -> void:
	var campaign := Campaign.new()
	campaign.start("amplifier", 17, 0, "balanced", 4, "carrier", true)
	campaign.s.region = 4
	var room: Dictionary = campaign.current_nodes().filter(func(node): return int(node.floor) == floor_number and node.get("elite", false))[0]
	campaign.s.floor = room.floor
	campaign.s.node = room.id
	campaign._begin_combat(room)
	var m = campaign.model
	var captain: Dictionary = m.s.enemies[0]
	var heavy: Dictionary = m.s.enemies[2]
	check(Guard.uses_personal_shield_order(captain) and captain.distance == 37 and captain.command_left == 2, "the floor %d captain starts in the front line with two actions before advance" % floor_number)
	var previous: Dictionary = m.s.duplicate(true)
	previous.enemies[0].central_version = 2
	previous.enemies[0].distance = 42
	check(Model.new().restore_state(previous) and Guard.period(previous.enemies[0]) == 2, "a saved original captain keeps the two-action rotation")
	m._advance(1)
	check(captain.command_left == 1 and heavy.distance == 36, "the first action is ordinary movement")
	m._advance(1)
	check(captain.command_left == 6 and captain.command_order == "shield" and heavy.distance == 33, "the first order still moves the front line two extra meters")
	captain.barrier = 1
	m._advance(5)
	check(captain.command_left == 1 and captain.barrier == 1 and Guard.intent(captain, false) == "차폐 +1회 · 1행동", "shield reinforcement is telegraphed six actions later")
	var snapshot: Dictionary = m.s.duplicate(true)
	var restored := Model.new()
	check(restored.restore_state(snapshot), "the revised captain can resume during a countdown")
	var expected := Forecast.reload_now(snapshot)
	check(restored.reload_magazine() and expected.enemies == restored.s.enemies, "reloading forecasts the exact captain order")
	m._advance(1)
	check(captain.barrier == 2 and heavy.barrier == 0 and captain.command_left == 6 and captain.command_order == "advance", "shield reinforcement only restores one stack on the captain")
	captain.barrier = 0
	captain.command_order = "shield"
	captain.command_left = 1
	var events: Array = Guard.advance(m.s, 0)
	check(captain.barrier == 0 and heavy.barrier == 0 and not events.any(func(event): return event.kind == "central_shield"), "a fully broken shield and the escort remain open")
	check(captain.command_left == 6 and captain.command_order == "advance", "an unavailable refill still starts the next advance countdown")

func check_final_orders() -> void:
	var campaign := Campaign.new()
	campaign.start("amplifier", 17, 0, "balanced", 4, "carrier", true)
	campaign.s.region = 4
	var room: Dictionary = campaign.current_nodes().filter(func(node): return node.kind == "boss")[0]
	campaign.s.node = room.id
	campaign.s.floor = room.floor
	campaign._begin_combat(room)
	var m = campaign.model
	var ruler: Dictionary = m.s.enemies[0]
	var rusher: Dictionary = m.s.enemies[1]
	check(Guard.uses_personal_shield_order(ruler) and ruler.command_left == 4, "live final boss starts with four actions before the first advance")
	check(Model.new().restore_state(m.s), "the new final encounter restores")
	var previous: Dictionary = m.s.duplicate(true)
	previous.enemies[0].central_version = 2
	previous.enemies[0].command_left = 2
	check(Model.new().restore_state(previous) and Guard.period(previous.enemies[0]) == 2, "saved revision-two fights retain original timing")
	var invalid: Dictionary = m.s.duplicate(true)
	invalid.enemies[1].central_version = Guard.LEADER_REVISION
	check(not Model.new().restore_state(invalid), "the command revision belongs only to leaders")
	var opening: int = rusher.distance
	m._advance(3)
	check(rusher.distance == opening - 6 and ruler.command_left == 1, "rusher's first three steps use only ordinary movement")
	m._advance(1)
	check(rusher.distance == opening - 10 and ruler.command_left == 6 and ruler.command_order == "shield", "first advance adds two meters and telegraphs the six-action shield order")
	ruler.barrier = 1
	m._advance(5)
	check(ruler.barrier == 1 and ruler.command_left == 1, "damaged shield stays at one until the command resolves")
	var before: Dictionary = m.s.duplicate(true)
	var oracle := Model.new()
	check(oracle.restore_state(before), "mid-countdown save restores")
	var expected: Dictionary = Forecast.reload_now(before)
	check(oracle.reload_magazine() and expected.enemies == oracle.s.enemies, "reload forecast preserves the new clock")
	m._advance(1)
	check(ruler.barrier == 2 and rusher.barrier == 0 and ruler.command_order == "advance" and ruler.command_left == 6, "shield issue adds one stack to the ruler only")
	ruler.barrier = 0
	ruler.command_order = "shield"
	ruler.command_left = 1
	check(Guard.intent(ruler).contains("보충 불가"), "the intent explains the empty shield")
	var blocked_issue: Array = Guard.advance(m.s, 0)
	check(ruler.barrier == 0 and not blocked_issue.any(func(event): return event.kind == "central_shield"), "a destroyed shield cannot be restored")
	check(ruler.command_order == "advance" and ruler.command_left == 6, "a failed refill still advances the order cycle")
	var elite: Dictionary = campaign.current_nodes().filter(func(node): return node.get("elite", false) and int(node.floor) not in [2, 8])[0]
	campaign.s.node = elite.id
	campaign.s.floor = elite.floor
	campaign._begin_combat(elite)
	check(m.s.enemies[0].species == Guard.CAPTAIN and m.s.enemies[0].command_left == 2, "central elite starts with its original command cadence")

func _run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/central_live/"):quit(1);return
	for seed_value in [17,731042,931104]:
		for depth in range(1,11):
			for kind in ["normal","elite","boss"]:
				var node={"id":40000+depth*100+1,"region":4,"floor":depth,"kind":"boss" if kind=="boss" else "combat","elite":kind=="elite","name":"QA"}
				var pack=Data.encounter_pack(node,seed_value,"single",0,0,11)
				var units:Array=pack.active+pack.reserve
				check(pack.active.size()==4 and pack.total>=6 and pack.total<=8,"finite declared population")
				check(units.all(Guard.active) and units.all(Guard.valid),"every central actor registered and valid")
				check(units.filter(func(e):return e.kind=="spitter").size()<=1,"at most one ranged source")
				check(units.filter(Guard.leader).size()==(0 if kind=="normal" else 1),"one public command source")
				if kind=="normal":
					var species:Array=[]
					for e in units:
						if not species.has(e.species):species.append(e.species)
					check(species.size()<=3,"ordinary fights do not stack all four roles")
				var m=fixture(["basic"])
				m.s.enemies=pack.active.duplicate(true);m.s.reinforcements=pack.reserve.duplicate(true)
				m.s.encounter_total=pack.total;m.s.deployed=4;m.assign_opening_lanes()
				check(Model.new().restore_state(m.s),"whole encounter saves")
				for gun in Ammo.GUNS:check(pack==Data.encounter_pack(node,seed_value,gun,0,0,11),"same enemies for every weapon")
				check(not Data.encounter_pack(node,seed_value,"single",0,0,10).active.any(Guard.active),"roster 10 unchanged")
				for region in range(4):
					node.region=region
					var previous=Data.encounter_pack(node,seed_value,"single",0,0,10)
					var current=Data.encounter_pack(node,seed_value,"single",0,0,11)
					if region==0 and kind=="boss":
						check(previous.active[0].hp==44 and current.active[0].hp==32,"new first gate lowers ammo demand; old roster retained")
						current.active[0].hp=44;current.active[0].max_hp=44
					check(previous==current,"earlier formations retained apart from declared first gate HP")
	for id in [Guard.CAPTAIN,Guard.RULER]:
		var m=fixture(["basic"],[Guard.unit(id,80,60),Guard.unit(Guard.RUSHER,12,40),Guard.unit(Guard.SHIELD,12,50),Guard.unit(Guard.ARTILLERY,12,70)])
		m.s.enemies[0].barrier=0;m.s.enemies[2].barrier=0
		m.s.reinforcements=[Data._enemy(Guard.unit(Guard.HEAVY,20,45))]
		m.s.encounter_total=5
		var reserve=m.s.reinforcements.duplicate(true)
		for tick in range(6):reload_exact(m)
		check(m.s.enemies[0].command_order=="advance" and m.s.enemies[0].command_left==3,"alternates exactly one order per period")
		check(m.s.enemies[0].distance==52 and m.s.enemies[1].distance==26,"public advance includes source and mobile ally")
		check(m.s.enemies[3].distance==70 and m.s.reinforcements==reserve,"artillery and reserves do not move on command")
		check(m.s.enemies[0].barrier==Guard.CAPACITY[id] and m.s.enemies[1].barrier==1 and m.s.enemies[2].barrier==0,"shield refills source and nearest eligible ally only")
		check(m.s.enemies[0].hp==80,"command never heals or caps HP")
	var m=guard(Guard.SHIELD,"single",["arc","basic"])
	var shots=fire(m,["arc","basic"])
	check(shots[0].barrier_removed==2 and shots[1].damage>0,"electric opening followed by direct HP damage")
	for tick in range(4):reload_exact(m)
	check(m.s.enemies[0].barrier==0,"shield guard never regenerates on its own")
	m=guard(Guard.SHIELD,"single",["precise_p3"]);m.s.enemies[0].barrier=1
	shots=fire(m,["precise_p3"])
	check(shots[0].blocked_hits==1 and shots[0].damage>0,"remaining multihit reaches exposed HP")
	m=fixture(["arc"],[Guard.unit(Guard.RUSHER,40,40),Guard.unit(Guard.SHIELD,12,50)])
	shots=fire(m,["arc"])
	check(m.s.enemies[1].barrier==2 and m.s.enemies[1].hp==10,"ordinary electric transfer preserves existing direct secondary damage rule")
	m=fixture(["precise_p3"],[Guard.unit(Guard.RUSHER,1,40),Guard.unit(Guard.SHIELD,12,50)])
	m.s.equipped_parts=["volley_drive"]
	shots=fire(m,["precise_p3"])
	var relays:Array=shots[0].secondary.filter(func(item):return item.kind=="relay")
	check(not relays.is_empty() and relays.back().has("barrier_removed") and relays.back().has("exposure_left"),"core relay reports central shield damage")
	m=fixture(["basic_p3"],[Guard.unit(Guard.RUSHER,80,40),Guard.unit(Guard.SHIELD,12,50)],"heavy")
	m.s.equipped_parts=["thermal_drive"];m.s.engine.levels.thermal_drive=8
	m.s.heat=Ammo.heat_limit(m.s)-1
	shots=fire(m,["basic_p3"])
	var waves:Array=shots[0].secondary.filter(func(item):return item.kind=="heat_wave")
	check(waves.size()==1 and waves[0].barrier_removed==1 and waves[0].exposure_left==0,"heat wave shows remaining central shield")
	m=guard(Guard.RULER,"single",["bore"])
	fire(m,["bore"]);check(m.s.enemies[0].hp<80,"burn bypasses shield")
	m=guard(Guard.HEAVY,"single",["shatter"])
	fire(m,["shatter"]);check(m.s.enemies[0].def==0 and Model.new().restore_state(m.s),"shattered armor persists without regrowth")
	m=guard(Guard.RULER,"single",["disrupt"]);m.s.enemies[0].command_left=1
	fire(m,["disrupt"]);check(m.s.enemies[0].command_left==1 and m.s.enemies[0].distance==59,"disrupt freezes command but not ordinary movement")
	m=fixture(["basic"],[Guard.unit(Guard.CAPTAIN,1,60),Guard.unit(Guard.RUSHER,10,40)])
	m.s.enemies[0].burn=1;m.s.enemies[0].command_left=1
	reload_exact(m);check(m.s.enemies[0].hp==0 and m.s.enemies[1].distance==38,"burn kill cancels imminent order")
	m=guard();m.s.enemies[0].command_left=1;m.s.enemies[0].distance=2
	reload_exact(m);check(m.s.phase=="lost","advance contact has predicted defeat")
	m=guard(Guard.RULER,"amplifier",["charge","basic_p5"]);m.s.enemies[0].barrier=0
	m.s.enemies[0].hp=60 # Wounded live ruler: there is no forced last-HP phase gate.
	m.s.equipped_parts=["siege_drive"];m.s.engine.levels.siege_drive=8
	fire(m,["charge","basic_p5"]);check(m.fire() and m.s.enemies[0].hp==0,"powerful build can kill without mandatory command cycle")
	for gun in ["single","burst","heavy","amplifier"]:
		m=guard(Guard.RULER,gun,["arc","basic_p3"]);m.s.enemies[0].command_left=1
		m.s.heat=Ammo.heat_limit(m.s)-1
		fire(m,["arc","basic_p3"])
		check(Model.new().restore_state(m.s),"forced cooling preserves command state "+gun)
	for seed_value in range(1,13):
		m=fixture(["arc","basic","disrupt"],[Guard.unit(Guard.RULER,80,60),Guard.unit(Guard.SHIELD,14,55)],"scatter")
		m.s.enemies[0].command_left=1;m.s.enemies[0].command_order="shield"
		m.s.enemies[0].barrier=1;m.s.enemies[1].barrier=0
		var rng=RandomNumberGenerator.new();rng.seed=seed_value;m.s.target_rng_state=str(rng.state)
		for ammo in ["arc","basic","disrupt"]:check(m.load_round(ammo),"scatter load")
		var before:=JSON.stringify(m.s)
		var prediction=Forecast.analyze(m.s,true,true)
		check(before==JSON.stringify(m.s),"random command preview does not consume live RNG")
		check(m.confirm() and m.fire(),"random volley")
		for i in range(2):
			var e=m.s.enemies[i];var p=prediction.enemies[i]
			check(e.hp>=p.hp_min and e.hp<=p.hp_max and e.distance>=p.distance_min and e.distance<=p.distance_max,"random result within published range")
		check(Model.new().restore_state(m.s),"random command persistence")
	m=guard()
	for key in ["central_version","command_left","barrier_max"]:
		for value in [-1,0.5,100,"bad"]:
			var bad=m.s.duplicate(true);bad.enemies[0][key]=value
			check(not Model.new().restore_state(bad),"reject malformed central state "+key)
	var c=Campaign.new();c.start("single",17)
	check_first_patrol_artillery()
	check_captain_orders(2)
	check_captain_orders(8)
	check_eighth_floor_reward_fit()
	check_chain_sink()
	check_final_orders()
	check(c.s.roster_version==Data.Residential.VERSION,"new run uses the current roster")
	for version in range(1,Data.Residential.VERSION+1):
		var saved={"campaign":c.s.duplicate(true),"combat":c.model.s.duplicate(true),"profile":c.profile.duplicate(true)}
		saved.campaign.roster_version=version
		var copy=Campaign.new();check(copy.restore_state(saved) and copy.s.roster_version==version,"saved roster remains pinned")
		copy.s.region=4
		check((copy.current_nodes().filter(func(n):return n.kind=="boss")[0].name=="탑의 지배자")== (version>=11),"final gate identity follows saved roster")
	var file=FileAccess.open(OS.get_environment("QA_OUTPUT_DIR").path_join("rules.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures}));file.close()
	print("CENTRAL LIVE RULES COMPLETE checks=%d failures=%d"%[checks,failures]);quit(0 if failures==0 else 1)
