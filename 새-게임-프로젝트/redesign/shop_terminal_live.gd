extends "res://redesign/samples/shop_terminal_review/console_preview.gd"

var host
const PartChoice = preload("res://redesign/part_choice.gd")
const Tags = preload("res://redesign/tag_build.gd")
const ShopAmmoReadout = preload("res://redesign/readability.gd")
const FieldTools = preload("res://redesign/field_tools.gd")

func _feedback_transaction(event: Dictionary, effects) -> void:
	var command:=str(event.command)
	if command in ["buy","sell_part","boss_supply","reroll","buy_compressor"]:
		if int(event.before.credits)!=int(event.after.credits):
			effects.pulse(%ConsoleWallet,"money");effects.pulse(%Wallet,"money")
		effects.pulse(%Feedback,"complete")
		if command == "buy":
			var offer: Control = offer_button(int(event.value))
			effects.pulse(offer, "acquired")
			for id in effects.added_ids(event.before.equipped, event.after.equipped):
				if run.is_equipped(id): effects.install_part(%PartsButton, offer, id)
		elif command=="reroll":
			for i in range(run.s.offers.size()):effects.pulse(offer_button(i),"stock")
	elif command in ["equip","replace_part"] and not is_instance_valid(host.workspace_overlay):
		effects.pulse(%PartsButton,"installed")

func configure(screen) -> void:
	host = screen
	run = host.campaign
	selected = clampi(host.city_ui.shop_selection, 0, maxi(0, run.s.offers.size() - 1))

func _ready() -> void:
	if host == null:
		return
	bind_trade_controls()
	bind_terminal_controls()
	bind_console_controls()
	%Details.pressed.connect(open_rules)
	%Bag.pressed.connect(host._ammo_bag)
	%Tools.pressed.connect(open_tools)
	# Core keys only (2026-11-14, user "상점에 핵심버튼만 있으면 좋겠어", then "파츠 장착,
	# 지도로 이것도 중요한 것 같은데"): side keys 구매 and 파츠 장착; bottom row 새 진열,
	# 구동 정비, 메뉴 and a marked 지도로. Owned rounds and the shop story moved into 메뉴;
	# details open by tapping the product; a full bag turns 구매 into 교체 구매. The hidden
	# nodes stay (tests and effects use them).
	for key in [%Details, %Bag, %LogTab, %Replace]: key.hide()
	%PartsButton.text = "파츠 장착·판매" if not run.field_shop_active() else "파츠 장착"
	%Leave.text = "지도로  ›"
	# Leaving is a flow action: the title's dark iron face (ui/button_roles.gd); 구매 uses the shared steel action face.
	preload("res://redesign/ui/button_roles.gd").flow(%Leave)
	%Leave.custom_minimum_size.x = 120.0
	var product: Control = %ItemName.get_parent().get_parent()
	product.mouse_filter = Control.MOUSE_FILTER_STOP
	product.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	product.tooltip_text = "상세 보기"
	product.gui_input.connect(_product_input)
	get_viewport().gui_focus_changed.connect(guard_replacement_focus)
	fit()
	sync_glass_size()
	refresh()
	show_record(false)
	restart_idle_sweep()

func motion_enabled() -> bool:
	return host == null or str(host.preferences.data.motion) != "instant"

func fit() -> void:
	if size.x > 0.0 and size.y > 0.0:
		fit_area(Rect2(Vector2.ZERO, size))

func select_offer(index: int) -> void:
	host.city_ui.shop_selection = index
	super.select_offer(index)

