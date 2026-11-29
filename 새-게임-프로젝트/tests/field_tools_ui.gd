extends "res://tests/launch_tour.gd"
## 정비 도구 on the live combat screen (2026-11-17). A measured ratchet fight (zone 3, special rounds
## in the bag) carries 비상 탄창 and 냉각 분사기: the two chips sit in the magazine row on screen,
## a tool that would do nothing explains itself, 냉각 분사기 confirms and cools without an enemy
## action, 비상 탄창 opens the bag picker and puts the picked rounds in front, and the run saves.
## 844×390 and 1170×540.
const FieldTools = preload("res://redesign/field_tools.gd")
const Content = preload("res://redesign/content.gd")
const FIXTURE := "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/burst_43/combat_burst_43_r3_n20101.json"

func control(id: String) -> Control:
	return host.find_child(id, true, false) as Control

func press(id: String) -> void:
	var button := control(id) as Button
	if check(button != null and button.is_visible_in_tree() and not button.disabled, id + " can be pressed"):
		button.pressed.emit()
	await settle()

func load_fight() -> Variant:
	var c = Campaign.new()
	if not check(c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(FIXTURE)))), "fixture restores"): return null
	# The measured run predates tools; give it the new-run version and two tools.
	for state in [c.s, c.model.s]:
		state.tools_version = FieldTools.VERSION
		state.tools = ["emergency_magazine", "cooling_spray"]
	c.s.tool_offer = ""
	host.campaign = c; host.model = c.model; host.page = "run"
	host._changed(); await settle(); await settle()
	return c

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/field_tools_20261117/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	for size in [Vector2i(844, 390), Vector2i(1170, 540)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var c = await load_fight()
		if c == null: continue
		# Layout: both chips on screen, in the top bar, clear of the place name, gun name and keys.
		var slots := control("ToolSlots")
		check(slots != null and slots.is_visible_in_tree(), tag + " tool slots shown")
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		for i in range(2):
			var chip := control("Tool%d" % i)
			check(chip != null and chip.is_visible_in_tree() and screen.encloses(chip.get_global_rect()), "%s Tool%d on screen" % [tag, i])
			for other in ["Title", "Weapon", "Bag", "Parts", "Menu", "HeatGroup", "ComboLine", "Fire", "Cool", "Reload"]:
				var node := control(other)
				if node != null and node.is_visible_in_tree():
					check(not chip.get_global_rect().intersects(node.get_global_rect()), "%s Tool%d clear of %s" % [tag, i, other])
			check(chip.get_global_rect().size.x >= 40 and chip.get_global_rect().size.y >= 34, "%s Tool%d is a touch target" % [tag, i])
		await capture("slots_" + tag)

		# 냉각 분사기 at heat 0 only explains itself.
		check(int(c.model.s.heat) == 0, tag + " the fight opens cold")
		await press("Tool1")
		check(control("ToolConfirm") == null and int(c.model.s.heat) == 0 and c.model.s.tools.size() == 2, tag + " a cold 냉각 분사기 is not spent")
		await capture("blocked_" + tag)
		host.campaign_hud.close_detail()
		await settle()

		# 비상 탄창 through the bag picker.
		var hud = host.campaign_hud
		var specials: Array = FieldTools.special_positions(c.model.s, Content)
		if check(specials.size() >= 2, tag + " the bag holds special rounds (%d)" % specials.size()):
			var expect: Array = [str(c.model.s.draw[specials[1]]), str(c.model.s.draw[specials[0]])]
			await press("Tool0")
			if check(control("EmergencyMagazinePicker") != null, tag + " 비상 탄창 opens the picker"):
				check((control("DialogConfirm") as Button).disabled, tag + " nothing picked, nothing to confirm")
				await press("PickRound%d" % specials[1])
				await press("PickRound%d" % specials[0])
				check(str((control("PickerStatus") as Label).text).contains("2 / 2"), tag + " two picked")
				var forecast_text := str((control("PickerForecast") as Label).text)
				check(forecast_text.contains("지금") and forecast_text.contains("넣은 뒤") and forecast_text.contains("최고 열"), tag + " the picker forecasts the next volley before and after")
				var forecast_label := control("PickerForecast")
				check(Rect2(Vector2.ZERO, Vector2(size)).encloses(forecast_label.get_global_rect()) and forecast_label.get_global_rect().end.y <= control("DialogConfirm").get_global_rect().position.y, tag + " the forecast is on screen above the confirm key")
				await capture("picker_" + tag)
				var turns := int(c.model.s.turns)
				await press("DialogConfirm")
				var front: Array = c.model.s.magazine.slice(0, 2)
				check(front == expect or Content.anchor(str(c.model.s.magazine[0])) == "first", tag + " picked rounds lead the magazine")
				check(int(c.model.s.turns) == turns and c.model.s.tools == ["cooling_spray"] and c.s.tools == ["cooling_spray"], tag + " no enemy action and the tool is spent")
				await capture("after_" + tag)

		# 냉각 분사기 through its confirm, on a warm magazine (as after a volley without overheating).
		c.model.s.heat = 6
		hud.refresh(); await settle()
		var turns := int(c.model.s.turns)
		await press("Tool%d" % c.model.s.tools.find("cooling_spray"))
		check(control("ToolConfirm") != null, tag + " 냉각 분사기 asks first")
		await capture("confirm_" + tag)
		await press("DialogConfirm")
		check(int(c.model.s.heat) == 0 and int(c.model.s.turns) == turns, tag + " 냉각 분사기 cools 6→0 with no enemy action")
		check(c.model.s.tools.is_empty() and c.s.tools.is_empty(), tag + " both tools spent and the run follows")

		# The run saved with its spent tools and loads back.
		var saved = Campaign.new()
		var loaded: bool = saved.restore()
		check(loaded and saved.s.get("tools", ["x"]).is_empty() and FieldTools.enabled(saved.s), tag + " the autosave carries the spent tools")
		await capture("spent_" + tag)

		# A won tool with both slots full asks which one to give up (as after an elite or boss).
		for enemy in c.model.s.enemies: enemy.hp = 0
		c.model.s.reinforcements = []; c.model.s.projectiles = []
		c.model.s.phase = "reward"
		c.sync_combat()
		c.s.tools = ["cooling_spray", "brake_anchor"]
		c._grant_tool("emergency_magazine")
		check(str(c.s.phase) == "reward" and c.s.tool_offer == "emergency_magazine", tag + " the won tool waits with full slots")
		host.remove_meta("tool_reward_seen") if host.has_meta("tool_reward_seen") else null
		host._changed(); await settle(); await settle()
		var window := control("ToolOfferWindow")
		if check(window != null and window.is_visible_in_tree(), tag + " the swap window opens on the reward screen"):
			for id in ["ToolSwap0", "ToolSwap1", "ToolLeave"]:
				var key := control(id)
				check(key != null and screen.encloses(key.get_global_rect()), "%s %s on screen" % [tag, id])
			await capture("offer_" + tag)
			await press("ToolSwap1")
			check(c.s.tools == ["cooling_spray", "emergency_magazine"] and c.s.tool_offer == "", tag + " swapping gives up the chosen tool")
			check(control("ToolOfferWindow") == null or not control("ToolOfferWindow").is_visible_in_tree(), tag + " the window closes")
	# Map shop: 상점 메뉴 → 정비 도구 → 구매 (2026-11-18).
	for size in [Vector2i(844, 390), Vector2i(1170, 540)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var shop_c = Campaign.new()
		if not check(shop_c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/ammo_upgrade_single_20261106/balance_final/shop_burst_17_r1_n503.json")))), tag + " shop fixture restores"): continue
		shop_c.s.tools_version = FieldTools.VERSION; shop_c.s.tools = ["cooling_spray"]; shop_c.s.tool_offer = ""
		shop_c._stock_tool()
		await mount(shop_c)
		check(str((control("Tools") as Button).text) == "메뉴 · 도구", tag + " the menu key tells a tool is for sale")
		await press("Tools")
		var entry := control("shop_tool_shelf")
		check(entry != null and entry.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(size)).encloses(entry.get_global_rect()), tag + " the shop menu lists the tool shelf")
		await press("shop_tool_shelf")
		check(control("ToolShelf") != null, tag + " the tool shelf opens")
		await capture("shop_shelf_" + tag)
		var credits := int(shop_c.s.credits)
		var price := int(shop_c.tool_shelf().price)
		await press("shop_buy_tool")
		check(shop_c.s.tools.size() == 2 and int(shop_c.s.credits) == credits - price, tag + " the tool is bought (%d Cr)" % price)
		check(str((control("Tools") as Button).text) == "메뉴", tag + " the menu key is plain once bought")
		await press("Tools")
		check(str((control("shop_tool_shelf") as Button).text).contains("구매 완료"), tag + " the menu shows the shelf sold")
		await capture("shop_sold_" + tag)
	# Encounter: a quiet choice hands out a tool; with full slots the swap window opens (2026-11-18).
	for size in [Vector2i(844, 390), Vector2i(1170, 540)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var ev = await event_run()
		if ev == null: continue
		ev.s.tools = ["cooling_spray", "brake_anchor"]
		host.campaign = ev; host.model = ev.model; host.page = "run"
		host._changed(); await settle(); await settle()
		check(ev.resolve("encounter", "knock" if str(ev.node().event) == "siphon" else "record"), tag + " quiet encounter choice")
		host._changed(); await settle(); await settle()
		var window := control("ToolOfferWindow")
		check(window != null and window.is_visible_in_tree(), tag + " the swap window opens on the encounter screen")
		await capture("event_offer_" + tag)
		if window != null:
			await press("ToolLeave")
			check(str(ev.s.tool_offer) == "" and ev.s.tools.size() == 2, tag + " leaving the tool keeps the slots")
	print("FIELD TOOLS UI COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

## A new run walked to its first 문 너머의 발소리 or 봉인된 유실물 encounter.
func event_run() -> Variant:
	for seed_value in range(1, 60):
		var c = Campaign.new()
		c.start("single", seed_value, 0, "balanced", 4, "carrier", true)
		for target in c.current_nodes():
			if str(target.kind) != "event" or not str(target.get("event", "")) in ["siphon", "archive"]: continue
			var rooms: Array = c.current_nodes()
			var parent: Dictionary = rooms.filter(func(n): return n.next.has(target.id))[0]
			var path: Array = [parent.id]
			var walk: Dictionary = parent
			while int(walk.floor) > 1:
				walk = rooms.filter(func(n): return n.next.has(walk.id))[0]
				path.push_front(walk.id)
			c.s.node = parent.id; c.s.floor = parent.floor; c.s.visited = path
			if c.enter(int(target.id)): return c
	check(false, "an encounter run exists")
	return null
