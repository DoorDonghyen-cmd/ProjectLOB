extends Control
## 정비 공방 for current runs (2026-11-24, Steam first; user: "공방도 pc 버전에 따라 전면 개편").
## Shown when 파츠 등급 v3 and 탄환 성장 are on; older saves keep workbench/screen.gd.
##
## Left: what can be worked on (탄환 강화 / 파츠 개조 cards with growth, ★ and price). Centre: the
## bench with the chosen piece large under the lamp. Right of it: before → after, the cost and one
## confirm. No modal: choosing is free, confirming spends. The visit's three works show as slots.
## On confirm the bench press strikes, sparks fly and the new value lights (skipped under '즉시').
## Commands and rules are the campaign's (grow_ammo / part_tune / skip / leave), unchanged.
const Ammo = preload("res://redesign/content.gd")
const Upgrade = preload("res://redesign/ammo_upgrade.gd")
const Readability = preload("res://redesign/readability.gd")
const Comparison = preload("res://redesign/ammo_comparison.gd")
const AmmoArt = preload("res://redesign/ammo_art.gd")
const PartIcon = preload("res://redesign/part_icon_art.gd")
const PartCard = preload("res://redesign/part_card_view.gd")
const GradeStyle = preload("res://redesign/ui/part_grade_style.gd")
const Roles = preload("res://redesign/ui/button_roles.gd")
const RoundIcon = preload("res://redesign/workbench/round.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
const ROOM = preload("res://assets/art/service_background_grouped_20261025/workshop.png")
const CampaignRules = preload("res://redesign/campaign.gd")
const Readable = preload("res://redesign/ui_readability.gd")
const GOLD := Color("e9c27f")
const IVORY := Color("ebe2d1")
const MUTED := Color("a59c8b")
const ALERT := Color("f2a38d")
const GOOD := Color("b9d98a")
const STRIKE_SECONDS := 0.9

var host
var presenter
var campaign
var tab := "ammo"
var selected_ammo := ""
var selected_part := ""
var committing := false
var strike_started := -1
var strike_id := ""
var strike_kind := ""

var header_slots: Control
var credits_label: Label
var exit_button: Button
var tab_ammo: Button
var tab_parts: Button
var grid: GridContainer
var bench: Control
var piece_name: Label
var piece_kind: Label
var rows: GridContainer
var detail: Label
var result_line: Label
var reason: Label
var cost_breakdown: Label
var confirm: Button
var menu_layer: PanelContainer
var pieces_panel: PanelContainer
var inspector_panel: PanelContainer
var struck := false

func configure(screen, owner) -> void:
	host = screen
	presenter = owner
	campaign = host.campaign
	var memory: Dictionary = presenter.workbench_memory
	if memory.get("owner") == campaign and memory.get("node") == campaign.s.node:
		tab = str(memory.get("tab", "ammo"))
		selected_ammo = str(memory.get("ammo", ""))
		selected_part = str(memory.get("part", ""))
		# A work confirmed a moment ago plays on the rebuilt screen.
		if Time.get_ticks_msec() - int(memory.get("strike_at", -100000)) < 1500:
			strike_id = str(memory.get("strike_id", ""))
			strike_kind = str(memory.get("strike_kind", ""))
	if not campaign.model.s.deck.has(selected_ammo): selected_ammo = ""
	if not campaign.equipped_parts().has(selected_part): selected_part = ""

func _ready() -> void:
	name = "WorkbenchScreen"
	theme = preload("res://redesign/workbench/theme.tres")
	custom_minimum_size.y = host.ReadableUI.available(host).size.y
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	build()
	if selected_ammo.is_empty():
		var growable: Array = campaign.growable_ammo_ids()
		selected_ammo = str(growable[0]) if not growable.is_empty() else (str(campaign.model.s.deck[0]) if not campaign.model.s.deck.is_empty() else "")
	if selected_part.is_empty():
		var parts: Array = campaign.workshop_part_options()
		selected_part = str(parts[0]) if not parts.is_empty() else (str(campaign.equipped_parts()[0]) if not campaign.equipped_parts().is_empty() else "")
	open_tab(tab)
	if not strike_id.is_empty() and not instant():
		strike_started = Time.get_ticks_msec()
		set_process(true)
	else: set_process(false)
	_focus_confirm.call_deferred()

func _focus_confirm() -> void:
	if is_inside_tree() and confirm.is_visible_in_tree(): confirm.grab_focus()

func instant() -> bool:
	return str(host.preferences.data.get("motion", "normal")) == "instant"

# ------------------------------------------------------------------ layout

func build() -> void:
	var margin := MarginContainer.new()
	margin.name = "Safe"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	var title := Label.new()
	title.name = "Title"
	title.text = "정비 공방"
	title.theme_type_variation = &"SectionTitle"
	header.add_child(title)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(space)
	header_slots = Control.new()
	header_slots.name = "WorkSlots"
	header_slots.custom_minimum_size = Vector2(228, 40)
	header_slots.draw.connect(draw_slots)
	header.add_child(header_slots)
	credits_label = Label.new()
	credits_label.name = "Budget"
	credits_label.custom_minimum_size.x = 120
	credits_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(credits_label)
	exit_button = Button.new()
	exit_button.name = "Exit"
	exit_button.custom_minimum_size = Vector2(0, 44)
	exit_button.pressed.connect(leave)
	header.add_child(exit_button)
	var menu := Button.new()
	menu.name = "Menu"
	menu.text = "메뉴"
	menu.custom_minimum_size = Vector2(72, 44)
	menu.pressed.connect(func(): menu_layer.visible = not menu_layer.visible)
	header.add_child(menu)

	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	column.add_child(body)

	# Left: the pieces.
	var left := PanelContainer.new()
	pieces_panel = left
	left.name = "Pieces"
	left.theme_type_variation = &"Inspector"
	left.custom_minimum_size.x = 344
	left.size_flags_stretch_ratio = 0.8
	body.add_child(left)
	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 8)
	left.add_child(left_column)
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 6)
	left_column.add_child(tabs)
	var group := ButtonGroup.new()
	tab_ammo = _tab(tabs, "TabAmmo", "탄환 강화", group)
	tab_ammo.pressed.connect(open_tab.bind("ammo"))
	tab_parts = _tab(tabs, "TabParts", "파츠 개조", group)
	tab_parts.pressed.connect(open_tab.bind("parts"))
	var scroll := ScrollContainer.new()
	scroll.name = "PieceScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_column.add_child(scroll)
	grid = GridContainer.new()
	grid.name = "Grid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)

	# Centre: the bench.
	bench = Control.new()
	bench.name = "Bench"
	bench.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bench.size_flags_stretch_ratio = 1.0
	bench.clip_contents = true
	bench.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bench.draw.connect(draw_bench)
	body.add_child(bench)

	# Right: before → after and the one action.
	var right := PanelContainer.new()
	inspector_panel = right
	right.name = "Inspector"
	right.theme_type_variation = &"Inspector"
	right.custom_minimum_size.x = 316
	body.add_child(right)
	var right_column := VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 8)
	right.add_child(right_column)
	piece_kind = Label.new()
	piece_kind.name = "Kind"
	piece_kind.theme_type_variation = &"Caption"
	piece_kind.add_theme_color_override("font_color", GOLD)
	right_column.add_child(piece_kind)
	piece_name = Label.new()
	piece_name.name = "Name"
	piece_name.add_theme_font_size_override("font_size", 32)
	piece_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_column.add_child(piece_name)
	rows = GridContainer.new()
	rows.name = "Stats"
	rows.columns = 4
	rows.add_theme_constant_override("h_separation", 10)
	rows.add_theme_constant_override("v_separation", 4)
	right_column.add_child(rows)
	detail = Label.new()
	detail.name = "Detail"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_color_override("font_color", MUTED)
	right_column.add_child(detail)
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_column.add_child(filler)
	result_line = Label.new()
	result_line.name = "Result"
	result_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_line.add_theme_color_override("font_color", GOOD)
	right_column.add_child(result_line)
	reason = Label.new()
	reason.name = "Condition"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.add_theme_color_override("font_color", ALERT)
	right_column.add_child(reason)
	cost_breakdown = Label.new()
	cost_breakdown.name = "CostBreakdown"
	cost_breakdown.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cost_breakdown.add_theme_color_override("font_color", MUTED)
	right_column.add_child(cost_breakdown)
	confirm = Button.new()
	confirm.name = "Apply"
	confirm.custom_minimum_size = Vector2(192, 44)
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_END
	confirm.pressed.connect(apply)
	right_column.add_child(confirm)

	menu_layer = PanelContainer.new()
	menu_layer.name = "UtilityMenu"
	menu_layer.theme_type_variation = &"Inspector"
	menu_layer.visible = false
	menu_layer.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	menu_layer.position = Vector2(-260, 64)
	menu_layer.custom_minimum_size = Vector2(240, 0)
	add_child(menu_layer)
	var menu_column := VBoxContainer.new()
	menu_column.add_theme_constant_override("separation", 6)
	menu_layer.add_child(menu_column)
	for entry in [["Build", "빌드", presenter.deck], ["Archive", "기록", presenter.archive], ["Settings", "설정", host._settings], ["ReturnTitle", "타이틀로", host._to_menu], ["CloseMenu", "닫기", Callable()]]:
		var item := Button.new()
		item.name = str(entry[0])
		item.text = str(entry[1])
		item.custom_minimum_size = Vector2(0, 44)
		var callback: Callable = entry[2]
		item.pressed.connect(func():
			menu_layer.hide()
			if callback.is_valid(): callback.call())
		menu_column.add_child(item)
	resized.connect(fit)
	fit.call_deferred()