func refresh() -> void:
	super.refresh()
	%Details.visible = not current_offer().is_empty()
	# 정비 도구 shelf (2026-11-18): the menu key says so while a tool is for sale.
	var shelf: Dictionary = run.tool_shelf() if run.has_method("tool_shelf") else {}
	%Tools.text = "메뉴 · 도구" if not shelf.is_empty() and not bool(shelf.sold) else "메뉴"
	%Charge.visible = %Stock.visible and not run.magazine_enabled()
	# v2: the compressor slot (hidden in magazine climbs) becomes 구동 정비.
	if not run.field_shop_active() and run.model.GrowthV2.enabled(run.model.s) and not Data.tunable_drive(run.model.s).is_empty():
		# A sixth key overflows the row on short screens; there 구동 정비 lives in the shop menu.
		%Charge.visible = %Stock.visible and host.ReadableUI.available(host).size.x >= 1000
		%Charge.text = drive_tune_label()
		%Charge.disabled = not run.can_tune_drive()
	if run.field_shop_active():
		%Title.text = "보급 단말기"
		%Station.text = str(run.region_info().name)
		%Reroll.hide()
		%LogTab.hide()
		if not run.first_supply_terminal():
			var category := "물품" if run.s.offers.any(func(offer): return offer.type=="ammo") else "파츠"
			%Feedback.text = category + (" 1개 구매 완료" if run.field_shop_purchased() else " 1개 구매 가능")
		%Buy.disabled = %Buy.disabled or run.field_shop_purchased()
		if run.field_shop_purchased() and not current_offer().get("sold", false):
			%Outcome.text = "이번 구매 완료"
	%SaveNotice.text = host.save_error
	%SaveNotice.visible = not host.save_error.is_empty()
	sync_core_keys()

## The side key does the one thing the selected product allows: buy, or buy by exchange.
func sync_core_keys() -> void:
	for key in [%Details, %Bag, %LogTab, %Replace]: key.hide()
	var offer := current_offer()
	exchange_buy = false
	var bundle: int = int(offer.get("replace_basics", 0))
	if offer.get("upgrade", false):
		%Buy.text = "개조 완료" if offer.sold else "파츠 개조"
		%Buy.disabled = offer.sold or not %Stock.visible or run.field_shop_purchased() or not run.is_equipped(offer.id) or int(run.s.credits) < int(offer.price)
		if not offer.sold and not run.field_shop_purchased():
			%Outcome.text = "" if run.is_equipped(offer.id) else "장착 후 개조 가능"
	elif bundle > 0:
		var sources: Array = run.shop_bundle_sources(offer)
		%Buy.text = "구매 완료" if offer.sold else "묶음 구매"
		%Buy.disabled = offer.sold or not %Stock.visible or run.field_shop_purchased() or sources.is_empty() or int(run.s.credits) < int(offer.price)
		if not offer.sold and not run.field_shop_purchased():
			%Outcome.text = "일반탄 %d발 필요" % bundle if sources.is_empty() else "일반탄 %d발 교체" % bundle
	elif not offer.is_empty() and offer.type == "part" and %Stock.visible and not run.part_exchange_options(selected).is_empty():
		# 교체 구매 (2026-12-02): every slot is full — choose the mounted part it replaces, or store it.
		exchange_buy = not run.field_shop_purchased() and int(run.s.credits) >= int(offer.price)
		%Buy.text = "교체 구매"
		%Buy.disabled = not exchange_buy
		if not run.field_shop_purchased(): %Outcome.text = "장착 파츠 1개와 교체 · 뺀 파츠는 보관함"
	elif not offer.is_empty() and offer.type == "ammo" and not offer.sold and %Stock.visible and (offer.has("response_stock_version") or not run.can_acquire_ammo(str(offer.id))):
		exchange_buy = not %Replace.disabled
		%Buy.text = "교체 구매"
		%Buy.disabled = not exchange_buy
		if not run.field_shop_purchased(): %Outcome.text = %Outcome.text.replace("한 장 추가", "보유 탄 1발과 교체")
	%Buy.tooltip_text = "보유 탄 1발과 교체" if exchange_buy else str(%Outcome.text) if bundle > 0 else ""
	# Short screens: "30 → 18 Cr" squeezed the product name ("급탄 배…"). Show the price paid;
	# the checkout names the discount.
	var narrow: bool = %Stage.get_parent().custom_minimum_size.x < 250.0
	for i in range(run.s.offers.size()):
		var row := offer_button(i)
		var item: Dictionary = run.s.offers[i]
		if row == null or item.sold or not item.get("intro_discount", false): continue
		if narrow: row.get_node("Tag/Price").text = "%d Cr" % int(item.price)
	if not offer.is_empty() and offer.get("intro_discount", false) and not offer.sold:
		%Outcome.text += " · 첫 파츠 할인 30 → %d Cr" % int(offer.price) if narrow else ""

