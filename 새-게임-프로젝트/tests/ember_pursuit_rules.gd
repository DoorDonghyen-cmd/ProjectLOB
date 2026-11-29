extends SceneTree

const Campaign = preload("res://redesign/campaign.gd")
const Model = preload("res://redesign/model.gd")
const Content = preload("res://redesign/content.gd")
const Ember = Model.ConditionalParts
const Forecast = preload("res://redesign/forecast.gd")
const Readout = preload("res://redesign/damage_readout.gd")
const Firing = preload("res://redesign/firing_vfx.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: " + label)

func fight(rounds: Array, gun := "single") -> Model:
	var campaign := Campaign.new()
	campaign.start(gun, 17, 0, "balanced", 4, "carrier", true)
	var entered := campaign.advance_departure(true) and campaign.enter(int(campaign.choices()[0].id))
	check(entered, "opens the first encounter")
	var model: Model = campaign.model
	model.s.equipped_parts = [Ember.PART]
	model.s.magazine = rounds.duplicate()
	model.s.deck = model.s.hand + model.s.draw + model.s.discard + model.s.magazine
	model.s.heat = 0
	model.s.buff = {}
	for enemy in model.s.enemies:
		enemy.hp = 150
		enemy.max_hp = 150
		enemy.def = 0
		enemy.barrier = 0
		enemy.distance = 30 + int(enemy.lane)
	return model

func fire(model: Model, count: int) -> Array:
	model.s.fire_heat_trial.rounds = count
	if not model.fire():
		check(false, "fires " + str(count))
		return []
	return model.s.history.back().detail.results

func factor(shot: Dictionary) -> int:
	return int(shot.get("math", {}).get("conditional_parts", {}).get(Ember.PART, 100)) / 100

func mixed_parts(shot: Dictionary) -> Dictionary:
	return shot.get("math", {}).get("conditional_parts", {})

func compare_order() -> void:
	var setup := fight(["bore", "pierce", "basic_p2"])
	setup.s.fire_heat_trial.rounds = 2
	var saved_before := setup.serialized_state()
	var forecast := Forecast.analyze(setup.s, true)
	check(setup.serialized_state() == saved_before, "forecast preserves original state and RNG")
	var shots := fire(setup, 2)
	check(shots.size() == 2 and factor(shots[0]) == 1 and factor(shots[1]) == 2, "fresh burn pays only on the follow-up")
	check(factor(forecast.shots[1]) == 2 and int(forecast.shots[1].damage) == int(shots[1].damage), "forecast and live volley agree")
	check(Forecast.note(forecast, 1).contains(Ember.LABEL) and Forecast.is_combo_link(forecast, 1), "forecast explains the combo")
	var hit: Dictionary = Readout.entry(shots[1])
	check(hit.label.contains(Ember.LABEL) and hit.ledger.contains("×2") and hit.style.family == "fire", "hit text, damage calculation and fire effect agree")
	check(Firing.profile("single", shots[1], "siege_drive").part_powered, "part-powered enhanced shot")
	check(shots[1].part_effects.any(func(effect): return effect.id == Ember.PART), "part activation receipt")
	var reverse := fight(["pierce", "bore", "basic_p2"])
	var reversed := fire(reverse, 2)
	check(factor(reversed[0]) == 1 and factor(reversed[1]) == 1, "reversed order never pays")
	print("ORDER first=", shots[0].damage, "+", shots[1].damage, " reverse=", reversed[0].damage, "+", reversed[1].damage)

