extends "res://redesign/campaign_hud/combat.gd"
## 탄창 코팅 비교판 HUD: the real campaign combat HUD plus a 3-choice coating panel on every fresh
## magazine (coating modes). The fight waits while it is open; keys 1·2·3, mouse, or pad + A pick.
const CoatRules = preload("res://redesign/samples/coating_trial/model.gd")
const GOLD := Color("e9c27f")
const IVORY := Color("ebe2d1")
const MUTED := Color("a59c8b")
var coat_layer: CanvasLayer
var coat_buttons: Array = []

func refresh() -> void:
	super.refresh()
	if is_instance_valid(host.campaign_hud):
		node("Other").text = "비교 설정"
		node("StatusNote").text = "코팅 비교 · 저장 안 함"
	_offer_coating.call_deferred()

func _offer_coating() -> void:
	if not is_inside_tree() or busy or host.busy or coat_layer != null or trial_hand_layer != null: return
	if n_visible("MenuLayer") or n_visible("Detail"): return
	if model.has_method("hand_pending") and model.hand_pending():
		model.deal_hand()
		if model.hand_pending(): _build_hand_panel()
		return
	if not model.has_method("coat_pending") or not model.coat_pending(): return
	_build_panel(model.coat_offer())

# ---------------------------------------------------------------------------------------------
# 특수탄 손패 · 장전 방식 C: an empty magazine of slots with the hand's cards above it. Click a card,
# then an empty slot (or press 1~3 to put that card in the first empty slot); click a placed card to
# take it back. 완료 fills every other slot with basic rounds; Space / 완료 · 사격 also fires at once.
var trial_hand_layer: CanvasLayer
var hand_buttons: Array = []
var slot_buttons: Array = []
var selected_hand := -1

func _build_hand_panel() -> void:
	_close_hand()
	overlay_open = true
	# While loading the magazine is empty: the auto-loaded basic rounds appear only after 완료.
	_set_magazine_cards_visible(false)
	trial_hand_layer = CanvasLayer.new()
	trial_hand_layer.name = "HandLayer"
	trial_hand_layer.layer = 36
	add_child(trial_hand_layer)
	var root := Control.new()
	root.name = "HandPanelRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var type := Theme.new()
	type.default_font = preload("res://redesign/combat_pixel_font.tres")
	root.theme = type
	trial_hand_layer.add_child(root)
	var panel := PanelContainer.new()
	panel.name = "HandPanel"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.052, 0.043, 0.97)
	style.border_color = GOLD
	style.set_border_width_all(2)
	style.set_content_margin_all(10)
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	# Header: what to do, and the two ways to finish.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)
	var title := Label.new()
	title.name = "HandTitle"
	title.text = "탄창 장전 · 특수탄 %d/%d · 빈 칸은 일반탄" % [model.placed_count(), model.HAND_INSERTS]
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	for spec in [["HandAuto", "자동 배치", _hand_auto], ["HandDone", "완료", _hand_done.bind(false)], ["HandFire", "완료 · 사격 (Space)", _hand_done.bind(true)]]:
		var b := Button.new()
		b.name = str(spec[0]); b.text = str(spec[1]); b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(spec[2])
		header.add_child(b)
	# The hand.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var hint := Label.new()
	hint.name = "HandHint"
	hint.text = "손패" if selected_hand < 0 else "→ 빈 칸"
	hint.custom_minimum_size.x = 56
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", IVORY if selected_hand >= 0 else MUTED)
	row.add_child(hint)
	hand_buttons.clear()
	var hand: Array = model.s.get("special_hand", [])
	for i in range(hand.size()):
		var card := str(hand[i])
		var body := CoatRules.card_body(card, "basic_p2")
		var stat: Dictionary = Content.primary_stat(body, model.s) if Content.AMMO.has(body) else {"label": "", "value": ""}
		var button := Button.new()
		button.name = "Hand_%d" % i
		button.toggle_mode = true
		button.button_pressed = i == selected_hand
		button.custom_minimum_size = Vector2(248, 48)
		button.focus_mode = Control.FOCUS_ALL
		button.text = Readable.keep_words("%d %s · %s %s\n%s" % [i + 1, CoatRules.card_name(card), str(stat.label), str(stat.value), CoatRules.card_line(card)])
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 16)
		button.pressed.connect(pick_hand.bind(i))
		row.add_child(button)
		hand_buttons.append(button)
	# The magazine: planned cards, basic rounds the neighbours will change, and empty slots.
	var slots_row := HBoxContainer.new()
	slots_row.name = "LoadSlots"
	slots_row.add_theme_constant_override("separation", 6)
	column.add_child(slots_row)
	var label := Label.new()
	label.text = "탄창"
	label.custom_minimum_size.x = 56
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", MUTED)
	slots_row.add_child(label)
	slot_buttons.clear()
	var preview: Array = model.loading_preview()
	for i in range(preview.size()):
		var entry: Dictionary = preview[i]
		var b := Button.new()
		b.name = "Slot_%d" % i
		b.custom_minimum_size = Vector2(104, 48)
		b.add_theme_font_size_override("font_size", 16)
		if not str(entry.card).is_empty():
			b.text = "%d\n%s" % [i + 1, CoatRules.card_name(str(entry.card))]
			b.add_theme_color_override("font_color", GOLD)
			b.tooltip_text = "다시 누르면 손패로"
		elif not str(entry.changed).is_empty():
			b.text = "%d\n일반 → %s" % [i + 1, str(entry.changed)]
			b.add_theme_color_override("font_color", IVORY)
		else:
			b.text = "%d\n빈 칸" % (i + 1)
			b.add_theme_color_override("font_color", MUTED)
		b.pressed.connect(press_slot.bind(i))
		slots_row.add_child(b)
		slot_buttons.append(b)
	await get_tree().process_frame
	if not is_instance_valid(panel): return
	panel.size = panel.get_combined_minimum_size()
	# Over the console (the real magazine row and actions), bottom centre: the stage stays in view.
	panel.position = Vector2(roundf((root.size.x - panel.size.x) * 0.5), maxf(8.0, root.size.y - panel.size.y - 6.0))
	if not hand_buttons.is_empty(): (hand_buttons[clampi(selected_hand, 0, hand_buttons.size() - 1)] as Button).grab_focus()