var exchange_buy := false

func replacement_ids(id: String) -> Array:
	var choices: Array = super.replacement_ids(id)
	if int(current_offer().get("response_stock_version",0))<2: return choices
	var state: Dictionary = run.model.s
	var family := Data.source_id(id)
	# Put safe same-family upgrades first; the player still chooses and confirms.
	# Never recommend exchanging a stronger/compacted/grown copy for a weaker one.
	var preferred: Array = choices.filter(func(owned):
		return Data.source_id(owned)==family and not Data.is_compressed(owned) \
			and Data.Growth.level(owned,Data.AMMO)<Data.Growth.level(id,Data.AMMO) \
			and Data.damage(owned,state)<=Data.damage(id,state) \
			and Data.penetration(owned,state)<=Data.penetration(id,state) \
			and Data.effect_value(owned,state)<=Data.effect_value(id,state))
	return preferred+choices.filter(func(owned):return not preferred.has(owned))

func purchase() -> void:
	if exchange_buy and current_offer().get("type", "") == "part": open_part_exchange()
	elif exchange_buy: open_replacement()
	else: super.purchase()

const STORE_ONLY := "__store__"

## The same replacement window as an ammo exchange, listing the mounted parts (and keeping the plain
## purchase as "보관함에 두기"). Confirm buys and mounts in one step (campaign.buy_part_and_replace).
func open_part_exchange() -> void:
	var offer := current_offer()
	var options: Array = run.part_exchange_options(selected)
	if offer.is_empty() or options.is_empty(): return
	outgoing = ""
	%Confirm.disabled = true
	for child in %Candidates.get_children():
		%Candidates.remove_child(child)
		child.queue_free()
	var state: Dictionary = run.model.s
	part_exchange_open = true
	_set_replace_title("장착 파츠와 교체")
	%Confirm.text = "이 파츠와 교체"
	%ReplaceSummary.text = "%s 구매 · %d Cr · 뺄 파츠를 고르세요 (뺀 파츠는 보관함으로)" % [str(Data.PARTS[offer.id].name), int(offer.price)]
	for id in options:
		var option := Button.new()
		option.name = "PartExchange_" + str(id)
		option.text = "%s 대신 장착  ·  %s" % [str(Data.PARTS[id].name), Data.part_grade_name(str(id), state)]
		# What the outgoing part does now, in the reward card's short form ("특수탄 뒤 +2").
		var value := str(Data.part_spec(str(id), state).get("value", "")).get_slice(" · ", 0).get_slice(" / ", 0).trim_prefix("현재 ")
		if not value.is_empty(): option.text += "  ·  " + value
		option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		option.tooltip_text = option.text
		option.alignment = HORIZONTAL_ALIGNMENT_LEFT
		option.custom_minimum_size.y = 44
		option.toggle_mode = true
		option.button_group = replacement_group
		option.pressed.connect(select_replacement.bind(str(id)))
		%Candidates.add_child(option)
	# 2026-12-02: with five mounted parts the plain purchase sat below the fold of the list.
	# It is a different action, so it is a key beside Confirm/Cancel and always visible.
	store_key().show()
	%ReplaceOverlay.show()
	%Cancel.grab_focus()

## "보관함에 두고 구매" in the window's key row; only the part exchange shows it.
func store_key() -> Button:
	var row: Node = %Confirm.get_parent()
	var key := row.get_node_or_null("PartStore") as Button
	if key == null:
		key = Button.new()
		key.name = "PartStore"
		key.text = "보관함에 두고 구매"
		key.custom_minimum_size = Vector2(0, 44)
		key.pressed.connect(func(): apply_purchase(""))
		row.add_child(key)
		row.move_child(key, %Confirm.get_index() + 1)
	return key

func purchase_replacement() -> void:
	if outgoing == STORE_ONLY: apply_purchase("")
	else: super.purchase_replacement()

var part_exchange_open := false

## The window's title is not a unique name in every console scene.
func _set_replace_title(text: String) -> void:
	var title := find_child("ReplaceTitle", true, false) as Label
	if title != null: title.text = text

