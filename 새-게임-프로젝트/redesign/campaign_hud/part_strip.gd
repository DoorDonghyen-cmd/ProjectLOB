extends HBoxContainer
## Equipped parts under the stage (2026-11-14, user: "총기 파츠가 좌측 ... 5개 일렬"). It sits in
## the battle view's bottom status row, left of the reinforcement strip. A chip lights gold when
## the planned volley triggers that part; the badge is the first round that triggers it.
## Wide screens: each chip opens that part. Compact stages: chips are too small to aim at, so the
## whole row is one target that opens the build window (id "").
const Content = preload("res://redesign/content.gd")
const PartArt = preload("res://redesign/part_icon_art.gd")
const PartFeedback = preload("res://redesign/part_feedback.gd")
const LIT := Color("f3cf73")
const PLATE := Color(0.031, 0.067, 0.067, 0.88)
signal part_pressed(id: String)

var compact := false

func _ready() -> void:
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	gui_input.connect(_on_row_input)

func sync(state: Dictionary, prediction: Dictionary, quiet: bool) -> void:
	var ids: Array = Content.equipped_parts(state)
	visible = not ids.is_empty()
	while get_child_count() < ids.size(): add_child(_chip())
	# The row itself catches taps only when the chips are too small to be separate targets.
	mouse_filter = Control.MOUSE_FILTER_STOP if compact else Control.MOUSE_FILTER_IGNORE
	for i in range(get_child_count()):
		var chip: Button = get_child(i)
		chip.visible = i < ids.size()
		if not chip.visible: continue
		var id := str(ids[i])
		var slots: Array = [] if quiet else PartFeedback.slots(prediction, id)
		chip.set_meta("part", id)
		chip.set_meta("slots", slots)
		chip.set_meta("grade", Content.part_grade_color(id, state))
		chip.custom_minimum_size = Vector2(36, 26) if compact else Vector2(52, 30)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE if compact else Control.MOUSE_FILTER_STOP
		chip.focus_mode = Control.FOCUS_NONE if compact else Control.FOCUS_CLICK
		chip.tooltip_text = "%s\n%s" % [str(Content.PARTS[id].name), "" if quiet else PartFeedback.readiness(prediction, id)]
		chip.queue_redraw()

func lit_ids() -> Array:
	var found: Array = []
	for chip in get_children():
		if chip.visible and not (chip.get_meta("slots", []) as Array).is_empty(): found.append(str(chip.get_meta("part")))
	return found

func _chip() -> Button:
	var chip := Button.new()
	chip.flat = true
	var clear := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]: chip.add_theme_stylebox_override(state, clear)
	chip.draw.connect(_draw_chip.bind(chip))
	chip.pressed.connect(func(): part_pressed.emit(str(chip.get_meta("part", ""))))
	chip.mouse_entered.connect(chip.queue_redraw)
	chip.mouse_exited.connect(chip.queue_redraw)
	return chip

func _on_row_input(event: InputEvent) -> void:
	if not compact: return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		accept_event()
		part_pressed.emit("")

func _draw_chip(chip: Button) -> void:
	var extent := chip.size.floor()
	var slots: Array = chip.get_meta("slots", [])
	var lit := not slots.is_empty()
	var grade: Color = chip.get_meta("grade", Color("9aa9a0"))
	var edge := LIT if lit else grade.darkened(0.25)
	chip.draw_rect(Rect2(Vector2.ZERO, extent), PLATE)
	if lit: chip.draw_rect(Rect2(Vector2(2, 2), extent - Vector2(4, 4)), Color(LIT, 0.26))
	if chip.is_hovered() and not compact: chip.draw_rect(Rect2(Vector2(1, 1), extent - Vector2(2, 2)), Color(1, 1, 1, 0.08))
	# Lit chips carry a 2px gold edge so the state reads without the badge on compact stages.
	chip.draw_rect(Rect2(Vector2.ZERO, extent), edge, false, 1.0)
	if lit: chip.draw_rect(Rect2(Vector2(1, 1), extent - Vector2(2, 2)), edge, false, 1.0)
	# Grade sits on the bottom edge as a 2px bar, like the round cards' grade rail.
	chip.draw_rect(Rect2(Vector2(2, extent.y - 3), Vector2(extent.x - 4, 2)), LIT if lit else grade)
	# PartArt draws 1:1 below 0.75 and doubles above; 1:1 (32x24) is the size these chips hold.
	var factor := 0.7
	var icon_center := Vector2(floorf(extent.x * (0.5 if compact else 0.42)), floorf(extent.y * 0.5) - 1)
	PartArt.draw(chip, str(chip.get_meta("part", "")), icon_center, LIT if lit else Color("c4aa87"), factor)
	if lit and not compact:
		var badge := Rect2(Vector2(extent.x - 17, 1), Vector2(16, 16))
		chip.draw_rect(badge, LIT)
		var font := chip.get_theme_font("font", "Label")
		chip.draw_string(font, Vector2(badge.position.x, badge.position.y + 13), str(slots[0]), HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 16, Color("1a1408"))