func check_lifetime() -> void:
	var model := fight(["bore", "pierce", "basic_p2"])
	var first := model._shot("bore", 0)
	var burn_tick := int(first.burn_tick)
	var basic := model._shot("basic_p2", 0)
	var support := model._shot("charge", 0)
	model.s.enemies[0].barrier = 1
	var blocked := model._shot("pierce", 0)
	check(factor(basic) == 1 and factor(support) == 1 and factor(blocked) == 1 and Ember.ready(model.s.enemies[0]), "basic, support and fully blocked shots preserve the chance")
	model.s.heat = 0
	var paid := model._shot("pierce", 0)
	check(factor(paid) == 2 and not Ember.ready(model.s.enemies[0]), "one paid attack per uninterrupted burn")
	model.s.heat = 0
	var reapplied := model._shot("bore", 0)
	check(factor(reapplied) == 1 and int(reapplied.burn_tick) == burn_tick and not Ember.ready(model.s.enemies[0]), "extending burn never refreshes the chance or increases tick damage")
	var restored := Model.new()
	var save := fight(["bore", "pierce", "basic_p2"])
	fire(save, 2)
	var saved := restored.restore_state(JSON.parse_string(save.serialized_state()))
	check(saved, "in-combat save restores")
	if not saved: return
	check(not Ember.ready(restored.s.enemies[0]), "saving cannot refresh a spent burn")
	restored._advance(6)
	check(not restored.s.enemies[0].has("ember_pursuit_used"), "expiry clears the spent flag")
	restored.s.heat = 0
	restored._shot("bore", 0)
	check(factor(restored._shot("pierce", 0)) == 2, "a fresh burn can be exploited again")
	var detonate := fight(["bore", "detonate", "pierce"])
	detonate._shot("bore", 0)
	detonate._shot("detonate", 0)
	check(not detonate.s.enemies[0].has("ember_pursuit_used") and int(detonate.s.enemies[0].burn) == 0, "detonation clears the ended burn")
	var relay := fight(["precise", "basic_p2"], "burst")
	relay.s.equipped_parts.append("volley_drive")
	check(relay.s.enemies.size() > 1, "relay comparison has two targets")
	relay.s.enemies[0].burn = 2
	relay.s.enemies[0].hp = 1
	var plain := Model.new()
	plain.s = Model.simulation_state(relay.s)
	plain.s.equipped_parts = ["volley_drive"]
	var plain_hit := plain._shot("precise", 0)
	var paid_hit := relay._shot("precise", 0)
	check(factor(paid_hit) == 2 and not plain_hit.secondary.is_empty() and paid_hit.secondary == plain_hit.secondary, "remaining hits on unburned targets keep their normal damage")
	var reactor := fight(["pierce", "basic_p2"], "heavy")
	reactor.s.equipped_parts.append("thermal_drive")
	reactor.s.enemies[0].burn = 2
	reactor.s.heat = Content.heat_limit(reactor.s) - 1
	var reactor_plain := Model.new()
	reactor_plain.s = Model.simulation_state(reactor.s)
	reactor_plain.s.equipped_parts = ["thermal_drive"]
	var hot := reactor._shot("pierce", 0)
	var hot_plain := reactor_plain._shot("pierce", 0)
	check(factor(hot) == 2 and int(hot.shock_damage) > 0 and hot.shock_damage == hot_plain.shock_damage, "Reactor's heat wave keeps its unboosted damage")

func check_scatter() -> void:
	var model := fight(["pierce", "pierce", "basic_p2"], "scatter")
	check(model.s.enemies.size() > 1, "random forecast has multiple targets")
	model.s.enemies[0].burn = 3
	var saved_before := model.serialized_state()
	var forecast := Forecast.random_analyze(model.s, false, Callable(), 2)
	var first_chance := float(forecast.shots[0].part_probabilities.get(Ember.PART, 0))
	var second_chance := float(forecast.shots[1].part_probabilities.get(Ember.PART, 0))
	check(is_equal_approx(first_chance, 0.5) and is_equal_approx(second_chance, 0.25), "random target probabilities account for a previous hit consuming the chance")
	check(model.serialized_state() == saved_before, "random forecast preserves the source state")