func select_replacement(id: String) -> void:
	super.select_replacement(id)
	if part_exchange_open: %Confirm.text = "이 파츠와 교체"

## The window is shared with the ammo exchange; that one keeps its own words.
func open_replacement() -> void:
	part_exchange_open = false
	store_key().hide()
	_set_replace_title("보유 탄과 교체")
	%Confirm.text = "이 탄과 교체"
	super.open_replacement()

func _product_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if pressed and %Stock.visible and not current_offer().is_empty():
		accept_event()
		open_rules()

func show_details(offer: Dictionary, state: Dictionary, credits: int) -> void:
	super.show_details(offer, state, credits)
	var id := str(offer.id)
	var grade_style=preload("res://redesign/ui/part_grade_style.gd")
	if offer.type=="part" and Data.PARTS.has(id) and grade_style.printed_active():
		%Kind.text=Data.part_grade_name(id,state)+" · "+str(preload("res://redesign/part_slots.gd").name_of(id))
		%Kind.add_theme_color_override("font_color",grade_style.color(Data.part_grade(id,state)))
	else: %Kind.remove_theme_color_override("font_color")
	var intel := str(offer.get("intel", ""))
	var compact: bool = %Stage.get_parent().custom_minimum_size.x < 250.0
	%ItemName.add_theme_font_size_override("font_size", 24 if compact and not intel.is_empty() else 32)
	if not intel.is_empty(): %Kind.text += " · " + intel
	if offer.get("upgrade", false):
		%Kind.text = "파츠 개조"
		%Effect.text = str(offer.purpose)
		if not offer.sold:
			var price: int = int(offer.price)
			%Balance.text = "결제 후 %d Cr" % (credits - price) if credits >= price else "%d Cr 부족" % (price - credits)
			%Balance.add_theme_color_override("font_color", Color("dfd8ba") if credits >= price else Color("df9274"))
		return
	if offer.type == "ammo":
		var bundle: int = int(offer.get("replace_basics", 0))
		if bundle > 0:
			%ItemName.text = str(offer.title) if offer.has("rounds") else str(%ItemName.text) + " ×%d" % bundle
			%Effect.text = str(offer.purpose)
			# Carry limit (아트 마감 10, 2026-12-02): the limit counts the 일반탄 only (special rounds ride on
			# top), so the shop reads it as the map does, not "탄약 22/26" with the specials counted in.
			if offer.has("rounds"):
				var belt: bool = run.has_method("special_capacity") and run.special_capacity() > 0
				%Owned.text = ("일반탄 %d / %d · 특수탄 %d" if belt else "탄약 %d / %d") % ([run.model.carried(), run.model.deck_limit(), run.model.special_count()] if belt else [state.deck.size(), run.model.deck_limit()])
			return
		var connections := Tags.ammo_connections(state, id)
		var lines := ShopAmmoReadout.shop_ammo_lines(id, state)
		if not connections.is_empty(): lines.insert(mini(1, lines.size()), connections[-1])
		%Effect.text = "\n".join(lines)
		if int(offer.get("response_stock_version",0))>=2:
			var family := Data.source_id(id)
			var copies: Array = state.deck.filter(func(owned):return Data.source_id(owned)==family)
			var grown: int = copies.filter(func(owned):return Data.Growth.level(owned,Data.AMMO)>0).size()
			%Owned.text = "%s %d발 · 성장 %d발" % [Data.AMMO[family].name,copies.size(),grown]
	elif id in [Tags.SHARED_SINGLE, Tags.SHARED_FIRE]:
		var fit := PartChoice.fit(id, state)
		if not fit.is_empty(): %Effect.text += "\n" + fit
	elif Data.collectible_drives(state) and Data.DRIVE_PARTS.has(id):
		%Effect.text = Data.part_grade_name(id, state) + " · " + %Effect.text
	if offer.type == "part" and not offer.sold and not run.s.parts.has(id) and run.can_equip_reward(id):
		var after := state.duplicate(true)
		after.equipped_parts = run.equipped_parts()
		after.equipped_parts.append(id)
		var changes: PackedStringArray = host.city_ui._part_stat_changes(state, after)
		if not changes.is_empty():
			%Effect.text += "\n" + " · ".join(changes)

