extends "res://tests/early_parts_trial_ui.gd"

const FirstReward = preload("res://redesign/samples/opening_build/first_reward_campaign.gd")

func on_screen(item: Control) -> bool:
	return item != null and item.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(item.get_global_rect())

func play_to_second_reward(run: FirstReward) -> void:
	var next := run.next_normal_encounter()
	await tap("map_node_%d" % next)
	await tap("city_enter_%d" % next)
	for action in range(18):
		if run.s.phase != "combat": break
		var hud = host.campaign_hud
		hud.board.speed_scale = 0.01
		if host.model.s.magazine.is_empty():
			await tap("Reload")
		else:
			hud.select_budget(2, false)
			await tap("Fire")
	check(run.s.phase == "reward" and int(run.s.clears) == 2, "real combat opens the second reward")

func check_second_reward_checkpoint(preview: Control, part: String, suffix: String) -> void:
	var initial := ""
	var recommended: String = FirstReward.TAILORED_PACKAGES[part][0]
	for choice: String in [recommended, "vent"]:
		await choose_mode(preview, "SecondReward")
		check(on_screen(preview.find_child("SecondReward_" + part, true, false)), "part checkpoint is visible " + part)
		if part == "support_link" and choice == recommended: await capture("second_reward_picker_" + suffix)
		await choose_mode(preview, "SecondReward_" + part)
		host = preview.game
		if not check(is_instance_valid(host), "second reward checkpoint opens " + part): return
		var branch: FirstReward = host.campaign
		var snapshot := JSON.stringify([branch.s, branch.model.s, branch.profile])
		if initial.is_empty(): initial = snapshot
		check(snapshot == initial and not host.save_enabled, "both packages start from the same isolated state")
		check(branch.first_ammo_reward() and int(branch.s.node) == FirstReward.SECOND_REWARD_NODE and branch.equipped_parts() == [part], "actual second win opens the right part checkpoint")
		check(branch.reward_options().slice(0, 2) == [recommended, "vent"], "both comparison packages are offered together")
		await tap("city_reward_" + choice)
		if choice == recommended: await capture("second_checkpoint_" + part + "_" + suffix)
		var expected := branch.deck_with_opening_package(choice)
		await tap("Confirm")
		check(branch.s.phase == "map" and branch.model.s.deck == expected and int(branch.s.clears) == 2, "checkpoint pays out the selected package and opens the real map")
		await return_to_chooser(preview)

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"):
		quit(2)
		return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	root.content_scale_size = Vector2i.ZERO
	var preview := Preview.instantiate()
	root.add_child(preview)
	for extent in [Vector2i(1280, 800), Vector2i(844, 390)]:
		root.size = extent
		await settle()
		var suffix := "%dx%d" % [extent.x, extent.y]
		check(on_screen(preview.find_child("FirstRewardAmmo", true, false)) and on_screen(preview.find_child("FirstRewardPart", true, false)) and on_screen(preview.find_child("Investment", true, false)), "new and previous comparisons fit " + suffix)
		check(on_screen(preview.find_child("FirstRewardStarter", true, false)), "starter round comparison fits " + suffix)
		check(on_screen(preview.find_child("FirstRewardPackage", true, false)), "part-specific packages fit " + suffix)
		check(on_screen(preview.find_child("SecondReward", true, false)), "direct second reward button fits " + suffix)
		await capture("first_reward_picker_" + suffix)
		await choose_mode(preview, "FirstRewardAmmo")
		host = preview.game
		if not check(is_instance_valid(host), "ammo-first opens"): break
		var original: FirstReward = host.campaign
		var checkpoint := JSON.stringify([original.s, original.model.s, original.profile])
		check(original.s.gun == "single" and original.s.outfit == "work" and original.first_ammo_reward(), "Rivet in Worn Workwear at the real first reward")
		await tap("city_reward_precise_p2")
		await capture("first_ammo_" + suffix)
		await tap("Confirm")
		check(original.model.s.deck.count("precise_p2") == 2 and original.equipped_parts().is_empty(), "baseline awards the original ammo package")
		await play_to_second_reward(original)
		check(not original.first_ammo_reward(), "baseline second reward uses ordinary rules")
		await return_to_chooser(preview)

		var cases: Array = FirstReward.PART_AMMO.keys().map(func(id): return [id, "FirstRewardPart"])
		cases.append(["support_link", "FirstRewardStarter"])
		cases.append(["support_link", "FirstRewardPackage"])
		cases.append(["executioner", "FirstRewardPackage"])
		for entry: Array in cases:
			var id: String = entry[0]
			var mode: String = entry[1]
			var tailored := mode == "FirstRewardPackage"
			var starter := id == "support_link" and mode != "FirstRewardPart"
			await choose_mode(preview, mode)
			host = preview.game
			if not check(is_instance_valid(host), "part-first opens"): break
			var branch: FirstReward = host.campaign
			check(JSON.stringify([branch.s, branch.model.s, branch.profile]) == checkpoint, "both choices start from the same first victory")
			check(not host.save_enabled and branch.part_rewards() == FirstReward.PART_AMMO.keys() and branch.reward_options().is_empty(), "isolated first reward offers three parts")
			var starting: Array = branch.model.s.deck.duplicate()
			var expected := starting.duplicate()
			if starter:
				var basic: String = branch.replaceable_basics()[0]
				expected[expected.find(basic)] = FirstReward.STARTER_ROUND
			await tap("city_reward_" + id)
			if id == "magazine_tail": await capture("first_tail_" + suffix)
			if id == "support_link" and not tailored: await capture(("first_starter_support_" if starter else "first_support_") + suffix)
			if starter:
				var replacement_note := host.find_child("Fit", true, false) as Label
				check(on_screen(replacement_note) and replacement_note.text.replace(char(0x2060), "").contains(FirstReward.STARTER_NOTE), "first reward displays the starter round substitution before claim")
			await tap("Confirm")
			check(branch.s.phase == "map" and branch.equipped_parts() == [id] and branch.model.s.deck == expected and not branch.reward(id), "claim equips exactly one part and applies the selected deck substitution once")
			await play_to_second_reward(branch)
			var tailored_package: Array = FirstReward.TAILORED_PACKAGES[id] if tailored else []
			var match_id: String = tailored_package[0] if tailored else FirstReward.PART_AMMO[id]
			check(branch.first_ammo_reward() and branch.reward_options()[0] == match_id, "matching ammo appears first in the second reward")
			if tailored: check(branch.reward_options()[1] == "vent", "thermal package stays beside the part recommendation")
			var fit := host.find_child("Fit", true, false) as Label
			var note: String = FirstReward.TAILORED_NOTES[id] if tailored else FirstReward.MATCH_NOTES[id]
			check(on_screen(fit) and fit.text.replace(char(0x2060), "").contains(note), "visible explanation names the link")
			check(on_screen(host.find_child("Confirm", true, false)), "matching ammo can be claimed on a small screen")
			if id == "magazine_tail": await capture("second_tail_ammo_" + suffix)
			if id == "support_link" and not tailored: await capture(("second_starter_support_ammo_" if starter else "second_support_ammo_") + suffix)
			if tailored:
				var card := host.find_child("city_reward_" + match_id, true, false) as Button
				check(card.get_node("Quantity").text == "×1", "mixed package shows the real number of its lead round")
				var summary := host.find_child("Gain", true, false) as Label
				check(on_screen(summary) and summary.text.replace(char(0x2060), "") == branch.opening_ammo_package_text(match_id), "the full mixed package is visible before claiming")
				await tap("city_reward_vent")
				summary = host.find_child("Gain", true, false) as Label
				check(on_screen(summary) and summary.text.replace(char(0x2060), "").contains("열방출탄 2장"), "thermal alternative can be selected with the usual contents")
				await tap("city_reward_" + match_id)
				await capture("second_tailored_" + id + "_" + suffix)
			var prior: Array = branch.model.s.deck.duplicate()
			var expected_package: Array = branch.opening_ammo_package(match_id)
			await tap("Confirm")
			check(branch.s.phase == "map" and branch.model.s.deck.size() == starting.size(), "ammo package acquisition preserves deck size")
			if tailored: check(expected_package == tailored_package, "part-specific package contents match the expected selection")
			var additions := {}
			for ammo: String in expected_package: additions[ammo] = int(additions.get(ammo, 0)) + 1
			for ammo: String in additions:
				check(branch.model.s.deck.count(ammo) == prior.count(ammo) + additions[ammo], "confirmed package grants the displayed amount of " + ammo)
			await return_to_chooser(preview)
		for part: String in FirstReward.SECOND_REWARD_ACTIONS:
			await check_second_reward_checkpoint(preview, part, suffix)
	check(not FileAccess.file_exists(Campaign.SAVE), "comparison does not save a normal campaign")
	preview.free()
	print("FIRST REWARD TRIAL UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
