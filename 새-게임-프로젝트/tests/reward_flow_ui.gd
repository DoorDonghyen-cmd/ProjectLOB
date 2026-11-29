extends "res://tests/early_parts_trial_ui.gd"

const Flow = preload("res://redesign/samples/opening_build/reward_flow_campaign.gd")
const Rules = preload("res://tests/reward_flow_rules.gd")

func shown(id: String) -> bool:
	var control := host.find_child(id, true, false) as Control
	return control != null and control.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(control.get_global_rect())

func credit_row(id: String, caption: String, amount: String, detail: String = "") -> void:
	var row := host.find_child(id + "Credit", true, false) as Control
	if not check(row != null and shown(id + "Credit"), "visible credit row " + id): return
	check(row.get_node("Caption").text == caption and row.get_node("Detail").text == detail
		and row.get_node("Amount").text == amount, "credit row reads correctly " + id)
	var panel := host.find_child("PayoutPanel", true, false) as Control
	for name in ["Caption", "Detail", "Amount"]:
		var label := row.get_node(name) as Label
		var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, label.get_theme_font_size("font_size")).x
		check(width <= label.size.x + 1.0 and panel.get_global_rect().encloses(label.get_global_rect()), "credit text fits panel " + id + "/" + name)
	var total := host.find_child("Total", true, false) as Label
	check(is_equal_approx(row.get_node("Amount").get_global_rect().end.x, total.get_global_rect().end.x), "amount shares the total's right edge " + id)

func play_first_fight(run: Flow) -> void:
	var id: int = run.choices()[0].id
	await tap("map_node_%d" % id)
	await tap("city_enter_%d" % id)
	for action in ["Fire", "Fire", "Fire", "Fire", "Reload", "Fire"]:
		if run.s.phase != "combat": break
		var hud: Control = host.campaign_hud
		hud.board.speed_scale = 0.01
		await tap(action)

func open_shop(preview, path: String) -> Flow:
	var trial := Flow.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not check(data is Dictionary and trial.restore_state(data), "earned midgame shop loads"): return null
	trial.credit_rewards = true
	trial.opening = Flow.Opening.COMPLETE
	trial._stock_shop(trial.node())
	preview._mount(trial)
	host = preview.game
	await settle()
	return trial

func check_late_terminal(preview: Control, suffix: String) -> void:
	var trial := Rules.late_shop_fixture(4, 40502)
	if not check(trial != null, "late Central shop fixture opens"): return
	preview._mount(trial)
	host = preview.game
	await settle()
	await tap("Offer1")
	var kind := host.find_child("Kind", true, false) as Label
	check(shown("Buy") and shown("PartsButton") and kind != null and kind.text.contains("6층 다중 차폐"), "threat is presented with the fitting part")
	for key in ["Kind", "ItemName"]:
		var label := host.find_child(key, true, false) as Label
		if not check(label != null and shown(key), "visible late shop text " + key): continue
		var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, label.get_theme_font_size("font_size")).x
		check(width <= label.size.x + 1.0, "late shop text fits without clipping " + key)
	await capture("late_part_" + suffix)
	var original: Array = trial.equipped_parts()
	await tap("Buy")
	check(trial.s.parts.has("breaker") and trial.equipped_parts() == original and trial.s.credits == 70, "the advertised part goes to storage")
	await tap("PartsButton")
	var pane := host.workspace_overlay.get_node_or_null("%PartsPane") as Control
	if check(pane != null and pane.selected_id == "breaker", "purchase opens on the correct part in the existing mount"):
		var slots := pane.get_node("%Slots") as HBoxContainer
		await choose_mode(pane, str(slots.get_child(0).name))
		var apply := pane.get_node("%Apply") as Button
		check(not apply.disabled and pane.get_node("%Loss").visible, "mount shows the old part's loss before switching")
		await choose_mode(pane, str(apply.name))
		check(trial.is_equipped("breaker") and trial.equipped_parts().size() == original.size() and trial.s.credits == 70, "mount swaps without a second payment")
		await choose_mode(host.workspace_overlay, "workspace_close")
	await tap("Offer2")
	check(shown("Kind") and kind.text.contains("6층 다중 차폐") and shown("Buy"), "same threat is shown for the ammo alternative")
	await capture("late_bundle_" + suffix)
	var price: int = trial.s.offers[2].price
	await tap("Buy")
	check(trial.s.offers[2].sold and trial.s.credits == 70 - price, "advertised rounds can be bought from the terminal")
	await tap("Tools")
	var menu := host.find_child("shop_boss_supply", true, false) as Button
	if check(menu != null and shown("shop_boss_supply"), "boss reservation is listed in the late store menu"):
		await tap("shop_boss_supply")
		check(shown("boss_supply_shield") and shown("boss_supply_heat")
			and host.find_child("boss_supply_heat", true, false).disabled, "either route is visible with unaffordable reservations disabled")
		await choose_mode(host.workspace_overlay, "workspace_close")
	trial.s.credits = 100
	await tap("Tools")
	await tap("shop_boss_supply")
	var deck: Array = trial.model.s.deck.duplicate()
	await capture("boss_supply_" + suffix)
	await tap("boss_supply_heat")
	check(trial.s.credits == 52 and trial.boss_supply_reserved() == "장기전 방열" and trial.model.s.deck == deck, "reservation charges the wallet without changing non-boss ammo")
	var purchase: Dictionary = host.interactions.transactions.back()
	check(purchase.command == "boss_supply" and purchase.targets.any(func(path): return path.ends_with("/ConsoleWallet")), "reservation acknowledges the balance change")
	await tap("Tools")
	await tap("shop_boss_supply")
	check(not shown("boss_supply_shield") and not shown("boss_supply_heat"), "only one kit can be reserved")
	await choose_mode(host.workspace_overlay, "workspace_close")
	# Let the real UI click finish before replacing the scene and its audio player.
	await create_timer(0.25).timeout
	await return_to_chooser(preview)

