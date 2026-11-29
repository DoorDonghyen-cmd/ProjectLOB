extends HBoxContainer
## 정비 도구 slots in the magazine row (docs/direction/field-tools.md, 2026-11-17). Two chips between
## the magazine count and the heat gauge; a filled chip opens its confirm, an empty one is a dashed
## frame. Lit gold while usable, dim while the tool would do nothing now.
const FieldTools = preload("res://redesign/field_tools.gd")
const Content = preload("res://redesign/content.gd")
const LIT := Color("f3cf73")
const DIM := Color("5a6460")
const PLATE := Color(0.031, 0.067, 0.067, 0.92)
const COPPER := Color("bb7851")
const STEEL := Color("81949e")
const ICE := Color("63dce8")
signal tool_pressed(slot: int)

var compact := false

func _ready() -> void:
	add_theme_constant_override("separation", 4)
	for i in range(FieldTools.SLOTS):
		var chip := Button.new()
		chip.name = "Tool%d" % i
		chip.flat = true
		chip.focus_mode = Control.FOCUS_NONE
		var clear := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]: chip.add_theme_stylebox_override(state, clear)
		chip.draw.connect(_draw_chip.bind(chip))
		chip.pressed.connect(func(): tool_pressed.emit(i))
		add_child(chip)
	# No "도구" caption: the row also carries the magazine's combo line, which needs the width on
	# 844×390 (ember_pursuit_ui, 2026-11-17). The chip icons and their names on touch explain.

## `quiet`: an action is playing or the magazine is not ready; chips stay readable but untouchable.
func sync(state: Dictionary, quiet: bool) -> void:
	visible = FieldTools.enabled(state)
	if not visible: return
	var tools: Array = state.get("tools", [])
	for i in range(FieldTools.SLOTS):
		var chip: Button = get_node("Tool%d" % i)
		var id := str(tools[i]) if i < tools.size() else ""
		chip.set_meta("tool", id)
		chip.set_meta("usable", not quiet and not id.is_empty() and FieldTools.usable(state, id, Content))
		chip.custom_minimum_size = Vector2(40, 34)
		chip.disabled = id.is_empty() or quiet
		chip.tooltip_text = "빈 도구 칸" if id.is_empty() else "%s\n%s" % [FieldTools.name_of(id), FieldTools.text_of(id)]
		chip.accessibility_name = "빈 도구 칸" if id.is_empty() else FieldTools.name_of(id)
		chip.queue_redraw()

func _draw_chip(chip: Button) -> void:
	var extent := chip.size.floor()
	var id := str(chip.get_meta("tool", ""))
	var usable := bool(chip.get_meta("usable", false))
	chip.draw_rect(Rect2(Vector2.ZERO, extent), PLATE)
	if id.is_empty():
		for x in range(4, int(extent.x) - 4, 6): chip.draw_rect(Rect2(x, extent.y * 0.5, 3, 2), DIM)
		chip.draw_rect(Rect2(Vector2.ZERO, extent), DIM, false, 1.0)
		return
	var edge := LIT if usable else Color("8c7a4c")
	chip.draw_rect(Rect2(Vector2.ZERO, extent), edge, false, 2.0)
	if chip.is_hovered() and usable: chip.draw_rect(Rect2(Vector2(2, 2), extent - Vector2(4, 4)), Color(1, 1, 1, 0.08))
	draw_icon(chip, id, (extent * 0.5).floor(), 1.0 if usable else 0.55)

## Pixel icons, drawn at 1:1 so they stay on the grid.
static func draw_icon(canvas: CanvasItem, id: String, center: Vector2, alpha: float = 1.0) -> void:
	var c := center
	var shade := Color("2b343a", alpha)
	match id:
		"emergency_magazine":
			for i in range(3):
				var x := c.x - 9 + i * 6
				canvas.draw_rect(Rect2(x, c.y - 8, 5, 16), shade)
				canvas.draw_rect(Rect2(x + 1, c.y - 7, 3, 14), Color(COPPER if i == 2 else STEEL, alpha))
				canvas.draw_rect(Rect2(x + 1, c.y - 9, 3, 2), Color("e4b783", alpha))
		"cooling_spray":
			canvas.draw_rect(Rect2(c.x - 6, c.y - 8, 11, 17), shade)
			canvas.draw_rect(Rect2(c.x - 5, c.y - 7, 9, 15), Color(STEEL, alpha))
			canvas.draw_rect(Rect2(c.x - 5, c.y - 2, 9, 4), Color(ICE, alpha))
			canvas.draw_rect(Rect2(c.x - 2, c.y - 11, 4, 3), Color("ced4c8", alpha))
			for k in range(2): canvas.draw_rect(Rect2(c.x + 7 + k * 3, c.y - 10 + k * 2, 2, 2), Color(ICE, alpha))
		"brake_anchor":
			canvas.draw_rect(Rect2(c.x - 1, c.y - 9, 3, 15), Color(STEEL, alpha))
			canvas.draw_rect(Rect2(c.x - 4, c.y - 9, 9, 3), Color(STEEL, alpha))
			canvas.draw_rect(Rect2(c.x - 8, c.y + 3, 17, 3), Color(COPPER, alpha))
			canvas.draw_rect(Rect2(c.x - 8, c.y, 3, 4), Color(COPPER, alpha))
			canvas.draw_rect(Rect2(c.x + 6, c.y, 3, 4), Color(COPPER, alpha))
