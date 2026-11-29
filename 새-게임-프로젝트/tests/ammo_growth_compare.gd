extends "res://tests/faction_combat_compare.gd"
## Same naturally acquired patrol-shop save, no granted money/cards/stars or future draw search.
var growth_choices: Array = []

func fight(c) -> Dictionary:
	var before := {"turns":int(c.model.s.turns),"shots":int(c.model.s.shots),"reloads":int(c.model.s.reloads)}
	var actions: Array = []
	for step in range(250):
		if c.model.s.phase != "ready": break
		var action := pick_action(c.model)
		if not check(act(c.model,action), "public earned fight action"): break
		actions.append(action)
	var result := {"phase":c.model.s.phase,"turns":int(c.model.s.turns)-before.turns,"shots":int(c.model.s.shots)-before.shots,"reloads":int(c.model.s.reloads)-before.reloads,"cools":actions.filter(func(a): return a.kind=="cool").size(),"recycles":c.model.s.get("recycles",0),"actions":actions}
	c.sync_combat()
	return result

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\","/").contains("/qa_runtime/ammo_growth_20261122/"): quit(2); return
	OS.set_environment("QA_POLICY","survival")
	var c = Live.new()
	check(c.restore_state(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/faction_patrol_shop.json"))), "restore earned source")
	c.draw_seed_for_replay = func(): return "171122"
	check(c.leave(), "leave earned shop without buying")
	var prefix: Array = []
	for step in range(30):
		if c.workshop_open(): break
		match str(c.s.phase):
			"map":
				var choices: Array = c.choices()
				var services: Array = choices.filter(func(n): return n.get("workshop",false))
				if not check(not choices.is_empty() and c.enter(int((services[0] if not services.is_empty() else choices[0]).id)), "legal route to workshop"): break
			"combat":
				var outcome := fight(c); prefix.append(outcome)
				if outcome.phase != "reward": break
			"reward":
				if not check(c.reward("skip"), "earned settlement continue"): break
			"supply","event":
				if not c.s.resolved: check(c.resolve("skip"), "keep intervening service")
				check(c.leave(), "leave intervening service")
			"shop","bypass": check(c.leave(), "leave intervening room")
			_: break
	if not check(c.workshop_open(), "earned route reaches real workshop"):
		print("AMMO GROWTH COMPARE failures=%d" % failures.size()); quit(1); return
	var base_path := output.path_join("earned_workshop.json")
	check(c.save(base_path) == OK, "earned workshop saves")
	for branch in ["keep","ammo","part"]:
		var next = Live.new()
		check(next.restore(base_path), "same earned branch restore " + branch)
		next.draw_seed_for_replay = func(): return "171122"
		var original: Array = next.model.s.deck.duplicate()
		var original_money := int(next.s.credits)
		var selected := ""
		if branch == "ammo":
			var eligible: Array = next.growable_ammo_ids()
			for id in ["pierce_p1","bore","arc","basic_p3"] + eligible:
				if eligible.has(id): selected = str(id); break
			check(next.resolve("grow_ammo",selected), "buy actual one-round growth")
		elif branch == "part":
			var options: Array = next.workshop_part_options()
			if not options.is_empty(): selected = str(options[0]); check(next.resolve("part_tune",selected), "part alternative remains usable")
			else: check(next.resolve("skip"), "no remaining star opportunity")
		else: check(next.resolve("skip"), "preserve actual credits")
		var price := original_money - int(next.s.credits)
		check(next.model.s.deck.size() == original.size(), "all branches keep ammunition count")
		check(next.save(output.path_join(branch+"_after_work.json")) == OK, "paid branch saves")
		check(next.leave(), "leave after one comparison work")
		for step in range(20):
			if next.s.phase == "combat": break
			if next.s.phase == "map": check(next.enter(int(next.choices()[0].id)), "same next encounter")
			elif next.s.phase in ["supply","event"]:
				if not next.s.resolved: next.resolve("skip")
				next.leave()
			else: break
		check(next.s.phase == "combat", "earned next combat available")
		var outcome := fight(next)
		growth_choices.append({"branch":branch,"selected":selected,"paid":price,"before_money":original_money,"money_before_fight":original_money-price,"deck_before":original,"deck_after":next.model.s.deck.duplicate(),"outcome":outcome})
		check(next.save(output.path_join(branch+"_after_fight.json")) == OK, "actual outcome saves")
	FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"source":"tests/fixtures/faction_patrol_shop.json","prefix":prefix,"choices":growth_choices,"policy":"existing public next-volley survival; fixed encounter shuffle 171122; no future draw search; not human win rate"},"  "))
	print("AMMO GROWTH COMPARE checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
