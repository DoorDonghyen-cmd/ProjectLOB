extends "res://tests/reward_flow_production_ui.gd"
const Live = preload("res://redesign/live_campaign.gd")

func spent_entry() -> Live:
	var c := Live.new()
	c.draw_seed_for_replay = func() -> String: return ""
	c.start("single", 17, 0, "balanced", 4, "work", true)
	c.advance_departure(true)
	check(c.enter(int(c.choices()[0].id)), "enter production from a new run")
	var m: Model = c.model
	m.s.enemies = [{"kind": "runner", "name": "QA target", "hp": 2000, "max_hp": 2000,
		"def": 0, "speed": 0, "distance": 100, "burn": 0, "lane": 0}]
	m.s.reinforcements = []
	m.s.encounter_total = 1
	m.s.deployed = 1
	m.s.wave = 1
	for _i in 80:
		if m.can_recycle(): break
		var accepted := false
		if m.s.magazine.is_empty(): accepted = m.reload_magazine()
		else:
			m.s.fire_heat_trial.rounds = 1
			var probe := Model.new()
			probe.s = Model.simulation_state(m.s)
			probe.fire()
			accepted = m.cool_magazine() if int(m.s.heat) > 0 and not probe.s.history.back().detail.get("forced_cooling", {}).is_empty() else m.fire()
		if not check(accepted, "spend owned ammunition through actual commands"): break
	check(m.can_recycle() and m.s.magazine.is_empty(), "reach an empty deck while the encounter continues")
	return c

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/ammo_recycle_20261119/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	root.content_scale_size = Vector2i.ZERO
	for extent in [Vector2i(1280, 800), Vector2i(1170, 540), Vector2i(844, 390)]:
		root.size = extent
		var c := spent_entry()
		await mount(c)
		var suffix := "%dx%d" % [extent.x, extent.y]
		var before: String = c.model.serialized_state()
		await settle()
		check(c.model.serialized_state() == before, "empty deck waits for manual input")
		check(shown("Reload") and not host.campaign_hud.node("Reload").disabled and host.campaign_hud.node("ReloadName").text == "다시 섞기",
			"production exposes the available recycle command " + suffix)
		check(host.campaign_hud.node("ReloadLight").visible and host.campaign_hud.node("Fire").disabled and host.campaign_hud.node("FireCost").text == "다시 섞기 가능",
			"recycle availability is readable in the existing HUD")
		check(c.save(Live.SAVE) == OK, "save an exhausted actual production state")
		await capture("recycle_ready_" + suffix)
		await launch_title()
		await tap("resume")
		c = host.campaign
		check(c.model.can_recycle() and host.campaign_hud.node("ReloadName").text == "다시 섞기", "title resume retains the exhausted deck")
		var expected := Model.new()
		expected.restore_state(JSON.parse_string(c.model.serialized_state()))
		check(expected.reload_magazine(), "resolve the matching shuffle for comparison")
		var used_before: int = Model.Reserve.spent(c.model.s)
		host.campaign_hud.board.speed_scale = 0.02
		await tap("Reload")
		check(int(c.model.s.recycles) == 1 and not c.model.s.magazine.is_empty() and int(c.model.s.emergency_uses) == 0, "real touch input loads the owned deck")
		check(c.model.s.magazine == expected.s.magazine and c.model.s.draw == expected.s.draw and c.model.s.heat == expected.s.heat and c.model.s.turns == expected.s.turns,
			"the UI command matches the actual shuffle, heat and turn cost")
		check(not host.campaign_hud.node("ReloadLight").visible and host.campaign_hud.node("ReloadName").text == "탄창 교체", "refilled magazine clears the recycle prompt")
		await capture("recycle_loaded_" + suffix)
		await launch_title()
		await tap("resume")
		c = host.campaign
		check(int(c.model.s.recycles) == 1 and c.model.s.magazine == expected.s.magazine and Model.Reserve.spent(c.model.s) == used_before,
			"completed shuffle and cumulative use restore from the title")
		host.campaign_hud.board.speed_scale = 0.02
		await tap("Fire")
		check(Model.Reserve.spent(c.model.s) > used_before, "the next cycle continues accumulating actual expenditure")
	host.queue_free()
	await settle()
	print("AMMO RECYCLE UI checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
