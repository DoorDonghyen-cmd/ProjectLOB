extends "res://tests/supply_live_ui.gd"
## 귀환의 불 켜짐 (2026-11-24): the restoration scene (unlit neighbourhood), then the homecoming
## captured on the wall clock while the lights come on. Uses the earned won state the story tests
## use (QA_BUILD_DIR/won_single_17.json). QA_TOUR_SIZE (default 1920x1080); QA_LIGHTS_MAP=6 shows
## the 판자촌 art of the current map.

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	var size_text := OS.get_environment("QA_TOUR_SIZE")
	if size_text.is_empty(): size_text = "1920x1080"
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	var c = Campaign.new()
	if not c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_BUILD_DIR").path_join("won_single_17.json")))): print("restore failed"); quit(1); return
	if not OS.get_environment("QA_LIGHTS_MAP").is_empty(): c.s.map_version = int(OS.get_environment("QA_LIGHTS_MAP"))
	await mount(c)
	await capture("lights_0_restoration")
	var restore := host.find_child("story_restore", true, false) as Button
	if restore == null: print("no restore button"); quit(1); return
	restore.pressed.emit()
	var started := Time.get_ticks_msec()
	var shots := 0
	while Time.get_ticks_msec() - started < 4200:
		await process_frame
		var elapsed := Time.get_ticks_msec() - started
		if elapsed >= shots * 350:
			root.get_texture().get_image().save_png(output.path_join("lights_%d_%04d.png" % [1, elapsed]))
			shots += 1
	print("HOMECOMING LIGHTS captures=%d" % shots)
	quit(0)
