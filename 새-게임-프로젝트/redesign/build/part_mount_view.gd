extends "res://redesign/samples/shop_terminal_review/part_mount.gd"
## The shared live workbench for the map and shop.

const StorageRow = preload("res://redesign/build/part_storage_row.tscn")
const Engines = preload("res://redesign/damage_engines.gd")
const READING_NOTE := "교전 중 · 열람만 가능"

var workshop

func _ready() -> void:
	super._ready()
	%PartRules.pressed.connect(_show_rules)
	%PartDismantle.pressed.connect(_trade_part)
	resized.connect(fit)

func _show_rules() -> void:
	if not selected_id.is_empty(): workshop.show_rules(selected_id)

func _trade_part() -> void:
	workshop.trade_part(selected_id)

func storage_button(id: String) -> Button:
	var row: Button = StorageRow.instantiate()
	row.get_node("Inset/Line/Glyph").item_id = id
	var title := part_name(id)
	var state: Dictionary = campaign.model.s
	if Data.PartsV3.enabled(state):
		# 파츠 등급 v3 (2026-11-19): grade name, ★, grade color and frame (ui/part_grade_style.gd).
		var grade := Data.part_grade(id, state)
		var stars := Data.PartsV3.stars(state, id)
		if not GradeStyle.printed_active(): title += " · " + Data.part_grade_name(id,state)
		title += " ★%d" % stars if stars>0 else ""
		if grade > 0 and not GradeStyle.printed_active(): row.get_node("Inset/Line/PartName").add_theme_color_override("font_color", GradeStyle.color(grade).lightened(0.2))
		GradeStyle.attach(row, grade)
	elif Data.collectible_drives(state) and Data.DRIVE_PARTS.has(id):
		title += " · 희귀"
	elif Data.is_core_part(id, state):
		title += " · 코어"
	row.get_node("Inset/Line/PartName").text = title
	var engine := Engines.value(campaign.model.s, id)
	row.get_node("Inset/Line/Value").text = engine if not engine.is_empty() else str(Data.part_spec(id, campaign.model.s).get("value", ""))
	row.tooltip_text = title
	return row

func display_slot(slot: Button, id: String) -> void:
	var detail := ""
	if not id.is_empty():
		var engine := Engines.value(campaign.model.s, id)
		detail = engine if not engine.is_empty() else str(Data.part_spec(id, campaign.model.s).get("value", ""))
		if Data.PartsV3.enabled(campaign.model.s) and Data.PartsV3.has_star(id):
			var stars := Data.PartsV3.stars(campaign.model.s, id)
			var limit := Data.PartsV3.star_limit(campaign.model.s, id)
			# Historical opening-build variants also carry their ★ in the public name.
			stars = maxi(stars, int(part_name(id).get_slice(" ★", 1)))
			detail = "★".repeat(stars) + "☆".repeat(maxi(0, limit - stars))
	var title := "빈 슬롯" if id.is_empty() else part_name(id).get_slice(" ★", 0)
	slot.display(id, title, detail)
	# The rack keeps the full name and ★; the selected inspector carries the full effect.
	slot.tooltip_text = "빈 슬롯" if id.is_empty() else "%s\n%s" % [part_name(id), str(Data.part_spec(id, campaign.model.s).get("text", ""))]
	GradeStyle.attach(slot, Data.part_grade(id, campaign.model.s) if not id.is_empty() and Data.PartsV3.enabled(campaign.model.s) else -1)

const GradeStyle = preload("res://redesign/ui/part_grade_style.gd")

func installation_source() -> Control:
	return %SelectedGlyph if %SelectedGlyph.is_visible_in_tree() else %PartName