func pick_hand(index: int) -> void:
	selected_hand = -1 if selected_hand == index else index
	_build_hand_panel()

## A slot pressed: put the picked card there, or take a placed card back (and pick it).
func press_slot(slot: int) -> void:
	if not str(model.load_slots()[slot]).is_empty():
		model.unplace_card(slot)
		selected_hand = model.s.special_hand.size() - 1
	elif selected_hand >= 0 and model.place_card(selected_hand, slot):
		selected_hand = -1
		host.feedback.play("load")
	_build_hand_panel()

## Keys 1~3: that card straight into the first empty slot.
func quick_place(index: int) -> void:
	if index < model.s.get("special_hand", []).size() and model.place_card(index, model.first_empty_slot()):
		selected_hand = -1
		host.feedback.play("load")
		_build_hand_panel()

func _hand_auto() -> void:
	model.auto_place()
	selected_hand = -1
	_build_hand_panel()

func _hand_done(and_fire: bool) -> void:
	if trial_hand_layer == null: return
	var placed: Array = []
	for i in range(model.load_slots().size()): placed.append(not str(model.load_slots()[i]).is_empty())
	model.complete_loading()
	selected_hand = -1
	_close_hand()
	refresh()
	await _fill_animation(placed)
	if and_fire and is_inside_tree(): await super.fire()

var filling := false

## 완료: the placed specials show first, then basic rounds fill the empty slots left to right.
func _fill_animation(placed: Array) -> void:
	var instant := str(host.preferences.data.get("motion", "normal")) == "instant"
	var step: float = 0.07 * maxf(0.3, float(host.preferences.motion_scale()))
	filling = true
	for i in range(model.s.magazine.size()):
		var card := node("Round%d" % i) as CanvasItem
		if card != null: card.modulate.a = 1.0 if (i < placed.size() and placed[i]) or instant else 0.0
	_set_magazine_cards_visible(true)
	if not instant:
		host.feedback.play("confirm")
		var tree := get_tree()
		for i in range(model.s.magazine.size()):
			if i < placed.size() and placed[i]: continue
			var card := node("Round%d" % i) as CanvasItem
			if card == null: continue
			var timer := tree.create_timer(step)
			await timer.timeout
			if not is_instance_valid(card): break
			card.modulate.a = 1.0
			host.feedback.play("load")
	for i in range(model.s.magazine.size()):
		var card := node("Round%d" % i) as CanvasItem
		if card != null and is_instance_valid(card): card.modulate.a = 1.0
	filling = false

func _set_magazine_cards_visible(shown: bool) -> void:
	var row := node("RoundRow") as CanvasItem
	if row != null: row.modulate.a = 1.0 if shown else 0.0

func _close_hand() -> void:
	if trial_hand_layer != null and is_instance_valid(trial_hand_layer): trial_hand_layer.queue_free()
	trial_hand_layer = null
	hand_buttons.clear()
	slot_buttons.clear()
	overlay_open = coat_layer != null

func n_visible(id: String) -> bool:
	var item := node(id) as CanvasItem
	return item != null and item.visible

