extends "res://tests/parts_weapon_style_ui.gd"
## Actual production cards, compared with the material-frame branch on the same model.

func isolated() -> bool:
	return OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/part_cards_release_20261121/")

func select_visual(revised: bool) -> void:
	Art.enabled=true
	Style.printed=revised

func capture(label: String) -> void:
	# Clear the normal unlock toast; let the already-existing epic reveal settle.
	await create_timer(3.0).timeout
	if label.begins_with("after_"):
		for id in ["lens","third_striker","siege_drive","magazine_tail","opening","thermal_drive"]:
			var card := find("city_reward_"+id)
			if card==null: continue
			var meta := card.get_node("Meta") as Label
			check(not ["일반","희귀","에픽"].any(func(name):return meta.text.contains(name)),"rarity absent from card face "+id)
			var frame := card.get_node("GradeFrame") as Control
			check(frame!=null and frame.mouse_filter==Control.MOUSE_FILTER_IGNORE,"printed surface never intercepts input "+id)
	await super.capture(label)

func extra_contexts() -> void:
	await super.extra_contexts()
	Style.printed=true
	if host!=null: host.free();host=null
	root.size=Vector2i(1280,540)
	var board := Control.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(board)
	for grade in range(3):
		for row in range(2):
			var button := Button.new()
			button.position=Vector2(30+grade*416,70+row*190)
			button.size=Vector2(360,64 if row==0 else 112)
			button.text="파츠 개조 ★1/2" if row==0 else "선택한 파츠"
			button.toggle_mode=true
			button.add_theme_font_override("font",preload("res://redesign/combat_pixel_font.tres"))
			button.add_theme_font_size_override("font_size",18)
			board.add_child(button)
			var minimum := button.get_minimum_size()
			Style.attach(button,grade)
			if row==1: button.button_pressed=true
			await settle()
			var caption := button.get_node_or_null("GradeFrame/NativeCaption") as Label
			check(caption!=null and caption.is_visible_in_tree() and caption.text==button.text,"native button caption remains above printed face")
			check(caption!=null and caption.mouse_filter==Control.MOUSE_FILTER_IGNORE,"foreground caption never captures input")
			check(button.get_minimum_size()==minimum,"native button minimum remains unchanged")
	await capture("native_caption_states")
	board.free()
