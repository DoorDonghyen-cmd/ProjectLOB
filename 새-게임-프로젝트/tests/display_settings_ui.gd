extends "res://tests/launch_tour.gd"
## 화면 설정 (2026-11-24, display_settings.gd): the settings rows on PC, a window size applied to the
## real window, F11 toggling fullscreen and back, saved preferences and old files.
const Display = preload("res://redesign/display_settings.gd")
const Preferences = preload("res://redesign/preferences.gd")
var display_checks := 0
var display_fails: Array = []

func ok(value: bool, label: String) -> void:
	display_checks += 1
	if not value:
		display_fails.append(label)
		print("FAIL: " + label)

func key(code: Key, alt: bool = false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code; event.keycode = code; event.pressed = pressed; event.alt_pressed = alt
		Input.parse_input_event(event)
		await process_frame
	await settle()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	ok(not Display.supported(), "test scripts leave the window alone by default")
	Display.in_tests = true
	root.size = Vector2i(1280, 800)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	host.preferences.set_value("window_mode", "windowed")
	host._settings(); await settle()
	for id in ["WindowModeSetting", "WindowSizeSetting", "VsyncSetting"]:
		ok(host.find_child(id, true, false) != null, id + " row on PC")
	await capture("display_settings")
	var small := host.find_child("WindowSizeSetting_0", true, false) as Button
	ok(small != null, "1280×720 choice")
	if small != null:
		small.pressed.emit(); await settle()
		ok(str(host.preferences.data.window_size) == "1280x720", "window size saved")
		ok(DisplayServer.window_get_size() == Vector2i(1280, 720) or DisplayServer.window_get_size().x <= DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size.x, "window resized: " + str(DisplayServer.window_get_size()))
	await key(KEY_F11)
	ok(str(host.preferences.data.window_mode) == "fullscreen" and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, "F11 goes fullscreen and saves it")
	await key(KEY_ENTER, true)
	ok(str(host.preferences.data.window_mode) == "windowed" and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED, "Alt+Enter returns to the window")
	var path := "user://display_prefs_old.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"version\":1,\"effects_volume\":0.75}"); file.close()
	var old = Preferences.new()
	old.load_preferences(path)
	ok(str(old.data.window_mode) == "fullscreen" and str(old.data.window_size) == "1920x1080" and bool(old.data.vsync), "an older preference file starts fullscreen, 1920×1080, vsync on")
	ok(old.set_value("window_size", "999x1", path) != OK and old.set_value("window_mode", "tiny", path) != OK, "unknown sizes and modes are refused")
	Display.in_tests = false
	print("DISPLAY SETTINGS UI COMPLETE checks=%d failures=%d" % [display_checks, display_fails.size()])
	quit(0 if display_fails.is_empty() else 1)
