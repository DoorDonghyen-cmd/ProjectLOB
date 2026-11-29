@tool
extends Control
## Grade frame overlay for a part card (ui/part_grade_style.gd). Ignores input and fills its card.
const Style = preload("res://redesign/ui/part_grade_style.gd")
var grade := 0
var dim := false

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	if get_parent() is BaseButton:
		var button := get_parent() as BaseButton
		for event in [button.mouse_entered,button.mouse_exited,button.focus_entered,button.focus_exited,button.button_down,button.button_up]: event.connect(_refresh_visual)
		button.toggled.connect(func(_value): _refresh_visual())
		button.theme_changed.connect(sync_native_caption)
	sync_native_caption()

func _refresh_visual() -> void:
	_sync_caption_state()
	queue_redraw()

func sync_native_caption() -> void:
	var button := get_parent() as Button
	if button==null: return
	var label := get_node_or_null("NativeCaption") as Label
	if button.text.is_empty():
		if label!=null: label.hide()
		return
	if label==null:
		label=Label.new()
		label.name="NativeCaption"
		label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.clip_text=true
		add_child(label)
	# A Button paints its native text before its children. Preserve its text/minimum
	# size/accessibility and mirror only the foreground over the opaque grade face.
	label.text=button.text
	label.horizontal_alignment=button.alignment
	label.text_overrun_behavior=button.text_overrun_behavior
	label.add_theme_font_override("font",button.get_theme_font("font"))
	label.add_theme_font_size_override("font_size",button.get_theme_font_size("font_size"))
	var style := button.get_theme_stylebox("normal")
	label.offset_left=maxf(0,style.get_content_margin(SIDE_LEFT))
	label.offset_right=-maxf(0,style.get_content_margin(SIDE_RIGHT))
	label.offset_top=maxf(0,style.get_content_margin(SIDE_TOP))
	label.offset_bottom=-maxf(0,style.get_content_margin(SIDE_BOTTOM))
	_sync_caption_state()

func _sync_caption_state() -> void:
	var button := get_parent() as Button
	var label := get_node_or_null("NativeCaption") as Label
	if button==null or label==null: return
	label.visible=Style.printed_active() and not button.text.is_empty()
	var key := "font_disabled_color" if button.disabled else "font_pressed_color" if button.is_pressed() else "font_hover_color" if button.is_hovered() else "font_color"
	label.add_theme_color_override("font_color",button.get_theme_color(key).darkened(0.2 if dim else 0.0))

func _draw() -> void:
	if Style.EquipmentArt.enabled:
		var button := get_parent() as BaseButton
		var selected := button != null and (button.button_pressed or button.is_hovered() or button.has_focus())
		var caption: Control=get_parent().get_node_or_null("Caption")
		var split := caption.position.y-2.0 if caption!=null and size.y>=112 and size.x<size.y*1.3 else -1.0
		Style.draw_surface(self, Rect2(Vector2.ZERO,size), grade, selected, dim, split)
	Style.draw_frame(self, Rect2(Vector2.ZERO, size), grade, dim)
