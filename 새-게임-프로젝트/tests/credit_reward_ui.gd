extends "res://tests/early_parts_trial_ui.gd"

const Credit = preload("res://redesign/samples/opening_build/credit_reward_campaign.gd")

func checkpoint(name: String) -> Credit:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(output.path_join("../rules/" + name + ".json")))
	if not check(data is Dictionary, "earned checkpoint found " + name): return null
	var run := Credit.new()
	run.s = data.campaign
	run.profile = data.profile
	run.model.s = data.combat
	run.credit_rewards = true
	run.payout = data.payout
	run.early_terminal_used = bool(data.terminal_used)
	return run

func mount(c) -> void:
	if is_instance_valid(host): host.free()
	host = load("res://redesign/main.tscn").instantiate()
	host.save_enabled = false
	host.debug_session = true
	host.campaign = c
	host.model = c.model
	host.page = "run"
	root.add_child(host)
	await settle()

func visible(id: String) -> bool:
	var item := host.find_child(id, true, false) as Control
	return item != null and item.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(item.get_global_rect())

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/credit_reward_20261116/"):
		quit(2)
		return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	root.content_scale_size = Vector2i.ZERO
	var chooser := Preview.instantiate()
	root.add_child(chooser)
	for extent in [Vector2i(1280, 800), Vector2i(844, 390)]:
		root.size = extent
		await settle()
		var suffix := "%dx%d" % [extent.x, extent.y]
		for id in ["CreditBaseline", "CreditTrial"]:
			var button := chooser.find_child(id, true, false) as Control
			check(root.get_visible_rect().encloses(button.get_global_rect()), "comparison entry fits " + suffix + " " + id)
			await choose_mode(chooser, id)
			host = chooser.game
			check(host.campaign.credit_rewards == (id == "CreditTrial") and not host.save_enabled, "fresh comparison entry " + id)
			await return_to_chooser(chooser)
		chooser.hide()
		var current := checkpoint("reward_2")
		if current == null: break
		await mount(current)
		check(visible("Skip") and visible("Fit") and not visible("Credits") and current.payout.efficiency > 0, "automatic reward receipt fits " + suffix)
		await capture("cash_out_" + suffix)
		await tap("Skip")
		check(current.s.phase == "map" and visible("FieldShop"), "terminal opens after second win " + suffix)
		await tap("FieldShop")
		check(current.s.phase == "shop" and visible("Buy") and visible("Leave"), "terminal primary controls fit " + suffix)
		await capture("terminal_" + suffix)
		await tap("Offer0")
		await tap("Buy")
		await tap("Offer1")
		await tap("Buy")
		check(current.s.credits == 20 and current.model.s.deck.has("pierce_p2") and current.model.s.deck.has("cool"), "two live ammo purchases " + suffix)
		await tap("Leave")
		check(current.s.phase == "map" and not visible("FieldShop"), "terminal is single visit")
		var with_intercept := checkpoint("reward_3")
		if with_intercept == null: break
		await mount(with_intercept)
		var gain := host.find_child("Gain", true, false) as Label
		check(gain != null and gain.text.contains("첫 압력탄 요격 +2 Cr"), "first intercept shown on receipt")
		await capture("intercept_" + suffix)
		var gate := checkpoint("first_gate")
		if gate == null: break
		await mount(gate)
		check(visible("Option_mastery_basic") and visible("Apply"), "basic ammo mastery is selectable " + suffix)
		await tap("Option_mastery_basic")
		await capture("basic_mastery_" + suffix)
		await tap("Apply")
		check(gate.gate_ready() and gate.model.s.mastery.basic == 1, "basic ammo mastery applied through live control")
		host.free()
		host = null
		chooser.show()
	check(not FileAccess.file_exists(Campaign.SAVE), "comparison left the main save alone")
	chooser.free()
	print("CREDIT REWARD UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
