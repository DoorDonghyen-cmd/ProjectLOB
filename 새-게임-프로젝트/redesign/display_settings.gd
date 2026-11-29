extends Node
## 화면 설정 (2026-11-24, Steam first): window or fullscreen, the window size and vsync, kept in the
## preferences file beside sound and motion. F11 or Alt+Enter toggles fullscreen on any screen.
## Phones and the headless test runner skip all of it (the OS owns the window there).
const SIZES := ["1280x720", "1600x900", "1920x1080", "2560x1440"]
var preferences
var feedback

## Test scripts (a scripted main loop) size the window themselves; a check turns this on to see the rows.
static var in_tests := false

static func supported() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web") or DisplayServer.get_name() == "headless": return false
	return in_tests or (Engine.get_main_loop() as Object).get_script() == null

static func apply(data: Dictionary) -> void:
	if not supported(): return
	var mode := str(data.get("window_mode", "fullscreen"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(data.get("vsync", true)) else DisplayServer.VSYNC_DISABLED)
	if mode == "fullscreen":
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var extent := window_size(str(data.get("window_size", "")))
	if extent == Vector2i.ZERO: return
	# Never larger than the screen the window is on; centred there.
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	extent = Vector2i(mini(extent.x, usable.size.x), mini(extent.y, usable.size.y))
	if DisplayServer.window_get_size() != extent:
		DisplayServer.window_set_size(extent)
		DisplayServer.window_set_position(usable.position + (usable.size - extent) / 2)

static func window_size(text: String) -> Vector2i:
	if not SIZES.has(text): return Vector2i.ZERO
	return Vector2i(int(text.get_slice("x", 0)), int(text.get_slice("x", 1)))

func _input(event: InputEvent) -> void:
	if not supported() or not (event is InputEventKey) or not event.pressed or event.echo: return
	var key := event as InputEventKey
	if key.physical_keycode == KEY_F11 or (key.physical_keycode == KEY_ENTER and key.alt_pressed):
		var fullscreen := str(preferences.data.get("window_mode", "fullscreen")) == "fullscreen"
		preferences.set_value("window_mode", "windowed" if fullscreen else "fullscreen")
		apply(preferences.data)
		get_viewport().set_input_as_handled()
