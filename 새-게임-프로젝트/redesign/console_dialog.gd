extends Control
## Shared, editor-visible modal shell. Content is supplied by the current screen.
signal confirmed
signal canceled
const ButtonFrame = preload("res://redesign/ui/button_frame.gd")
const ButtonTheme = preload("res://redesign/equipment/theme.tres")
var compact := false
var confirmation := false
var return_focus: WeakRef
var host: Control

func _ready() -> void:
	set_meta("lob_modal", true)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_clear_preview()
	%DialogClose.pressed.connect(func(): canceled.emit())
	%DialogCancel.pressed.connect(func(): canceled.emit())
	%DialogConfirm.pressed.connect(func(): confirmed.emit())
	confirmed.connect(close)
	canceled.connect(close)
	resized.connect(_fit)
	get_viewport().gui_focus_changed.connect(_guard_focus)
	%DialogActions.hide()
	_focus.call_deferred()

func _clear_preview() -> void:
	for child in %DialogContent.get_children(): child.queue_free()

func setup(owner_screen: Control, title: String, small: bool) -> VBoxContainer:
	host = owner_screen
	compact = small
	var previous := get_viewport().gui_get_focus_owner()
	if previous != null: return_focus = weakref(previous)
	%Title.text = title
	%Title.add_theme_font_size_override("font_size", host._font_scaled(32))
	var skin = preload("res://redesign/combat_pixel_skin.gd")
	for button in [%DialogClose, %DialogCancel, %DialogConfirm]:
		var role := "EquipmentPrimary" if button == %DialogConfirm else "Button"
		var original_kind := "primary" if button == %DialogConfirm else "button"
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var face := ButtonTheme.get_stylebox(state, role)
			button.add_theme_stylebox_override(state, ButtonFrame.with_margins(face, skin.box(original_kind, state)))
		var hover_pressed := ButtonTheme.get_stylebox("hover_pressed", role)
		button.add_theme_stylebox_override("hover_pressed", ButtonFrame.with_margins(hover_pressed, skin.box(original_kind, "pressed")))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
			button.add_theme_color_override(state, ButtonTheme.get_color(state, role) if ButtonTheme.has_color(state, role) else ButtonTheme.get_color("font_color", role))
		button.add_theme_font_override("font", skin.FONT)
		button.add_theme_font_size_override("font_size", host._font_scaled(20))
		button.pressed.connect(func(): host.feedback.play("click"))
	%DialogContent.set_meta("dialog", self)
	# Callers rename the content column (e.g. StartingDeckPreview), which breaks %DialogContent later.
	shrink_frame = %Frame
	shrink_scroll = %DialogScroll
	shrink_content = %DialogContent
	_fit()
	_shrink_to_content.call_deferred()
	return %DialogContent

## Steam quality (2026-11-24): the window ends where its content ends. 시작 탄환 and 원정 설정
## opened at 960×660 with most of it empty on a PC screen; long content still scrolls.
var shrink_frame: Control
var shrink_scroll: Control
var shrink_content: Control

func _shrink_to_content() -> void:
	if is_instance_valid(shrink_frame): shrink_frame.modulate.a = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree() or is_queued_for_deletion(): return
	var frame := shrink_frame
	var scroll := shrink_scroll
	var content := shrink_content
	if not is_instance_valid(frame) or not is_instance_valid(scroll) or not is_instance_valid(content):
		if is_instance_valid(frame): frame.modulate.a = 1.0
		return
	var preferred: Vector2 = get_meta("preferred_size", Vector2(660, 480) if compact else Vector2(960, 660))
	var chrome: float = frame.size.y - scroll.size.y
	var needed: float = chrome + content.get_combined_minimum_size().y + 4.0
	set_meta("preferred_size", Vector2(preferred.x, clampf(needed, 220.0, preferred.y)))
	_fit()
	%Frame.modulate.a = 1.0

func ask(accept_text: String, cancel_text: String, callback: Callable) -> void:
	confirmation = true
	%DialogActions.show()
	%DialogConfirm.text = accept_text
	%DialogCancel.text = cancel_text
	confirmed.connect(callback)
	_fit()

func _fit() -> void:
	if not is_node_ready(): return
	var desired: Vector2 = get_meta("preferred_size", Vector2(660, 480) if compact else Vector2(960, 660))
	if confirmation: desired.y = 330
	var safe := preload("res://redesign/ui_readability.gd").available(self)
	var extent := desired.min((safe.size - Vector2(32, 32)).max(Vector2(1, 1)))
	var shift := safe.get_center() - size * 0.5
	%Frame.offset_left = shift.x-floorf(extent.x / 2)
	%Frame.offset_right = shift.x+ceilf(extent.x / 2)
	%Frame.offset_top = shift.y-floorf(extent.y / 2)
	%Frame.offset_bottom = shift.y+ceilf(extent.y / 2)

func _topmost() -> bool:
	if not is_visible_in_tree() or is_queued_for_deletion(): return false
	for child in get_parent().get_children():
		if child != self and child.has_meta("lob_modal") and child.visible and child.get_index() > get_index() and not child.is_queued_for_deletion(): return false
	return true

func _focus() -> void:
	if _topmost(): (%DialogCancel if confirmation else %DialogClose).grab_focus()

func _guard_focus(control: Control) -> void:
	if _topmost() and control != null and not is_ancestor_of(control): _focus.call_deferred()

func _input(event: InputEvent) -> void:
	if not _topmost(): return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		canceled.emit()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var controls: Array[Control] = []
		for item in find_children("*", "Control", true, false):
			if item.is_visible_in_tree() and item.focus_mode == Control.FOCUS_ALL and not (item is BaseButton and item.disabled): controls.append(item)
		if controls.is_empty(): return
		var current := controls.find(get_viewport().gui_get_focus_owner())
		var step := -1 if event.is_action_pressed("ui_focus_prev") else 1
		controls[posmod(current + step, controls.size())].grab_focus()
		get_viewport().set_input_as_handled()

func close() -> void:
	hide()
	queue_free()

func get_ok_button() -> Button:
	return %DialogConfirm if confirmation else %DialogClose

func get_cancel_button() -> Button:
	return %DialogCancel if confirmation else %DialogClose

func _exit_tree() -> void:
	if return_focus != null:
		var control = return_focus.get_ref()
		if is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree() and is_instance_valid(host): host._focus_control.call_deferred(control)