func show_record(open: bool) -> void:
	super.show_record(open)
	sync_core_keys()

func open_parts() -> void:
	if run == null or is_instance_valid(host.workspace_overlay): return
	if %Record.visible: show_record(false)
	var offer := current_offer()
	var preferred := str(offer.id) if offer.get("type", "") == "part" else ""
	_open_part_mount(preferred)

func _open_part_mount(preferred: String) -> void:
	var workspace: Control = host.city_ui.deck("parts", preferred, %PartsButton)
	workspace.mount.parts_changed.connect(refresh)

func perform_trade(command: String, value: Variant = "", extra: String = "") -> bool:
	var accepted: bool = host._campaign_action(command, value, extra, "", false)
	%SaveNotice.text = host.save_error
	%SaveNotice.visible = not host.save_error.is_empty()
	return accepted

func apply_purchase(replaced: String) -> void:
	var upgrade: bool = current_offer().get("upgrade", false)
	if perform_trade("buy", selected, replaced):
		close_replacement()
		%Feedback.text = "개조 완료" if upgrade else "교체 완료" if not replaced.is_empty() else "구매 완료"
		refresh()
		offer_button(selected).grab_focus()

func close_replacement() -> void:
	var was_open: bool = %ReplaceOverlay.visible
	super.close_replacement()
	if was_open:
		%Replace.grab_focus()

func guard_replacement_focus(control: Control) -> void:
	if %ReplaceOverlay.is_visible_in_tree() and not %ReplaceOverlay.is_ancestor_of(control):
		%Cancel.grab_focus()

func reroll() -> void:
	if perform_trade("reroll"):
		selected = 0
		host.city_ui.shop_selection = 0
		%Feedback.text = "진열 갱신"
		refresh()

func drive_tune_label() -> String:
	if run.drive_level() >= run.model.Engines.Growth.V2_LIMIT: return "구동 정비 · 최대"
	if Data.collectible_drives(run.model.s):
		var drive := Data.tunable_drive(run.model.s)
		return "%s Lv%d→%d · %dCr" % [str(Data.PARTS[drive].name).trim_suffix("핵"), run.drive_level(), mini(run.model.Engines.Growth.V2_LIMIT, run.drive_level() + 2), run.drive_tune_price()]
	return "구동 정비 Lv%d→%d · %dCr" % [run.drive_level(), mini(run.model.Engines.Growth.V2_LIMIT, run.drive_level() + 2), run.drive_tune_price()]

func tune_from_menu() -> void:
	host._close_workspace()
	charge()

func charge() -> void:
	if run.model.GrowthV2.enabled(run.model.s) and not Data.tunable_drive(run.model.s).is_empty():
		if perform_trade("drive_tune"):
			%Feedback.text = "구동 정비 완료"
			refresh()
		return
	if perform_trade("buy_compressor"):
		%Feedback.text = "압축 충전 완료"
		refresh()

func return_to_map() -> void:
	host._campaign_action("leave")

func open_rules() -> void:
	var offer := current_offer()
	if offer.is_empty():
		return
	var id := str(offer.id)
	if offer.get("upgrade", false):
		var details: VBoxContainer = host._workspace_card(str(Data.PARTS[id].name) + " 개조")
		host._label(details, str(offer.purpose), 18)
		return
	if offer.type == "part":
		if offer.has("intel") and not run.s.parts.has(id): open_part_comparison(offer)
		else: host.city_ui.part_details(id, true)
		return
	var column: VBoxContainer = host._workspace_card(str(offer.get("title", Data.AMMO[id].name)))
	if offer.has("intel"): host._label(column, str(offer.intel), 18)
	if offer.has("replace_basics") and not offer.sold:
		var outgoing: Array = run.shop_bundle_sources(offer)
		host._label(column, "교체할 탄  " + _round_names(outgoing) if not outgoing.is_empty() else "일반탄 %d발 필요" % int(offer.replace_basics), 18)
	if offer.has("rounds"):
		host._label(column, "받을 탄", 18)
		for round_id in offer.rounds:
			var lines := ShopAmmoReadout.shop_ammo_lines(str(round_id), run.model.s)
			lines[0] = "%s · %s" % [Data.AMMO[round_id].name, lines[0]]
			host._label(column, "\n".join(lines), 18)
		return
	host._label(column, "\n".join(ShopAmmoReadout.shop_ammo_lines(id, run.model.s)), 18)