func check_mixed_build() -> void:
	var sequence := fight(["disrupt", "bore", "pierce", "basic_p2"])
	sequence.s.equipped_parts = [Ember.PART, Ember.CONTROL, Ember.HEAT]
	var prepared := fire(sequence, 1)
	sequence.s.fire_heat_trial.rounds = 2
	var prediction_from_setup := Forecast.analyze(sequence.s, true)
	var follow_up := fire(sequence, 2)
	check(int(prepared[0].slowed) > 0 and int(follow_up[0].burn_added) > 0, "real support and incendiary rounds set up control and burn")
	check(mixed_parts(prediction_from_setup.shots[0]) == mixed_parts(follow_up[0]) and mixed_parts(prediction_from_setup.shots[1]) == mixed_parts(follow_up[1]), "live firing order allocates the conditional bonuses exactly as forecast")
	check(mixed_parts(follow_up[0]).has(Ember.CONTROL) and mixed_parts(follow_up[1]).has(Ember.PART), "a burn shot can spend the control bonus before the finisher")
	var planned := fight(["disrupt", "pierce", "basic_p2"])
	planned.s.equipped_parts = [Ember.CONTROL]
	planned.s.fire_heat_trial.rounds = 2
	var forecast := Forecast.analyze(planned.s, true)
	var actual := fire(planned, 2)
	check(mixed_parts(actual[0]).is_empty() and mixed_parts(actual[1]) == {Ember.CONTROL: 200}, "control changes the payoff of the next shot")
	check(Forecast.is_combo_link(forecast, 1) and forecast.shots[1].damage == actual[1].damage, "control preview predicts the follow-up")
	var restored := Model.new()
	check(restored.restore_state(JSON.parse_string(planned.serialized_state())), "spent control marker survives saving")
	if not restored.s.is_empty():
		check(mixed_parts(restored._shot("pierce", 0)).is_empty(), "follow-up cannot pay twice on the same enemy")
	var model := fight(["pierce", "basic_p2"])
	model.s.equipped_parts = [Ember.PART, Ember.CONTROL, Ember.HEAT]
	model.s.enemies[0].burn = 3
	model.s.enemies[0].slow_left = 2
	model.s.enemies[0].slow_used = true
	model.s.heat = Content.hot_threshold(model.s)
	var cold := Model.new()
	cold.s = Model.simulation_state(model.s)
	cold.s.heat = 0
	var plain := Model.new()
	plain.s = Model.simulation_state(model.s)
	plain.s.equipped_parts = []
	var overheat := Model.new()
	overheat.s = Model.simulation_state(model.s)
	overheat.s.heat = Content.heat_limit(overheat.s) - 1
	var before := model.serialized_state()
	var prediction := Forecast.analyze(model.s, true)
	check(model.serialized_state() == before, "mixed forecast preserves the source state")
	var combined: Dictionary = fire(model, 1)[0]
	var bare: Dictionary = fire(plain, 1)[0]
	var cold_shot: Dictionary = fire(cold, 1)[0]
	var overheat_shot: Dictionary = fire(overheat, 1)[0]
	check(mixed_parts(combined) == {Ember.PART: 200, Ember.CONTROL: 200, Ember.HEAT: 150}, "three different conditions can multiply on a single cartridge")
	check(combined.math.raw == 6 * bare.math.raw and combined.damage == prediction.shots[0].damage, "mixed build reaches ×6 and agrees with its prediction")
	check(not mixed_parts(cold_shot).has(Ember.HEAT) and not mixed_parts(overheat_shot).has(Ember.HEAT), "heat part needs a hot but safe shot")
	check(int(overheat_shot.heat_after) >= Content.heat_limit(overheat.s), "overheat counterexample actually hits the limit")
	check(Readout.entry(combined).label.contains("잔불 ×2 · 경직 ×2 · 고열 ×1.5"), "hit explains each source of the combined damage")
	print("MIXED bare=", bare.damage, " cold=", cold_shot.damage, " combined=", combined.damage, " overheating=", overheat_shot.damage)

