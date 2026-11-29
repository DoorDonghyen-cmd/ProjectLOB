extends "res://tests/launch_tour.gd"
## Steam quality (2026-11-24): the title and 장비 준비 windows at a PC size, to judge how each
## window fits its content. Capture only. QA_TOUR_SIZE (default 1920x1080).

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	var size_text := OS.get_environment("QA_TOUR_SIZE")
	if size_text.is_empty(): size_text = "1920x1080"
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	for entry in [["_guide", "title_guide"], ["_rules", "title_rules"]]:
		host.call(entry[0]); await settle()
		await capture(entry[1])
		var close := host.find_child("DialogClose", true, false) as Button
		if close != null and close.is_visible_in_tree(): close.pressed.emit()
		await settle()
	host._open_preparation(false); await settle()
	for entry in [["weapon_info", "prepare_weapon_info"], ["starting_deck", "prepare_deck"], ["preparation_options", "prepare_options"]]:
		var button := host.find_child(entry[0], true, false) as Button
		if button == null or not button.is_visible_in_tree(): continue
		button.pressed.emit(); await settle()
		await capture(entry[1])
		var close := host.find_child("DialogClose", true, false) as Button
		if close != null: close.pressed.emit()
		await settle()
	print("WINDOWS CAPTURE done")
	quit(0)
