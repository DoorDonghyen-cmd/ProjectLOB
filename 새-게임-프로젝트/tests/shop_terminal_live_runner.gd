extends "res://tests/shop_live_runner.gd"

func field(key: String):
	return shop().get_node_or_null("%" + key)

func parts_pane() -> Control:
	return screen.workspace_overlay.get_node_or_null("%PartsPane") if is_instance_valid(screen.workspace_overlay) else null

func touch_button(button: Button) -> void:
	var available := is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled
	check(available, "button available for touch")
	if not available:
		return
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = point
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await settle()

## Core keys only (2026-11-14): 보유 탄약·현장 기록 moved into 메뉴 (파츠 장착 stays a key), 상세 is a touch on
## the product, and 교체 선택 is the 구매 key itself when the bag is full. The old key names
## still work here and take the new route, so each check below exercises what a player touches.
const MENU_ROUTES := {"Bag": "shop_bag", "LogTab": "shop_story"}

func touch_key(key: String) -> void:
	if MENU_ROUTES.has(key):
		check(not field(key).visible, "%s is no longer a shop key" % key)
		await touch_key("Tools")
		var item := screen.workspace_overlay.find_child(MENU_ROUTES[key], true, false) as Button if is_instance_valid(screen.workspace_overlay) else null
		check(item != null, "shop menu offers " + key)
		await touch_button(item)
		return
	if key == "Details":
		check(not field(key).visible, "상세 is no longer a shop key")
		var product := field("ItemName") as Control
		var point: Vector2 = product.get_global_transform_with_canvas() * (product.size * 0.5)
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.index = 0; event.position = point; event.pressed = down
			root.push_input(event, true)
			await process_frame
		await settle()
		return
	if key == "Replace":
		check(not field(key).visible and field("Buy").text == "교체 구매", "a full bag turns 구매 into 교체 구매")
		key = "Buy"
	var button := field(key) as Button
	check(is_instance_valid(button), "button exists " + key)
	await touch_button(button)

func escape() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await settle()

func set_size(resolution: Vector2i) -> void:
	root.content_scale_size = resolution
	root.size = resolution
	await settle()

func terminal_bounds(keys: Array) -> void:
	var display: Rect2 = field("Display").get_global_rect()
	var viewport := root.get_visible_rect()
	for key in keys:
		var item := field(key) as Control
		check(item != null and item.is_visible_in_tree() and display.grow(2).encloses(item.get_global_rect()), "control visible inside display: " + key)
	for key in ["Buy", "PartsButton"]:
		var item := field(key) as Control
		check(item != null and item.is_visible_in_tree() and field("ModeKeys").get_global_rect().encloses(item.get_global_rect()), "important action occupies physical key: " + key)
		check(not display.intersects(item.get_global_rect()), "important key is separate from screen content: " + key)
		check(viewport.encloses(item.get_global_rect()), "important key entirely visible: " + key)
	check(viewport.grow(2).encloses(field("Terminal").get_global_rect()), "terminal inside viewport")
	check(not display.intersects(field("ConsoleWallet").get_global_rect()), "credits on separate controls")
	check(field("ScreenGlass").mouse_filter == Control.MOUSE_FILTER_IGNORE, "glass passes input")

func load_save() -> Campaign:
	var saved := Campaign.new()
	check(saved.restore(), "isolated autosave restores")
	return saved