func _build_panel(offer: Array) -> void:
	overlay_open = true
	coat_layer = CanvasLayer.new()
	coat_layer.name = "CoatingLayer"
	coat_layer.layer = 36
	add_child(coat_layer)
	var root := Control.new()
	root.name = "CoatingPanel"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var type := Theme.new()
	type.default_font = preload("res://redesign/combat_pixel_font.tres")
	root.theme = type
	coat_layer.add_child(root)
	# The stage stays in view: the choice is made reading the enemies. The fight's own buttons wait
	# under the panel (overlay_open).
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.052, 0.043, 0.97)
	style.border_color = GOLD
	style.set_border_width_all(2)
	style.set_content_margin_all(16)
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := Label.new()
	title.text = "탄창 코팅 · 앞 일반탄 %d발" % model.coat_count()
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", GOLD)
	column.add_child(title)
	var note := Label.new()
	note.text = "이번 탄창 동안만 · 발사하거나 교체하면 일반탄으로 돌아갑니다"
	note.add_theme_font_size_override("font_size", 16)
	note.add_theme_color_override("font_color", MUTED)
	column.add_child(note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	coat_buttons.clear()
	var sample := _first_basic()
	for i in range(offer.size()):
		var source := str(offer[i])
		var spec: Dictionary = CoatRules.COATINGS[source]
		var into := CoatRules.coated_id(sample, source) if not sample.is_empty() else source
		# The same numbers the magazine cards show (gun, outfit and growth included).
		var stat: Dictionary = Content.primary_stat(into, model.s) if Content.AMMO.has(into) else {"label": "", "value": "?"}
		var heat: String = Content.heat_label(into, model.s) if Content.AMMO.has(into) else "?"
		var button := Button.new()
		button.name = "Coat_" + source
		button.custom_minimum_size = Vector2(196, 112)
		button.focus_mode = Control.FOCUS_ALL
		button.text = Readable.keep_words("%d  %s\n%s\n%s %s · 열 %s" % [i + 1, spec.name, spec.line, str(stat.label), str(stat.value), heat])
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 16)
		button.pressed.connect(choose.bind(source))
		row.add_child(button)
		coat_buttons.append(button)
	await get_tree().process_frame
	if not is_instance_valid(panel): return
	panel.size = panel.get_combined_minimum_size()
	# Over the console (magazine and actions), bottom centre; the stage above stays visible.
	panel.position = Vector2(roundf((root.size.x - panel.size.x) * 0.5), maxf(8.0, root.size.y - panel.size.y - 8.0))
	if not coat_buttons.is_empty(): (coat_buttons[0] as Button).grab_focus()

## The fight's actions wait for the coating: buttons outside the panel (사격 at the right) stay inert.
func fire() -> void:
	if coat_layer != null or trial_hand_layer != null or filling: return
	await super.fire()

func cool() -> void:
	if coat_layer != null or trial_hand_layer != null or filling: return
	await super.cool()

func reload_magazine() -> void:
	if coat_layer != null or trial_hand_layer != null or filling: return
	await super.reload_magazine()

func _first_basic() -> String:
	for id in model.s.magazine:
		if CoatRules.is_plain_basic(str(id)): return str(id)
	return ""

func choose(source: String) -> void:
	if coat_layer == null: return
	model.apply_coating(source)
	coat_layer.queue_free()
	coat_layer = null
	coat_buttons.clear()
	overlay_open = false
	host.feedback.play("load")
	refresh()

func _input(event: InputEvent) -> void:
	if trial_hand_layer != null:
		if event is InputEventKey and event.pressed and not event.echo:
			var key := (event as InputEventKey).keycode
			if key >= KEY_1 and key <= KEY_3:
				quick_place(key - KEY_1)
				get_viewport().set_input_as_handled()
				return
			if key in [KEY_SPACE, KEY_F]:
				_hand_done(true)
				get_viewport().set_input_as_handled()
				return
			if key == KEY_ESCAPE:
				if selected_hand >= 0: pick_hand(selected_hand)
				get_viewport().set_input_as_handled()
				return
		# Mouse/touch go to the GUI (hand cards and load slots); the volley drag waits.
		return
	if coat_layer != null:
		if event is InputEventKey and event.pressed and not event.echo:
			var key := (event as InputEventKey).keycode
			if key >= KEY_1 and key <= KEY_3 and key - KEY_1 < coat_buttons.size():
				(coat_buttons[key - KEY_1] as Button).pressed.emit()
				get_viewport().set_input_as_handled()
				return
		# Fight keys are already off while overlay_open; Space/Enter/pad A press the focused coating.
		# Esc must not open the menu behind the panel: a coating is chosen every magazine.
		if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
		return
	super._input(event)