func check_acquisition() -> void:
	const Data = preload("res://redesign/campaign_content.gd")
	const Tags = preload("res://redesign/tag_build.gd")
	var state := fight(["bore", "pierce"]).s
	var old := state.duplicate(true)
	old.erase("ember_pursuit_version")
	check(Ember.enabled(state) and not Tags.enabled(state), "standard new campaign enables the part")
	check(Tags.offerable(state, Ember.PART) and not Tags.offerable(old, Ember.PART), "new standard run only; prior standard saves retain the pool")
	var without_burn := state.duplicate(true)
	without_burn.deck = ["pierce", "basic_p2"]
	check(not Tags.offerable(without_burn, Ember.PART), "standard pool needs a round that applies burn")
	check(not Tags.offerable(without_burn, Ember.CONTROL) and Tags.offerable(state, Ember.HEAT), "standard pool follows control tools and offers the heat option")
	var with_control := state.duplicate(true)
	with_control.deck.append("disrupt")
	check(Tags.offerable(with_control, Ember.CONTROL), "standard pool supports a deck with a disruption round")
	with_control.ember_pursuit_version = 1
	check(not Tags.offerable(with_control, Ember.CONTROL) and not Tags.offerable(with_control, Ember.HEAT) and Tags.offerable(with_control, Ember.PART), "earlier ember-only saves keep their pool")
	check(not Tags.offerable(state, "tag_copy"), "other tag parts remain in the tag comparison")
	var found_shop := false
	var found_elite := false
	for seed_value in range(17, 65):
		for elite in [false, true]:
			var node := {"id": 10401, "kind": "combat" if elite else "shop", "region": 1, "floor": 4, "elite": elite}
			var offers := Data.offers(node, seed_value, 0, "single", [], [], [], [], 4, 1, state)
			if not offers.any(func(offer): return offer.id == Ember.PART): continue
			if elite: found_elite = true
			else: found_shop = true
	check(found_shop and found_elite, "standard shop and elite pools can both present the part")
	var intro_node := {"id": 10502, "kind": "shop", "region": 1, "floor": 5}
	for deck in [["pierce", "basic_p2"], ["bore", "bore", "disrupt", "pierce"]]:
		state.deck = deck
		for seed_value in [17, 23, 41]:
			var offers := Data.offers(intro_node, seed_value, 0, "single", [], [], [], [], 4, 1, state)
			var conditional := offers.filter(func(offer): return Ember.LABELS.has(offer.id))
			check(not conditional.is_empty() and conditional.size() < offers.size() and conditional.all(func(offer): return int(offer.price) == 30), "first region-two shop includes an affordable-to-plan-for conditional choice")
			if deck.has("bore"):
				check(conditional.any(func(offer): return offer.id == Ember.PART), "a fire build sees the matching follow-up")
			else:
				check(conditional.all(func(offer): return offer.id == Ember.HEAT), "a deck without a setup round gets the heat option")
	var pre_intro := state.duplicate(true)
	pre_intro.ember_pursuit_version = 2
	var intro := state.duplicate(true)
	intro.ember_pursuit_version = 3
	var seen_part := [Ember.PART]
	var offered_before := Data.offers(intro_node, 17, 0, "single", [], seen_part, [], [], 4, 1, pre_intro)
	check(Data.offers(intro_node, 17, 0, "single", [], seen_part, [], [], 4, 1, intro) == offered_before, "another introduction does not replace existing offers after a conditional part has been seen")
	check(Data.offers(intro_node, 17, 1, "single", [], [], [], [], 4, 1, intro) == Data.offers(intro_node, 17, 1, "single", [], [], [], [], 4, 1, pre_intro), "reroll retains the regular pool and selection")
	var tagged := fight(["bore", "pierce"])
	tagged.s.tag_build_version = Tags.VERSION
	tagged.s.enemies[0].burn = 3
	for shot_index in range(2):
		var shot := tagged._shot("pierce", 0)
		check(factor(shot) == 1 and int(shot.math.get("tag_percent", 0)) == 200, "tag comparison keeps its repeated burn multiplier")
	var legacy := fight(["pierce"])
	legacy.s.erase("ember_pursuit_version")
	legacy.s.enemies[0].burn = 2
	check(factor(legacy._shot("pierce", 0)) == 1, "old standard rules are restored")