func check_field_shop() -> void:
	var earned := OS.get_environment("QA_BUILD_DIR").path_join("entry_burst_17_r2.json")
	var run := Campaign.new()
	if not run.restore_state(JSON.parse_string(FileAccess.get_file_as_string(earned))):
		check(false, "field shop test has a restorable map state")
		return
	run.s.shopless_wins = 3
	run.s.credits = 75
	var route: Array = run.choices().map(func(n): return n.id)
	var visited: Array = run.s.visited.duplicate()
	await set_size(Vector2i(844, 390))
	screen.campaign = run; screen.model = run.model; screen.page = "run"
	screen.redraw()
	await settle()
	var terminal := screen.find_child("FieldShop", true, false) as Button
	check(terminal != null and terminal.visible and root.get_visible_rect().encloses(terminal.get_global_rect()), "map exposes the field terminal at 844x390")
	await touch_button(terminal)
	if not run.field_shop_active() or shop() == null:
		check(false, "map button opens the real terminal")
		return
	check(field("Title").text == "보급 단말기" and not field("Reroll").visible and not field("LogTab").visible and not field("Charge").visible, "field terminal shows restricted stock and services")
	check(run.s.offers.size() == 2 and run.s.offers.all(func(offer): return offer.type == "part" and not Data.DRIVE_PARTS.has(offer.id) and Data.part_grade(offer.id, run.model.s) in [0, 1]), "two ordinary or high-grade part offers")
	check(load_save().field_shop_active(), "an open terminal restores")
	await capture("field_supply_844x390")
	shop().select_offer(1)
	await settle()
	check(run.s.offers[1].id == "radiator" and int(run.s.offers[1].price) == 18 and not field("Buy").disabled, "a high-heat earned deck has a buyable common heat-limit option")
	shop().select_offer(0)
	await touch_key("Buy")
	var bought: String = run.s.offers[0].id
	check(run.is_equipped(bought) and run.s.credits == 45 and load_save().field_shop_purchased(), "single purchase equips and is saved")
	shop().select_offer(1)
	check(field("Buy").disabled and not run.buy(1) and not run.reroll(), "a second purchase and reroll are rejected")
	await touch_key("Leave")
	check(run.s.phase == "map" and run.s.visited == visited and run.choices().map(func(n): return n.id) == route, "leaving reuses the exact map route")
	check(not run.field_shop_ready() and not load_save().field_shop_ready(), "consumed signal cannot reopen after reload")
	run.s.shopless_wins = 3
	check(run.open_field_shop() and run.leave() and run.s.credits == 45 and not run.field_shop_ready(), "leaving without a purchase keeps credits and consumes the visit")
	run.s.shopless_wins = 3
	run.s.credits = 22
	screen.redraw()
	await settle()
	await touch_button(screen.find_child("FieldShop", true, false) as Button)
	check(run.field_shop_active(), "the restocked terminal opens")
	if not run.field_shop_active(): return
	check(field("Buy").disabled, "the high-grade stock is unaffordable at 22 Cr")
	shop().select_offer(1)
	await capture("field_supply_radiator_844x390")
	await touch_key("Buy")
	check(run.s.credits == 4 and run.is_equipped("radiator") and load_save().is_equipped("radiator"), "the 18 Cr radiator equips, charges once and restores")