func refresh() -> void:
	super.refresh()
	var model = campaign.model
	var equipped := campaign.equipped_parts()
	var has_part := not selected_id.is_empty()
	var replacing := not outgoing.is_empty()
	var active := equipped.has(selected_id)
	%GunName.text = Data.GUNS[campaign.s.gun].name
	%GunStats.text = "탄창 %d칸 · 탄창 교체 적 %d행동" % [model.capacity(), model.reload_cost()]
	if %WeaponArt.gun_id != str(campaign.s.gun): %WeaponArt.gun_id = str(campaign.s.gun)
	%MountCount.text = "%d / %d" % [equipped.size(), Campaign.MAX_EQUIPPED_PARTS]
	%StorageCount.text = "보유 파츠 · %d개" % stored_buttons.size()
	%PreviewHeading.text = %PartStatus.text if active else "파츠 정보" if not has_part else "교체 미리보기" if replacing else "장착 미리보기"
	%Before.visible = replacing
	%SwapArrow.visible = replacing
	%After.visible = has_part
	if replacing:
		%PreviousGlyph.item_id = outgoing
		%PreviousName.text = part_name(outgoing)
		# The side-by-side parts already name the swap target.
		%Instruction.hide()
	%PartStatus.hide()
	%PartRules.visible = has_part
	var for_sale := has_part and campaign.can_sell_part(selected_id)
	%PartDismantle.visible = for_sale or (has_part and campaign.can_dismantle(selected_id))
	%PartDismantle.text = "판매 +%d Cr" % Campaign.PART_SALE_PRICE if for_sale else "분해 · +10Cr"
	if not campaign.can_manage_parts():
		%Apply.disabled = true
		%Instruction.text = READING_NOTE
		%Instruction.show()
	fit()
	workshop.ui._workspace_focus_chain.call_deferred()

## 빌드 요약 (2026-11-25, Steam quality): the left of the gun mat reads what this build is — the gun's
## numbers beside what the parts changed, then each equipped part's effect in one line. The gun art
## keeps the right side. Under 600 wide the mat stays the gun alone.
func refresh_build_sheet() -> void:
	var mat := find_child("Mat", true, false) as Control
	if mat == null: return
	var sheet := mat.get_node_or_null("BuildSheet") as ScrollContainer
	if sheet == null:
		sheet = ScrollContainer.new()
		sheet.name = "BuildSheet"
		sheet.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sheet.mouse_filter = Control.MOUSE_FILTER_PASS
		sheet.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		sheet.offset_left = 16.0; sheet.offset_top = 12.0; sheet.offset_bottom = -12.0
		mat.add_child(sheet)
		var lines := VBoxContainer.new()
		lines.name = "Lines"
		lines.add_theme_constant_override("separation", 2)
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sheet.add_child(lines)
	var wide := mat.size.x >= 600.0
	sheet.visible = wide
	var width := floorf(mat.size.x * 0.42)
	sheet.offset_right = width
	%WeaponArt.offset_left = width + 8.0 if wide else 34.0
	if not wide: return
	var box := sheet.get_node("Lines") as VBoxContainer
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var state: Dictionary = campaign.model.s
	var base: Dictionary = state.duplicate(true)
	base.equipped_parts = []
	base.part = "none"
	_sheet_line(box, "빌드 요약", Color("e9c27f"))
	_sheet_line(box, _compare("탄창", Data.capacity(state), Data.capacity(base), "칸"), Color("ebe2d1"))
	_sheet_line(box, _compare("열 한계", Data.heat_limit(state), Data.heat_limit(base), ""), Color("ebe2d1"))
	_sheet_line(box, "한 번에 최대 %d발" % preload("res://redesign/magazine_trial.gd").pulse(state), Color("ebe2d1"))
	_sheet_line(box, "탄창 교체 적 %d행동" % campaign.model.reload_cost(), Color("ebe2d1"))
	var equipped := campaign.equipped_parts()
	_preview_lines(box, state, equipped)
	if equipped.is_empty(): return
	_sheet_line(box, "장착 효과", Color("e9c27f"))
	for id in equipped:
		_sheet_line(box, "%s · %s" % [part_name(str(id)), _part_value(state, str(id))], Color("c8bfae"))

func _part_value(state: Dictionary, id: String) -> String:
	var engine := Engines.value(state, id)
	return engine if not engine.is_empty() else str(Data.part_spec(id, state).get("value", ""))