func check_late_checkpoint_resume(preview: Control) -> void:
	root.size = Vector2i(844, 390)
	await settle()
	await choose_mode(preview, "LateShopTrial")
	check(preview.late_shop_menu.visible, "late shop entry chooser is reachable")
	await capture("late_checkpoint_844x390")
	await choose_mode(preview, "LateShop_spike_r5")
	if not check(is_instance_valid(preview.game), "late checkpoint opens from the public launcher"): return
	host = preview.game
	var run: Flow = host.campaign
	check(run.s.seed == "43" and int(run.s.difficulty) == 1 and int(run.s.node) == 40502, "opens the earned difficulty-one Spike shop")
	await tap("Offer1")
	await tap("ItemName")
	var selector := host.find_child("PreviewPartSlot", true, false) as OptionButton
	if check(selector != null and shown("PreviewPartBefore") and shown("PreviewPartAfter"), "shows part effects before purchase"):
		selector.select(1)
		selector.item_selected.emit(1)
		check(host.find_child("PreviewPartBefore", true, false).text.contains("제3 격발기"), "comparison changes with the selected outgoing slot")
		await capture("late_part_compare_844x390")
		await choose_mode(host.workspace_overlay, "workspace_close")
	await tap("Tools")
	await tap("shop_owned_response")
	var pane := host.workspace_overlay.get_node_or_null("%PartsPane") as Control
	check(pane != null and pane.selected_id == "breaker" and not run.is_equipped("breaker"), "owned answer opens the mount without spending or installing")
	await choose_mode(host.workspace_overlay, "workspace_close")
	await tap("Offer2")
	await tap("ItemName")
	check(is_instance_valid(host.workspace_overlay), "response round details open before purchase")
	await capture("late_ammo_compare_844x390")
	await choose_mode(host.workspace_overlay, "workspace_close")
	await tap("Buy")
	await tap("Tools")
	await tap("shop_boss_supply")
	check(shown("BossSupplyOutgoing") and shown("BossSupplyIncoming_heat"), "boss reservation displays both sets of rounds")
	await capture("boss_supply_compare_844x390")
	await tap("boss_supply_heat")
	await tap("Reroll")
	var credits: int = run.s.credits
	await tap("Tools")
	await tap("shop_title")
	check(shown("resume"), "ordinary title continues the isolated reservation")
	await tap("resume")
	var resumed: Flow = host.campaign
	check(resumed != run and resumed.s.credits == credits and resumed.boss_supply_reserved() == "장기전 방열"
		and resumed.model.s.deck == run.model.s.deck and canonical(resumed.s.offers) == canonical(run.s.offers), "title reopens the same wallet, reservation, deck and rerolled stock")
	check(not resumed.buy_boss_supply("shield") and resumed.s.credits == credits and resumed.bundle_bought, "resume cannot charge for a second reservation or reset the bundle")
	await tap("Tools")
	await tap("shop_boss_supply")
	check(shown("BossSupplyOutgoing") and shown("BossSupplyIncoming_heat") and not shown("boss_supply_heat"), "reserved comparison remains readable after resume")
	await choose_mode(host.workspace_overlay, "workspace_close")
	await create_timer(0.25).timeout
	await return_to_chooser(preview)
	await choose_mode(preview, "LateShopTrial")
	await choose_mode(preview, "LateShopResume")
	host = preview.game
	check(is_instance_valid(host) and host.campaign.s.credits == credits and host.campaign.boss_supply_reserved() == "장기전 방열",
		"the launcher resumes the same isolated trial after closing its game scene")
	await return_to_chooser(preview)

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/reward_flow_20261117/"):
		quit(2)
		return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	root.content_scale_size = Vector2i.ZERO
	var preview := Preview.instantiate()
	root.add_child(preview)
	for extent in [Vector2i(1280, 800), Vector2i(1170, 540), Vector2i(844, 390)]:
		root.size = extent
		await settle()
		var suffix := "%dx%d" % [extent.x, extent.y]
		await choose_mode(preview, "RewardFlow")
		host = preview.game
		var c: Flow = host.campaign
		check(c.credit_rewards and not host.save_enabled and host.debug_session, "comparison opens with the isolated game")
		await play_first_fight(c)
		if not check(c.s.phase == "reward", "first fight reached its legal receipt"):
			quit(1)
			return
		check(shown("Title") and shown("Skip") and shown("Total") and shown("Balance") and not shown("Choices"), "cash screen has only result and payment " + suffix)
		var backdrop = host.find_child("Backdrop", true, false)
		check(backdrop != null and backdrop.actor == null and backdrop.texture != null, "only the location is drawn behind the credits " + suffix)
		credit_row("Victory", "승리 보상", "+6 Cr")
		credit_row("Efficiency", "탄약 절약", "+1 Cr", "소모 9발 / 기준 9발")
		check(host.find_child("Total", true, false).text == "+7 Cr", "total is presented separately from the ledger")
		await capture("receipt_" + suffix)
		if extent == Vector2i(844, 390):
			var real_payout: Dictionary = c.payout.duplicate()
			var real_balance: int = int(c.s.credits)
			# Exercise the maximum row count independently of the first fight.
			c.payout.merge({"intercept": 2, "route": 3, "total": 12}, true)
			c.s.credits += int(c.payout.total) - int(real_payout.total)
			host.redraw()
			await settle()
			check(shown("PayoutPanel") and shown("Skip"), "full four-row receipt fits the short display")
			credit_row("Intercept", "첫 압력탄 요격", "+2 Cr")
			credit_row("Route", "환기구 보상", "+3 Cr")
			await capture("all_credits_" + suffix)
			c.payout = real_payout
			c.s.credits = real_balance
			host.redraw()
			await settle()
		await tap("Skip")
		check(shown("OpeningSupply") and not shown("FieldShop"), "the next map action opens only first supply " + suffix)
		await capture("map_" + suffix)
		await tap("OpeningSupply")
		check(c.opening_supply_active() and shown("Confirm") and not shown("Skip") and not shown("Credits"), "three-round supply has one confirm and no duplicate credit action " + suffix)
		var title := host.find_child("Title", true, false) as Label
		check(title != null and title.text == "첫 탄 보급", "opening supply reads as a new step")
		await capture("supply_" + suffix)
		await tap("Confirm")
		check(c.s.phase == "map" and not shown("OpeningSupply") and c.model.s.deck.size() == 14, "package applies and releases the route " + suffix)
		await return_to_chooser(preview)
		var path: String = Rules.MID_SHOPS.rivet3 if extent == Vector2i(1170, 540) else Rules.MID_SHOP
		var trial := await open_shop(preview, path)
		if trial == null: break
		await tap("Offer1")
		var upgrade := host.find_child("Buy", true, false) as Button
		check(shown("Offer1") and shown("Buy") and upgrade.text == "파츠 개조" and not upgrade.disabled, "one eligible equipped part can be upgraded " + suffix)
		await capture("upgrade_" + suffix)
		var part: String = trial.s.offers[1].id
		var old_parts: Array = trial.s.parts.duplicate()
		var funds: int = int(trial.s.credits)
		await tap("Buy")
		check(trial.s.credits == funds - 20 and trial.s.parts == old_parts and Flow.PartTuning.shop_upgraded(trial.model.s, part) and upgrade.disabled, "live upgrade strengthens without adding a part " + suffix)
		await return_to_chooser(preview)
		trial = await open_shop(preview, path)
		if trial == null: break
		await tap("Offer2")
		check(shown("Buy") and shown("Leave") and shown("Offer2"), "bundle and key actions fit " + suffix)
		var buy := host.find_child("Buy", true, false) as Button
		check(buy != null and buy.text == "묶음 구매" and not buy.disabled, "real terminal offers the bundle " + suffix)
		await capture("bundle_" + suffix)
		var offer: Dictionary = trial.s.offers[2]
		var previous_deck: Array = trial.model.s.deck.duplicate()
		var before: int = trial.s.credits
		await tap("Buy")
		for id in offer.rounds:
			check(trial.model.s.deck.count(id) == previous_deck.count(id) + 1, "actual mixed round is delivered " + str(id))
		check(trial.model.s.deck.size() == previous_deck.size() and trial.s.credits == before - int(offer.price) and buy.disabled, "one purchase swaps two rounds at the listed price " + suffix)
		await tap("Leave")
		check(trial.s.phase == "map", "bundle shop returns to map " + suffix)
		await return_to_chooser(preview)
		var supplied := Flow.new()
		if not check(Rules.play_resupply_win(supplied), "isolated resupply victory for UI"): break
		preview._mount(supplied)
		host = preview.game
		await settle()
		check(shown("Skip") and not shown("EfficiencyCredit") and host.find_child("Total", true, false).text == "+4 Cr", "resupply total and exit fit " + suffix)
		credit_row("Resupply", "비상 보급", "−2 Cr", "1회")
		await capture("resupply_" + suffix)
		await tap("Skip")
		await return_to_chooser(preview)
		if extent.y in [390, 540]: await check_late_terminal(preview, suffix)
	await check_late_checkpoint_resume(preview)
	check(not FileAccess.file_exists(Campaign.SAVE) and FileAccess.file_exists(preview.LATE_SHOP_SAVE), "only the isolated trial file was written")
	preview.free()
	print("REWARD FLOW UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