func run() -> void:
	var save_path := ProjectSettings.globalize_path("user://").replace("\\", "/")
	if not save_path.contains("/qa_runtime/shop_terminal_live/"):
		print("Unexpected QA save path: " + save_path)
		quit(2)
		return
	output = OS.get_environment("QA_OUTPUT_DIR")
	DirAccess.make_dir_recursive_absolute(output)
	Input.emulate_mouse_from_touch = true
	Input.emulate_touch_from_mouse = true
	screen = load("res://redesign/main.tscn").instantiate()
	screen.save_enabled = true
	root.add_child(screen)
	await settle()

	for extent in [Vector2i(1280, 800), Vector2i(1008, 454), Vector2i(2340, 1080), Vector2i(1170, 540), Vector2i(844, 390)]:
		await set_size(extent)
		await enter_shop(0, "carrier", "burst", true)
		if shop() == null or not shop().get_script().resource_path.ends_with("shop_terminal_live.gd") or field("ScreenGlass") == null:
			check(false, "modern map uses live CRT console")
			quit(1)
			return
		terminal_bounds(["Reroll", "Tools", "Leave"])
		for hidden in ["Details", "Bag", "LogTab", "Replace"]: check(not field(hidden).visible, "core keys only, no " + hidden)
		check(screen.main_scroll.get_v_scroll_bar().max_value <= screen.main_scroll.get_v_scroll_bar().page, "stock fits without outer scroll")
		check(field("ConsoleWallet").text == "75 Cr", "real credits on side controls")
		check(field("Balance").get_theme_font_size("font_size") == 32, "checkout balance uses a full pixel-font step")
		var buy_rect: Rect2 = field("Buy").get_global_rect()
		check(absf(buy_rect.position.x - field("PartsButton").get_global_rect().position.x) < 2.0, "physical purchase and parts keys share alignment")
		check(buy_rect.end.y <= field("PartsButton").get_global_rect().position.y, "purchase is first physical action")
		check(not field("StockTab").visible, "shopping needs no duplicate stock tab")
		# Growth structure v2 (2026-11-10): the compressor slot is 구동 정비 for guns with a built-in drive.
		var state: Dictionary = screen.campaign.model.s
		check(field("Charge").visible == (not screen.campaign.Ammo.tunable_drive(state).is_empty() and extent.x >= 1000) and (not field("Charge").visible or field("Charge").text.contains("구동")), "drive service appears once a drive is available")
		await capture("stock_%dx%d" % [extent.x, extent.y])
		screen.campaign.s.credits = 0
		shop().refresh()
		await settle()
		check(field("ConsoleWallet").text == "0 Cr" and field("Balance").text.contains("부족") and field("Buy").disabled, "insufficient credits are visible and prevent purchase")
		check(field("Balance").get_theme_color("font_color").r > field("Balance").get_theme_color("font_color").g, "insufficient balance has danger ink")
		screen.campaign.s.credits = 75
		shop().refresh()
		await settle()
		await touch_key("LogTab")
		check(field("Record").visible and not field("Stock").visible, "records open with quiet footer action")
		check(field("Buy").disabled and field("StockTab").visible, "record mode blocks purchase and offers return to items")
		check(field("RecordTitle").text == "다시 닫힌 난방", "regional record visible")
		await capture("record_%dx%d" % [extent.x, extent.y])
		await touch_key("StockTab")
		check(field("Stock").visible and not field("StockTab").visible and not field("Buy").disabled, "return action restores physical purchase")
		await touch_key("LogTab")
		await escape()
		check(field("Stock").visible and screen.page == "run", "Escape returns to stock")
		if extent.y == 390:
			await touch_key("PartsButton")
			check(parts_pane() != null and parts_pane().is_visible_in_tree(), "short landscape opens the shared workbench with touch")
			check(root.get_visible_rect().encloses(parts_pane().get_node("%Apply").get_global_rect()), "short landscape keeps apply on screen")
			await capture("parts_844x390")
			await touch_button(screen.workspace_overlay.get_node("%workspace_close"))
			var price := int(shop().current_offer().price)
			var remaining: int = screen.campaign.s.credits - price
			await touch_key("Buy")
			check(shop().current_offer().sold and screen.campaign.s.credits == remaining, "short landscape purchase completes on touch")

	await set_size(Vector2i(1280, 800))
	await enter_shop(0, "carrier", "burst", true)
	await fixture_offers()
	var terminal = shop()
	await touch_button(terminal.offer_button(1))
	check(field("Effect").text.contains("탄창"), "part preview shows real capacity effect")
	var capacity: int = Data.capacity(screen.model.s)
	await touch_key("Buy")
	check(shop() == terminal and field("Buy").disabled, "purchase keeps terminal and locks sold offer")
	check(screen.campaign.s.credits == 45 and Data.capacity(screen.model.s) == capacity + 1, "part purchase updates run")
	var saved := load_save()
	check(saved.s.get("credits") == 45 and saved.s.offers[1].sold and saved.s.equipped_parts.has("supply"), "autosave has purchase, balance and installed part")
	screen._to_menu()
	await settle()
	screen._resume()
	await settle()
	check(shop() != null and screen.campaign.s.phase == "shop" and field("ConsoleWallet").text == "45 Cr", "title continue reopens live terminal")

	await enter_shop()
	await fixture_offers()
	screen.campaign.s.parts.append_array(["supply", "ordinary_chain", "loader"])
	screen.campaign.s.equipped_parts = screen.campaign.s.parts.duplicate()
	screen.campaign._sync_equipped_parts()
	await touch_button(shop().offer_button(2))
	# 교체 구매 (2026-12-02): with no slot for it, the key opens the part exchange window; "보관함에
	# 두기" keeps the old buy-to-storage path, then the parts workbench swaps it in.
	check(field("Buy").text == "교체 구매", "full slots: the key says 교체 구매")
	await touch_key("Buy")
	# The plain purchase is its own key beside Confirm/Cancel, always visible (not below the list).
	var store_only = shop().find_child("PartStore", true, false)
	check(store_only != null and store_only.is_visible_in_tree() and store_only.get_parent() == field("Confirm").get_parent(), "full slots: 보관함에 두고 구매 sits beside the window's keys")
	check(shop().find_child("Candidates", true, false).get_child_count() == screen.campaign.part_exchange_options(2).size(), "full slots: the list holds only the mounted parts")
	if store_only != null: await touch_button(store_only)
	check(screen.campaign.s.parts.has("lens") and not screen.campaign.is_equipped("lens"), "full slots buy to storage")
	await touch_key("PartsButton")
	var pane = parts_pane()
	var slots: HBoxContainer = pane.get_node("%Slots")
	var apply: Button = pane.get_node("%Apply")
	check(pane.visible and pane.selected_id == "lens" and apply.disabled, "purchased part selected, pending outgoing slot")
	check(field("Stock").visible and not field("StockTab").visible, "workbench overlays the selected product")
	await touch_button(screen.workspace_overlay.get_node("%workspace_close"))
	check(parts_pane() == null and screen.campaign.s.credits == 45 and shop().current_offer().id == "lens", "close returns to the same product and balance")
	check(root.gui_get_focus_owner() == field("PartsButton"), "close returns focus to the physical parts key")
	await touch_key("PartsButton")
	pane = parts_pane()
	slots = pane.get_node("%Slots")
	apply = pane.get_node("%Apply")
	await touch_button(slots.get_child(1))
	check(not apply.disabled and pane.get_node("%Gain").visible and pane.get_node("%Loss").visible, "selected slot shows gains and losses before swap")
	await capture("parts_swap_1280x800")
	await touch_button(apply)
	check(screen.campaign.is_equipped("lens") and pane.stored_buttons.has("radiator") and screen.campaign.s.credits == 45, "swap installs part without a second charge")
	check(screen.model.s.equipped_parts.has("lens"), "live combat model updated")
	saved = load_save()
	check(saved.s.get("equipped_parts", []).has("lens") and not saved.s.equipped_parts.has("radiator"), "autosave has replacement")
	await touch_button(apply)
	check(pane.stored_buttons.has("lens") and not screen.campaign.is_equipped("lens"), "unequip sends part to storage")
	await touch_button(apply)
	check(screen.campaign.is_equipped("lens"), "equip from storage uses free slot")
	await escape()
	check(field("Stock").visible and parts_pane() == null and shop().current_offer().id == "lens", "Escape returns from the workbench to the same product")
	await touch_key("Details")
	check(screen.find_child("PartDetails", true, false) != null, "part details opens real modal")
	await escape()
	check(screen.find_child("PartDetails", true, false) == null and screen.page == "run", "Escape closes details in the shop")
	await touch_key("Bag")
	check(is_instance_valid(screen.workspace_overlay), "ammo bag opens real workspace")
	await escape()
	await touch_key("Tools")
	var menu_build := screen.workspace_overlay.find_child("city_shop_build", true, false) as Button
	check(menu_build != null, "shop menu retains the build workspace")
	await touch_button(menu_build)
	check(parts_pane() != null, "shop menu opens the same parts workbench")
	await escape()
	await touch_key("Leave")
	check(shop() == null and screen.campaign.s.phase == "map", "leave returns to map")
	saved = load_save()
	check(saved.s.get("phase") == "map" and saved.s.credits == 45 and saved.s.equipped_parts.has("lens"), "map autosave retains loadout")

	await enter_shop()
	await fixture_offers()
	while screen.model.s.deck.size() < screen.model.deck_limit():
		screen.model.s.deck.append("basic_p1")
	var size_before: int = screen.model.s.deck.size()
	shop().refresh()
	await settle()
	check(not field("Buy").disabled and field("Buy").text == "교체 구매", "full deck has a legal exchange on the purchase key")
	await touch_key("Replace")
	check(field("ReplaceOverlay").visible and field("Confirm").disabled, "exchange waits for choice")
	var part_store = shop().find_child("PartStore", true, false)
	check(part_store == null or not part_store.visible, "the ammo exchange has no part storage key")
	field("Leave").grab_focus()
	check(root.gui_get_focus_owner() == field("Cancel"), "exchange keeps focus inside its modal")
	await escape()
	check(not field("ReplaceOverlay").visible and screen.campaign.s.credits == 75, "cancel does not spend")
	await touch_key("Replace")
	await touch_button(field("Candidates").get_child(0))
	await touch_key("Confirm")
	check(screen.model.s.deck.size() == size_before and screen.model.s.deck.has("precise_p1") and screen.campaign.s.credits == 63, "ammo swap spends once and keeps deck size")
	await touch_key("Charge")
	check(screen.campaign.s.compressor_charges == 2 and screen.campaign.s.credits == 45, "non-magazine compression available")
	await touch_key("Reroll")
	check(screen.campaign.s.credits == 42 and field("Charge").disabled, "refresh preserves charge lock")
	saved = load_save()
	check(saved.s.get("credits") == 42 and saved.s.compressor_charges == 2, "refresh and compression persist")

	await set_size(Vector2i(1008, 454))
	await enter_shop(0, "carrier", "burst", true)
	await fixture_offers()
	screen.campaign.s.parts.append("opening")
	await touch_key("PartsButton")
	pane = parts_pane()
	var compact_display := root.get_visible_rect()
	check(compact_display.encloses(pane.get_node("%Apply").get_global_rect()), "compact parts action stays in the viewport")
	check(compact_display.encloses(pane.get_node("%Slots").get_global_rect()), "compact parts mount stays in the viewport")
	await capture("parts_1008x454")
	await touch_button(pane.stored_buttons["opening"])
	check(field("PartsButton").text.contains("판매") and pane.get_node("%PartDismantle").text == "판매 +10 Cr", "shop exposes the sale on the part mount")
	await touch_button(pane.get_node("%PartDismantle"))
	var prompt: Node = screen.find_child("PartSaleConfirmation", true, false)
	await capture("sell_stored_1008x454")
	await touch_button(prompt.find_child("DialogCancel", true, false))
	check(parts_pane() == pane and screen.campaign.s.parts.has("opening") and screen.campaign.s.credits == 75, "sale cancel keeps the same part and balance")
	await touch_button(pane.get_node("%PartDismantle"))
	prompt = screen.find_child("PartSaleConfirmation", true, false)
	await touch_button(prompt.find_child("DialogConfirm", true, false))
	check(parts_pane() == pane and not pane.stored_buttons.has("opening"), "sale refreshes the storage list in place")
	check(field("ConsoleWallet").text == "85 Cr" and not load_save().s.parts.has("opening"), "sale updates the terminal and autosave")
	await set_size(Vector2i(844, 390))
	await touch_key("PartsButton")
	pane = parts_pane()
	var active_slots: HBoxContainer = pane.get_node("%Slots")
	await touch_button(active_slots.get_child(1))
	check(pane.selected_id == "radiator" and pane.get_node("%PartDismantle").is_visible_in_tree()
		and pane.get_node("%Apply").is_visible_in_tree(), "equipped part can be sold or removed in the short layout")
	await touch_button(pane.get_node("%PartDismantle"))
	prompt = screen.find_child("PartSaleConfirmation", true, false)
	check(prompt != null and prompt.find_children("*", "Label", true, false).any(func(label): return label.text.contains("판매 시 장착 해제")),
		"selling an equipped part shows that it will be removed")
	await capture("sell_equipped_844x390")
	await touch_button(prompt.find_child("DialogConfirm", true, false))
	check(screen.campaign.equipped_parts() == ["volley_drive"] and screen.model.s.equipped_parts == ["volley_drive"]
		and screen.campaign.s.credits == 95 and not screen.campaign.sell_part("radiator"), "sale removes the active effect and pays exactly once")
	var sold_save := load_save()
	check(sold_save.equipped_parts() == ["volley_drive"] and not sold_save.s.parts.has("radiator") and sold_save.s.credits == 95, "active sale survives a reload")
	await escape()
	await set_size(Vector2i(1008, 454))
	await enter_shop(0, "carrier", "burst", true)
	var tags = preload("res://redesign/tag_build.gd")
	screen.model.s.ember_pursuit_version = screen.model.ConditionalParts.VERSION
	screen.campaign.s.parts.append(tags.SHARED_FIRE)
	check(screen.campaign.equip(tags.SHARED_FIRE), "shop can equip the fire combo part")
	screen.campaign.s.offers[0] = {"id":"detonate", "type":"ammo", "price":12, "sold":false}
	shop().select_offer(0)
	check(field("Effect").text.split("\n")[1].contains("다른 화염탄 뒤 직접 피해 +1"), "compact terminal surfaces the pairing above the regular effect line")
	await capture("fire_combo_shop_1008x454")
	screen.campaign.s.offers[1] = {"id":tags.SHARED_FIRE, "type":"part", "price":30, "sold":false}
	screen.model.s.deck = ["bore", "bore_c", "basic_p2"]
	shop().select_offer(1)
	check(field("Effect").text.contains("기폭탄 필요"), "shop names the missing family before purchase")
	screen.model.s.deck.append("detonate_c")
	shop().refresh()
	check(field("Effect").text.contains("소이·기폭탄 보유"), "compressed partner counts as a distinct fire family")
	screen.campaign.s.offers[2] = {"id":tags.SHARED_SINGLE, "type":"part", "price":30, "sold":false}
	shop().select_offer(2)
	check(field("Effect").text.contains("적용 탄환 3장"), "shop counts eligible cartridges and excludes basic rounds")
	await set_size(Vector2i(1280, 800))

	for region in range(5):
		await enter_shop(region, "expedition", "heavy")
		await touch_key("LogTab")
		var story: Dictionary = preload("res://redesign/city_story.gd").SHOPS[region]
		check(field("Title").text == screen.campaign.node().name, "current region name %d" % region)
		check(field("Greeting").text == story.greeting and field("Memo").text + "\n" + field("Transcript").text == story.story, "current region story %d" % region)
	screen.preferences.data.motion = "instant"
	await enter_shop()
	check(shop().idle_sweep == null, "motion preference stops idle sweep")
	await enter_shop(0, "carrier", "burst", false, 2)
	screen._to_menu()
	await settle()
	screen._resume()
	await settle()
	check(shop() != null and not screen.campaign.modern_places() and shop().field("LegacyServices").visible, "continued legacy save retains its original shop services")
	var legacy = shop()
	var legacy_offer: String = str(screen.campaign.s.offers[0].id)
	await touch_button(legacy.field("Details"))
	var readout = preload("res://redesign/readability.gd")
	check(legacy.field("RulesText").text == "\n".join(readout.shop_ammo_lines(legacy_offer, screen.model.s)), "legacy shop uses the concise ammo summary")
	await touch_button(legacy.field("CloseOverlay"))
	screen.campaign.s.parts.append("opening")
	var legacy_credits: int = int(screen.campaign.s.credits)
	await touch_button(legacy.field("Manage"))
	pane = parts_pane()
	await touch_button(pane.stored_buttons["opening"])
	await touch_button(pane.get_node("%PartDismantle"))
	prompt = screen.find_child("PartSaleConfirmation", true, false)
	await touch_button(prompt.find_child("DialogConfirm", true, false))
	check(legacy.field("Wallet").text == "%d Cr" % (legacy_credits + 10) and not load_save().s.parts.has("opening"), "legacy shop refreshes and saves the sale")
	await escape()
	await check_field_shop()

	screen.queue_free()
	await process_frame
	print("SHOP TERMINAL LIVE COMPLETE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