func open_tools() -> void:
	var column: VBoxContainer = host._workspace_card("단말기 메뉴" if run.field_shop_active() else "상점 메뉴")
	if run.has_method("boss_supply_available") and run.boss_supply_available():
		host._button(column, "보스전 보급 예약", "shop_boss_supply", open_boss_supply)
		var owned: String = run.owned_response_part()
		if not owned.is_empty():
			host._button(column, "보유 · %s 장착" % Data.PARTS[owned].name, "shop_owned_response", _open_part_mount.bind(owned))
	# 정비 도구 shelf (docs/direction/field-tools.md, 2026-11-18): map shops only, apart from the offers.
	if run.has_method("tool_shelf") and not run.tool_shelf().is_empty():
		var shelf: Dictionary = run.tool_shelf()
		host._button(column, "정비 도구 · 구매 완료" if bool(shelf.sold) else "정비 도구 · %s %d Cr" % [FieldTools.name_of(str(shelf.id)), int(shelf.price)], "shop_tool_shelf", open_tool_shelf)
	host._button(column, "빌드", "city_shop_build", func():
		host._close_workspace()
		open_parts()
	)
	host._button(column, "보유 탄약", "shop_bag", func():
		host._close_workspace()
		host._ammo_bag()
	)
	if not run.field_shop_active():
		host._button(column, "상점 이야기", "shop_story", func():
			host._close_workspace()
			show_record(true)
		)
	# 구동 정비 is a key on wide screens; on short screens it lives here.
	if not run.field_shop_active() and run.model.GrowthV2.enabled(run.model.s) and not Data.tunable_drive(run.model.s).is_empty() and not %Charge.visible:
		host._button(column, drive_tune_label(), "shop_drive_tune", tune_from_menu, not run.can_tune_drive())
	host._button(column, "설정", "shop_settings", host._settings)
	host._button(column, "타이틀로 나가기", "shop_title", host._to_menu)

func open_tool_shelf() -> void:
	host._close_workspace()
	var shelf: Dictionary = run.tool_shelf()
	if shelf.is_empty(): return
	var id := str(shelf.id)
	var held: Array = run.s.get("tools", []).map(func(tool): return FieldTools.name_of(str(tool)))
	var column: VBoxContainer = host._workspace_card("정비 도구", "적 행동 없이 사용 · 1회용 · 보유 %d / %d칸" % [held.size(), FieldTools.SLOTS])
	column.name = "ToolShelf"
	host._label(column, "%s · %d Cr" % [FieldTools.name_of(id), int(shelf.price)], 24)
	host._label(column, FieldTools.text_of(id), 18)
	host._label(column, "가진 도구 · " + (", ".join(held) if not held.is_empty() else "없음"), 18)
	var block: String = run.tool_purchase_block()
	host._button(column, "구매 완료" if bool(shelf.sold) else "구매 · %d Cr" % int(shelf.price), "shop_buy_tool", func():
		host._close_workspace()
		host._campaign_action("buy_tool")
	, not block.is_empty())
	if not block.is_empty() and not bool(shelf.sold): host._label(column, block, 18)

func open_boss_supply() -> void:
	host._close_workspace()
	var title := "최종전 보급" if int(run.s.region) == 4 else "%d구역 관문 보급" % run.region_number()
	var column: VBoxContainer = host._workspace_card(title, "현재 덱 기준 · 보스전 한정")
	var reserved: String = run.boss_supply_reserved()
	var options: Array = run.boss_supply_options()
	if options.is_empty(): return
	var removed: Label = host._label(column, "교체할 탄  " + _round_names(options.front().removed), 18)
	removed.name = "BossSupplyOutgoing"
	for option in options:
		if not reserved.is_empty() and option.name != reserved: continue
		var rounds: Label = host._label(column, "받을 탄  " + _round_names(option.rounds), 18)
		rounds.name = "BossSupplyIncoming_" + option.id
		if not reserved.is_empty(): host._label(column, "%s 보급 예약 완료" % reserved, 18)
		else:
			host._button(column, "%s · %d Cr" % [option.name, option.price], "boss_supply_" + option.id,
				reserve_boss_supply.bind(option.id), not option.enabled)