func _tab(parent: Control, id: String, text: String, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.name = id
	button.text = text
	button.toggle_mode = true
	button.button_group = group
	button.theme_type_variation = &"ModeTab"
	button.custom_minimum_size = Vector2(0, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button

## Narrow screens (phones at ×1, 844 wide) drop the bench to a strip above the inspector.
func fit() -> void:
	# 1080p at ×2 is 960 wide: the bench stays; phones at ×1 under 900 drop it.
	var narrow := size.x < 900.0
	bench.visible = not narrow
	pieces_panel.custom_minimum_size.x = 300.0 if narrow else 344.0
	inspector_panel.custom_minimum_size.x = 300.0 if narrow else 316.0
	inspector_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	queue_redraw()

func _draw() -> void:
	# The room behind everything, dim, with the lamp side warm.
	preload("res://redesign/world_art.gd").cover(self, ROOM, Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.03, 0.024, 0.72))

# ------------------------------------------------------------------ pieces

func open_tab(id: String) -> void:
	tab = "parts" if id == "parts" else "ammo"
	tab_ammo.set_pressed_no_signal(tab == "ammo")
	tab_parts.set_pressed_no_signal(tab == "parts")
	rebuild_grid()
	refresh()

func rebuild_grid() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	# Part cards need the width for their name and effect: one per row.
	grid.columns = 2 if tab == "ammo" else 1
	if tab == "ammo":
		var counts: Dictionary = {}
		var order: Array = []
		for id in campaign.model.s.deck:
			if not counts.has(id): order.append(id)
			counts[id] = int(counts.get(id, 0)) + 1
		# Rounds that can grow first, the rest after (still inspectable).
		var growable: Array = campaign.growable_ammo_ids()
		order.sort_custom(func(a, b): return int(growable.has(a)) > int(growable.has(b)))
		for id in order: grid.add_child(_ammo_card(str(id), int(counts[id]), growable.has(id)))
	else:
		var options: Array = campaign.workshop_part_options()
		for id in campaign.equipped_parts():
			if Ammo.PartsV3.has_star(str(id)): grid.add_child(_part_card(str(id), options.has(id)))

func _ammo_card(id: String, count: int, growable: bool) -> Button:
	var card := Button.new()
	card.name = "Owned_" + id
	card.toggle_mode = true
	card.custom_minimum_size = Vector2(150, 136)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.tooltip_text = "%s\n%s" % [Ammo.AMMO[id].name, Readability.description(id, campaign.model.s)]
	card.pressed.connect(func():
		selected_ammo = id
		refresh())
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 8; box.offset_right = -8; box.offset_top = 6; box.offset_bottom = -6
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)
	var icon := RoundIcon.new()
	icon.item_id = id
	# Room for the 14×28 round art at ×2.
	icon.custom_minimum_size = Vector2(30, 58)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	box.add_child(_card_label("%s ×%d" % [Ammo.AMMO[id].name, count], IVORY))
	box.add_child(_card_label(str(Comparison.power(id, campaign.model.s)), MUTED, true))
	var level := Ammo.Growth.level(id, Ammo.AMMO)
	var limit := Ammo.Growth.limit(id, Ammo.AMMO)
	var state := "성장 %d/%d" % [level, limit]
	if limit <= 0: state = "성장 없음"
	if growable and campaign.workshop_open(): state += " · %d Cr" % campaign.ammo_growth_price(id)
	box.add_child(_card_label(state, GOLD if growable else MUTED, true))
	card.set_meta("piece", id)
	return card