## 장착 전 비교 (2026-11-25): a stored part that is chosen (and, when the mount is full, the part it
## would replace) shows what the gun's numbers become before 장착 is pressed. Only changed numbers
## are listed; the parts' own effects follow as + / − lines.
func _preview_lines(box: VBoxContainer, state: Dictionary, equipped: Array) -> void:
	var proposed := preview_parts(equipped)
	if proposed.is_empty(): return
	var after: Dictionary = state.duplicate(true)
	after.equipped_parts = proposed
	after.part = "none"
	_sheet_line(box, "교체하면" if not outgoing.is_empty() else "장착하면", Color("e9c27f"))
	var changed := false
	var pulse_rule = preload("res://redesign/magazine_trial.gd")
	for entry in [["탄창", Data.capacity(state), Data.capacity(after), "칸"], ["열 한계", Data.heat_limit(state), Data.heat_limit(after), ""], ["한 번에 최대", pulse_rule.pulse(state), pulse_rule.pulse(after), "발"]]:
		if int(entry[1]) == int(entry[2]): continue
		changed = true
		var up := int(entry[2]) > int(entry[1])
		_sheet_line(box, "%s %d → %d%s" % [entry[0], entry[1], entry[2], entry[3]], Color("9fd6a0") if up else Color("e08a7a"))
	if not changed: _sheet_line(box, "탄창·열·발수 그대로", Color("a59c8b"))
	_sheet_line(box, "+ %s · %s" % [part_name(selected_id), _part_value(after, selected_id)], Color("9fd6a0"))
	if not outgoing.is_empty():
		_sheet_line(box, "− %s · %s" % [part_name(outgoing), _part_value(state, outgoing)], Color("e08a7a"))

## The parts the gun would carry if the chosen stored part went on now; empty when nothing would change
## (no choice, already on, or a full mount without a part picked to replace).
func preview_parts(equipped: Array) -> Array:
	if selected_id.is_empty() or equipped.has(selected_id): return []
	if not outgoing.is_empty():
		var swapped := equipped.duplicate()
		swapped[swapped.find(outgoing)] = selected_id
		return swapped
	if campaign.can_equip(selected_id): return equipped + [selected_id]
	return []

func _compare(label: String, now: int, base: int, unit: String) -> String:
	var text := "%s %d%s" % [label, now, unit]
	if now != base: text += "  (기본 %d · 파츠 %+d)" % [base, now - base]
	return text

func _sheet_line(box: VBoxContainer, text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"Caption"
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.025, 0.02))
	label.add_theme_constant_override("outline_size", 4)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)

func fit() -> void:
	if campaign == null: return
	refresh_build_sheet.call_deferred()
	var safe: Rect2 = workshop.ui.ReadableUI.available(workshop)
	var compact := safe.size.y < 620
	var short := safe.size.y < 420
	# 1080p at ×2 is 540 high: four stored parts fit before scrolling (was three).
	var shelf_limit := 92 if safe.size.y < 500 else 188
	var shelf_content := maxi(44, stored_buttons.size() * 48 - 4)
	%StorageScroll.custom_minimum_size.y = minf(shelf_limit, shelf_content)
	%PreviewBody.add_theme_constant_override("separation", 4 if short else 6)
	%DetailsScroll.custom_minimum_size.y = 40 if short else 44
	%PreviousGlyph.visible = not compact and not outgoing.is_empty()
	%SelectedGlyph.visible = not compact and not selected_id.is_empty()
	# 844×390 (2026-11-16 presentation audit): the before/after name row pushed 장착 해제 off the
	# screen once a long 해제 시 잃음 text filled the details. The details already name the part.
	var pair := find_child("Pair", true, false) as Control
	if pair != null: pair.visible = not short
	# Preserve the existing rack height; names and ★ occupy separate lines.
	for slot in %Slots.get_children():
		slot.custom_minimum_size.y = (66 if short else 86) if compact else 96

func show_result(message: String) -> void:
	super.show_result(message)
	%Result.visible = not message.is_empty()