func _round_names(rounds: Array) -> String:
	var items: PackedStringArray = []
	for id in rounds:
		var spec: Dictionary = Data.AMMO[id]
		var name := str(spec.name)
		if spec.get("profile", false) or Data.source_id(id) == "basic": name += "(위력 %d)" % int(spec.dmg)
		items.append(name)
	return "%s ×2" % items[0] if items.size() == 2 and items[0] == items[1] else " · ".join(items)

func open_part_comparison(offer: Dictionary) -> void:
	var id: String = offer.id
	var column: VBoxContainer = host._workspace_card(str(Data.PARTS[id].name), str(offer.intel))
	var current: Array = run.equipped_parts()
	var candidates: Array[String] = []
	if Data.valid_part_set(str(run.s.gun), current + [id], run.model.s): candidates.append("")
	for outgoing in current:
		var changed: Array = current.duplicate()
		changed[changed.find(outgoing)] = id
		if Data.valid_part_set(str(run.s.gun), changed, run.model.s): candidates.append(outgoing)
	if candidates.is_empty():
		host._label(column, "교체할 슬롯 없음", 18)
		return
	var selector := OptionButton.new()
	selector.name = "PreviewPartSlot"
	selector.custom_minimum_size.y = 44
	for candidate in candidates:
		selector.add_item("빈 슬롯에 장착" if candidate.is_empty() else "%s 교체" % Data.PARTS[candidate].name)
	column.add_child(selector)
	var before: Label = host._label(column, "", 18)
	before.name = "PreviewPartBefore"
	var after: Label = host._label(column, "", 18)
	after.name = "PreviewPartAfter"
	var changes: Label = host._label(column, "", 18)
	var update_preview := func(index: int):
		var outgoing: String = candidates[index]
		var proposed: Dictionary = run.model.s.duplicate()
		var next_parts: Array = current.duplicate()
		if outgoing.is_empty(): next_parts.append(id)
		else: next_parts[next_parts.find(outgoing)] = id
		proposed.equipped_parts = next_parts
		before.text = "현재  빈 슬롯" if outgoing.is_empty() else "현재  %s · %s" % [Data.PARTS[outgoing].name, PartChoice.effect(outgoing, run.model.s)]
		after.text = "장착 후  %s · %s" % [Data.PARTS[id].name, PartChoice.effect(id, proposed)]
		var deltas: PackedStringArray = host.city_ui._part_stat_changes(run.model.s, proposed)
		changes.text = " · ".join(deltas)
		changes.visible = not deltas.is_empty()
	selector.item_selected.connect(update_preview)
	update_preview.call(0)
	var index: int = run.s.offers.find(offer)
	if index>=0 and not offer.sold:
		host._button(column,"구매 후 장착 · %d Cr" % int(offer.price),"BuyResponsePart",func():
			if index>=run.s.offers.size() or run.s.offers[index].id!=id or run.s.offers[index].price!=offer.price: return
			if not perform_trade("buy",index,candidates[selector.selected]): return
			host._close_workspace()
			%Feedback.text = str(run.s.message)
			refresh()
		, int(run.s.credits)<int(offer.price) or run.field_shop_purchased())

func reserve_boss_supply(id: String) -> void:
	if not perform_trade("boss_supply", id): return
	host._close_workspace()
	%Feedback.text = str(run.s.message)
	refresh()

func _input(event: InputEvent) -> void:
	if host == null or not is_visible_in_tree() or is_instance_valid(host.workspace_overlay) or not event.is_action_pressed("ui_cancel"):
		return
	if %ReplaceOverlay.visible:
		close_replacement()
	elif %Record.visible:
		show_record(false)
	else:
		return
	get_viewport().set_input_as_handled()

func _unhandled_key_input(_event: InputEvent) -> void:
	pass