func check_shared_ammo() -> void:
	const Tags = preload("res://redesign/tag_build.gd")
	const Data = preload("res://redesign/campaign_content.gd")
	var part := Tags.SHARED_SINGLE
	var model := fight(["pierce", "bypass", "precise", "basic_p2"])
	var state := model.s
	state.equipped_parts = [part]
	for round_id in ["pierce", "bypass", "bore_c", "arc", "precise", "basic_p2", "disrupt"]:
		var eligible: bool = round_id in ["pierce", "bypass", "bore_c", "arc"]
		var shot := model._shot(round_id, 0)
		check(int(shot.math.get("tag_add", 0)) == (1 if eligible else 0), "one direct damage for a matching family: " + round_id)
		check(Tags.card_bonus(state, round_id, [part]).add == (1 if eligible else 0), "card matches the resolver: " + round_id)
		check(Tags.shared_note(state, round_id).is_empty() != eligible, "only eligible cards get a connection: " + round_id)
		if eligible: check(Tags.hit_label(shot.part_effects).text == "단타+1", "hit displays the real bonus")
	check(Content.part_spec(part, state).value == "+1", "normal part describes the live amount")
	var trial := state.duplicate(true)
	trial.tag_build_version = Tags.VERSION
	check(Tags.shot(trial, "pierce", [part], {}, 0, 5).add == 2, "tag prototype keeps its +2")
	var legacy := state.duplicate(true)
	legacy.ember_pursuit_version = 3
	check(not Tags.offerable(legacy, part) and Tags.shot(legacy, "pierce", [part], {}, 0, 5).add == 0, "earlier standard saves preserve the previous rules")
	state.deck = ["pierce", "pierce_c", "basic_p2", "charge"]
	check(not Tags.offerable(state, part), "variants of one family do not unlock the shop part")
	state.deck.append("bypass")
	check(Tags.offerable(state, part), "two matching families unlock the offer")
	var found := {}
	for seed_value in range(17, 145):
		for kind in ["shop", "combat"]:
			var node := {"id": 10401, "kind": kind, "region": 1, "floor": 4, "elite": kind == "combat"}
			var offers := Data.offers(node, seed_value, 0, "single", [], ["volley_drive"], [], [], 4, 1, state)
			if offers.any(func(offer): return offer.id == part): found[kind] = true
		if found.size() == 2: break
	check(found.size() == 2, "regular and elite pools can actually present the shared part")
	var pair := fight(["pierce", "bypass", "precise"])
	pair.s.equipped_parts = [part]
	pair.s.fire_heat_trial.rounds = 2
	var prediction := Forecast.analyze(pair.s, true)
	var restored := Model.new()
	check(restored.restore_state(JSON.parse_string(pair.serialized_state())), "live part and flag survive restore")
	var results := fire(restored, 2)
	for index in range(results.size()):
		check(int(prediction.shots[index].damage) == int(results[index].damage) and results[index].math.tag_add == 1, "forecast agrees after restore for each distinct family")