func _part_card(id: String, open: bool) -> Button:
	var card := Button.new()
	card.name = "Part_" + id
	card.toggle_mode = true
	card.custom_minimum_size = Vector2(0, 112)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(func():
		selected_part = id
		refresh())
	var face := PartCard.new()
	card.add_child(face)
	face.setup(id, campaign.model.s, true, true)
	# The card face fills its button on ready; leave the bottom line for the ★ and price.
	face.ready.connect(func(): face.offset_bottom = -26, CONNECT_ONE_SHOT)
	var stars := Ammo.PartsV3.stars(campaign.model.s, id)
	var limit := Ammo.PartsV3.star_limit(campaign.model.s, id)
	var label := _card_label("★".repeat(stars) + "☆".repeat(maxi(0, limit - stars)) + (" · %d Cr" % campaign.workshop_part_price(id) if open else ""), GOLD if open else MUTED, true)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_top = -24; label.offset_bottom = -4
	card.add_child(label)
	card.set_meta("piece", id)
	return card

func _card_label(text: String, color: Color, caption: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	if caption: label.theme_type_variation = &"Caption"
	return label

# ------------------------------------------------------------------ state

func done() -> bool:
	return not campaign.workshop_open()

func selected() -> String:
	return selected_part if tab == "parts" else selected_ammo

## {valid, reason, price, rows: [[label, before, after]], detail, target}
func proposal() -> Dictionary:
	var id := selected()
	var result := {"valid": false, "reason": "", "price": 0, "rows": [], "detail": "", "target": ""}
	if id.is_empty():
		result.reason = "개조할 파츠 없음" if tab == "parts" else "강화할 탄환 선택"
		return result
	if tab == "ammo":
		var inspected: Dictionary = Upgrade.inspect(campaign, id)
		result.price = campaign.ammo_growth_price(id)
		result.target = str(inspected.get("target", ""))
		result.valid = bool(inspected.valid)
		result.reason = str(inspected.reason)
		var n: int = campaign.model.s.deck.size()
		if result.valid:
			result.rows = Upgrade.comparison(id, result.target, campaign.model.s, n, n)
			# 손패 빌드 v2: the first growth extends the round — loaded, it takes two slots.
			var Hand = preload("res://redesign/special_hand.gd")
			var line: String = Hand.neighbor_line(result.target, campaign.model.s)
			if Hand.v2(campaign.model.s) and not line.is_empty() and Hand.neighbor_line(id, campaign.model.s).is_empty():
				result.rows.append(["장착", "1칸", "%d칸 확장" % Hand.footprint(campaign.model.s, result.target)])
				result.rows.append(["확장", "없음", line])
			# 탄환 v3 증폭: grown, it carries onto the next two attacks.
			if Hand.v3(campaign.model.s) and str(Ammo.AMMO[id].effect) == "boost" and Ammo.Growth.level(id, Ammo.AMMO) == 0:
				result.rows.append(["실리는 공격탄", "다음 1발", "다음 2발"])
			result.detail = Readability.description(result.target, campaign.model.s, false)
		else:
			var stat: Dictionary = Ammo.growth_stat(id, campaign.model.s)
			result.rows = [[stat.label, str(stat.value), ""], ["성장", "%d/%d" % [Ammo.Growth.level(id, Ammo.AMMO), Ammo.Growth.limit(id, Ammo.AMMO)], ""]]
			result.detail = Readability.description(id, campaign.model.s, false)
	else:
		result.price = campaign.workshop_part_price(id)
		var stars := Ammo.PartsV3.stars(campaign.model.s, id)
		var limit := Ammo.PartsV3.star_limit(campaign.model.s, id)
		result.valid = campaign.workshop_part_options().has(id)
		var line := Ammo.PartsV3.star_text(campaign.model.s, id) if stars < limit else ""
		result.rows = [["등급", Ammo.part_grade_name(id, campaign.model.s), ""], ["★", "%d/%d" % [stars, limit], "%d/%d" % [stars + 1, limit] if stars < limit else ""]]
		if not line.is_empty(): result.rows.append(["개조", line.get_slice(" · ", 1).get_slice(" → ", 0), line.get_slice(" → ", 1)])
		result.detail = str(Ammo.part_spec(id, campaign.model.s).get("text", ""))
		if stars >= limit: result.reason = "최대 개조"
		elif campaign.workshop_part_used(): result.reason = "파츠 개조 1회 완료 · 탄환 강화 가능"
		elif not result.valid: result.reason = "개조 불가"
	if done(): result.reason = "작업 완료"
	if result.valid and int(campaign.s.credits) < int(result.price): result.reason = "크레딧 부족 · %d Cr 필요" % int(result.price)
	return result

func refresh() -> void:
	# Keep a pending strike: the action rebuilds this screen and the new one plays it.
	var memory: Dictionary = {"owner": campaign, "node": campaign.s.node, "tab": tab, "ammo": selected_ammo, "part": selected_part}
	for key in ["strike_at", "strike_id", "strike_kind"]:
		if presenter.workbench_memory.has(key): memory[key] = presenter.workbench_memory[key]
	presenter.workbench_memory = memory
	var finished := done()
	credits_label.text = "보유 %d Cr" % int(campaign.s.credits)
	exit_button.text = "나가기" if campaign.s.resolved else "나가기"
	tab_ammo.disabled = finished
	tab_parts.disabled = finished
	for card in grid.get_children():
		(card as Button).set_pressed_no_signal(str(card.get_meta("piece", "")) == selected())
	var id := selected()
	var plan := proposal()
	piece_kind.text = ("파츠 개조" if tab == "parts" else "탄환 강화 · 1발") + (" · " + Ammo.part_grade_name(id, campaign.model.s) if tab == "parts" and not id.is_empty() else "")
	piece_name.text = str(Ammo.PARTS.get(id, {}).get("name", "")) if tab == "parts" else str(Ammo.AMMO.get(id, {}).get("name", ""))
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	for row in plan.rows:
		var changed: bool = not str(row[2]).is_empty() and str(row[1]) != str(row[2])
		_stat(str(row[0]), MUTED)
		_stat(str(row[1]), IVORY, 24 if changed else 16)
		_stat("→" if changed else "", GOLD)
		_stat(str(row[2]) if changed else "", GOLD, 24)
	# Plain text: the screen font check counts word joiners (keep_words) as missing glyphs.
	detail.text = str(plan.detail)
	var message := str(campaign.s.message)
	result_line.text = ("완료 · " + message) if campaign.s.resolved and not message.is_empty() else ""
	result_line.visible = not result_line.text.is_empty()
	reason.text = str(plan.reason)
	if not host.save_error.is_empty(): reason.text = host.save_error
	reason.visible = not reason.text.is_empty()
	cost_breakdown.visible = not finished and bool(plan.valid) and int(plan.price) > 0
	var work_fee: int = campaign.workshop_work_price()
	var item_fee: int = maxi(0, int(plan.price) - work_fee)
	cost_breakdown.text = "%s %d Cr · 작업비 %s" % ["개조" if tab == "parts" else "강화", item_fee, "무료" if work_fee == 0 else "%d Cr" % work_fee]
	var affordable: bool = int(campaign.s.credits) >= int(plan.price)
	if finished:
		confirm.text = "지도로 나가기"
		confirm.disabled = false
		Roles.flow(confirm)
	else:
		confirm.text = ("★ 개조" if tab == "parts" else "강화") + (" · %d Cr" % int(plan.price) if int(plan.price) > 0 else " · 무료")
		confirm.disabled = not (plan.valid and affordable)
		Roles.use(confirm)
	header_slots.queue_redraw()
	bench.queue_redraw()

func _stat(text: String, color: Color, font_size: int = 16) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# The row name takes the spare width; the numbers sit together on the right.
	if rows.get_child_count() % 4 == 0: label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_child(label)

# ------------------------------------------------------------------ actions

func apply() -> void:
	if committing or host.busy: return
	if done():
		leave()
		return
	var plan := proposal()
	if not plan.valid or int(campaign.s.credits) < int(plan.price): return
	var id := selected()
	# The grown round carries a new id: it is the one chosen and struck on the rebuilt screen.
	var result_id := str(plan.target) if tab == "ammo" and not str(plan.target).is_empty() else id
	var previous: Dictionary = presenter.workbench_memory.duplicate()
	presenter.workbench_memory["strike_at"] = Time.get_ticks_msec()
	presenter.workbench_memory["strike_id"] = result_id
	presenter.workbench_memory["strike_kind"] = tab
	if tab == "ammo": presenter.workbench_memory["ammo"] = result_id
	committing = true
	var accepted: bool = host._campaign_action("resolve", "part_tune" if tab == "parts" else "grow_ammo", id)
	committing = false
	if not accepted:
		presenter.workbench_memory = previous
		if is_inside_tree(): refresh()
		return
	if is_inside_tree():
		configure(host, presenter)
		rebuild_grid()
		refresh()
		strike_started = Time.get_ticks_msec()
		struck = false
		set_process(not instant())

func leave() -> void:
	if committing or host.busy: return
	committing = true
	if not campaign.s.resolved: host._campaign_action("resolve", "skip")
	host._campaign_action("leave")
	committing = false

func _unhandled_input(event: InputEvent) -> void:
	if menu_layer.visible and event.is_action_pressed("ui_cancel"):
		menu_layer.hide()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	bench.queue_redraw()
	if not struck and strike_elapsed() >= 0.12:
		struck = true
		host.feedback.play("equip_rare")
	if strike_elapsed() > STRIKE_SECONDS:
		strike_started = -1
		set_process(false)

func strike_elapsed() -> float:
	return INF if strike_started < 0 else (Time.get_ticks_msec() - strike_started) / 1000.0

# ------------------------------------------------------------------ drawing

## The visit's three works: filled when used, the next one outlined in gold with its price.
func draw_slots() -> void:
	var works: int = campaign.workshop_works()
	var font_size := 16
	for i in range(CampaignRules.WORKSHOP_WORKS):
		var rect := Rect2(Vector2(i * 76.0, 0.0), Vector2(70.0, 40.0))
		var used := i < works
		var next: bool = i == works and campaign.workshop_open()
		header_slots.draw_rect(rect, Color(0.16, 0.13, 0.09, 0.95) if used else Color(0.06, 0.05, 0.04, 0.9))
		header_slots.draw_rect(rect, GOLD if next else (Color(0.55, 0.47, 0.33) if used else Color(0.3, 0.27, 0.22)), false, 2.0)
		var fee: int = campaign.workshop_charge() if i == 0 else campaign.charge(int(CampaignRules.EXTRA_WORK_PRICES[i - 1]))
		var price: String = "무료" if fee == 0 else "%d Cr" % fee
		var text := "완료" if used else price
		header_slots.draw_string(FONT, rect.position + Vector2(0, 16), "작업비", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, MUTED)
		header_slots.draw_string(FONT, rect.position + Vector2(0, 34), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, GOLD if next else (IVORY if used else MUTED))

func draw_bench() -> void:
	var area := Rect2(Vector2.ZERO, bench.size)
	if area.size.x <= 0: return
	# Bench top and the lamp cone.
	var top := roundf(area.size.y * 0.68)
	var cx := roundf(area.size.x * 0.5)
	bench.draw_colored_polygon(PackedVector2Array([Vector2(cx - 26, 0), Vector2(cx + 26, 0), Vector2(cx + 200, top), Vector2(cx - 200, top)]), Color(1.0, 0.72, 0.36, 0.09))
	bench.draw_rect(Rect2(cx - 34, 0, 68, 12), Color("3a3127"))
	bench.draw_rect(Rect2(cx - 22, 12, 44, 6), Color(1.0, 0.82, 0.48, 0.9))
	bench.draw_rect(Rect2(16, top, area.size.x - 32, 14), Color("5a4630"))
	bench.draw_rect(Rect2(16, top + 14, area.size.x - 32, 6), Color("2c2219"))
	var id := selected()
	if id.is_empty(): return
	var t := strike_elapsed()
	var striking := t < STRIKE_SECONDS and strike_id == id
	# The piece, large: integer steps so its pixels stay square.
	var piece := Vector2(112, 144) if tab == "ammo" else Vector2(144, 144)
	var squash := 1.0
	if striking and t > 0.12 and t < 0.3: squash = 0.82 + 0.18 * (t - 0.12) / 0.18
	var drawn := Vector2(piece.x * (2.0 - squash), piece.y * squash).round()
	var rect := Rect2(Vector2(cx - drawn.x * 0.5, top - drawn.y), drawn)
	bench.draw_rect(Rect2(rect.position.x - 6, top - 4, rect.size.x + 12, 4), Color(0, 0, 0, 0.35))
	if tab == "ammo": AmmoArt.draw(bench, id, rect)
	else:
		bench.draw_rect(rect.grow(6), Color(0.08, 0.07, 0.06, 0.85))
		GradeStyle.draw_frame(bench, rect.grow(6), Ammo.part_grade(id, campaign.model.s))
		PartIcon.draw(bench, id, rect.get_center(), PartCard.COLORS.get(id, Color("c9b47a")), 4.0, false)
	if not striking: return
	# The press comes down, hits at 0.12 s, lifts; a flash and sparks on the hit.
	var drop := clampf(t / 0.12, 0.0, 1.0) if t < 0.3 else clampf(1.0 - (t - 0.3) / 0.25, 0.0, 1.0)
	var head_y := lerpf(-40.0, rect.position.y - 26.0, drop)
	bench.draw_rect(Rect2(cx - 6, 0, 12, head_y), Color("4a4036"))
	bench.draw_rect(Rect2(cx - 48, head_y, 96, 26), Color("6b5a44"))
	bench.draw_rect(Rect2(cx - 48, head_y + 22, 96, 4), Color("2c2219"))
	if t >= 0.12:
		var k := clampf((t - 0.12) / 0.5, 0.0, 1.0)
		bench.draw_rect(rect.grow(8.0 + 30.0 * k), Color(1.0, 0.9, 0.62, 0.55 * (1.0 - k)), false, 4.0)
		bench.draw_rect(rect, Color(1.0, 0.95, 0.8, 0.6 * (1.0 - clampf((t - 0.12) / 0.2, 0.0, 1.0))))
		for n in range(12):
			var angle := TAU * float(n) / 12.0 + 0.3
			var reach := 30.0 + 120.0 * k
			var at := rect.get_center() + Vector2(cos(angle), sin(angle) * 0.6) * reach + Vector2(0, 60.0 * k * k)
			var side := 6.0 if k < 0.4 else 4.0
			bench.draw_rect(Rect2((at - Vector2(side, side) * 0.5).round(), Vector2(side, side)), Color("f4ead0").lerp(Color("edc47a"), k) * Color(1, 1, 1, 1.0 - k))