func check_fire_combo() -> void:
	const Tags = preload("res://redesign/tag_build.gd")
	var part := Tags.SHARED_FIRE
	var m := fight(["bore", "detonate", "bore_c"])
	m.s.equipped_parts = [part]
	var comparison := Model.new()
	comparison.s = m.s.duplicate(true)
	comparison.s.equipped_parts = []
	m.s.fire_heat_trial.rounds = 2
	var prediction := Forecast.analyze(m.s, true)
	var shots := fire(m, 2)
	var baseline := fire(comparison, 2)
	check(shots[0].math.get("tag_add", 0) == 0 and shots[1].math.tag_add == 1, "only the second distinct fire family is boosted")
	check(int(shots[1].detonation) == int(baseline[1].detonation), "the direct bonus does not multiply detonation")
	check(prediction.shots[1].damage == shots[1].damage and Tags.hit_label(shots[1].part_effects).text == "화염+1", "forecast and impact show the bonus")
	check(Forecast.fire_combo_note(prediction.shots[0]).is_empty() and Forecast.fire_combo_note(prediction.shots[1]) == "화염 연계 +1", "only the active fire combo has a preview label")
	check(m.cool_magazine(), "cooling is legal after the first pair")
	var restored := Model.new()
	check(restored.restore_state(JSON.parse_string(m.serialized_state())), "the fire combo carries through a mid-magazine save")
	var last := fire(restored, 1)
	check(last[0].math.tag_add == 1, "the reverse fire order also pays after cooling and save restore")
	check(Tags.shot(m.s, "bore_c", [part], {}, 0, 6, ["bore"]).add == 0, "compressed fire does not create a second family")
	check(Tags.shot(m.s, "detonate", [part], {}, 0, 6, ["bore", "pierce", "spread"]).add == 1, "only the previous fire attack is read")
	check(Tags.shot(m.s, "spread", [part], {}, 0, 6, ["bore"]).add == 0, "fire support is not a direct fire attack")
	var reset := fight(["bore", "detonate"])
	reset.s.equipped_parts = [part]
	fire(reset, 1)
	check(reset.reload_magazine() and reset._recent_part_sources().is_empty(), "magazine replacement resets the pairing")
	var scatter := fight(["bore", "detonate"], "scatter")
	scatter.s.equipped_parts = [part]
	scatter.s.fire_heat_trial.rounds = 2
	var random := Forecast.analyze(scatter.s, true)
	var rolled := fire(scatter, 2)
	check(rolled[1].math.tag_add == 1 and int(rolled[1].damage) >= int(random.shots[1].damage_min) and int(rolled[1].damage) <= int(random.shots[1].damage_max), "scatter preview includes the real +1")
	check(Forecast.fire_combo_note(random.shots[1]) == "화염 연계 +1", "random targeting reports certainty when every target qualifies")
	var blocked := fight(["bore", "detonate"])
	blocked.s.equipped_parts = [part]
	blocked.s.enemies[0].barrier = 4
	blocked.s.fire_heat_trial.rounds = 2
	var shield := Forecast.analyze(blocked.s, true)
	check(Forecast.fire_combo_note(shield.shots[1]).is_empty(), "full shielding hides the direct-hit bonus")
	var mixed_targets := fight(["bore", "detonate"], "scatter")
	mixed_targets.s.equipped_parts = [part]
	mixed_targets.s.enemies[0].barrier = 4
	mixed_targets.s.fire_heat_trial.rounds = 2
	var uncertain := Forecast.analyze(mixed_targets.s, true)
	var slots := Forecast.fire_combo_slots(mixed_targets.s.magazine, uncertain.shots)
	check(slots.has(1) and not slots[1].certain and slots[1].label == "화염 연계 +1 · 50%", "random shield and open target yield a chance instead of a guaranteed mark")
	for gun in ["burst", "scatter"]:
		var reserved := fight(["prepare", "bore", "detonate", "bore_c"], gun)
		reserved.s.equipped_parts = [part]
		reserved.s.fire_heat_trial.rounds = 3
		var before := reserved.serialized_state()
		var planned := Forecast.analyze(reserved.s, true)
		check(reserved.serialized_state() == before, "reservation forecast leaves the original unchanged: " + gun)
		var played := fire(reserved, 3)
		check(planned.shots.map(func(shot): return shot.id) == played.map(func(shot): return shot.id), "the reserved fire round is skipped in the forecast: " + gun)
		var marked := Forecast.fire_combo_slots(["prepare", "bore", "detonate", "bore_c"], planned.shots)
		check(marked.keys() == [3] and played.back().math.get("fire_combo", 0) == 1, "only the fire combo after the reservation is marked on its actual slot: " + gun)
		check(planned.heat.fired_max == 3, "a reserved round is not counted as fired: " + gun)
	var partial := {"deck": ["bore", "bore_c", "spread", "pierce"], "equipped_parts": [part], "ember_pursuit_version": Ember.VERSION}
	check(Tags.offerable(partial, part) and Tags.fire_combo_partner(partial, ["bore", "detonate", "arc"], "bore") == "detonate", "the part can lead a one-family deck to its missing partner")
	partial.deck.append("detonate_c")
	check(Tags.fire_combo_partner(partial, ["bore", "detonate", "arc"], "bore").is_empty(), "a complete pair gives the reward slot back to general variety")
	partial.ember_pursuit_version = 4
	check(not Tags.offerable(partial, part) and Tags.shot(partial, "detonate", [part], {}, 0, 6, ["bore"]).add == 0, "previous standard saves preserve their pool and damage")
	partial.tag_build_version = Tags.VERSION
	check(Tags.shot(partial, "detonate", [part], {}, 0, 6).add == 2, "tag prototype retains unconditional fire +2")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"):
		quit(2)
		return
	compare_order()
	check_lifetime()
	check_scatter()
	check_mixed_build()
	check_acquisition()
	check_shared_ammo()
	check_fire_combo()
	print("EMBER PURSUIT RULES checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
