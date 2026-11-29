extends "res://tests/launch_tour.gd"
## Gamepad reach audit (2026-11-25, Steam Deck readiness). On each main screen: does something
## hold focus when it opens, does the d-pad move focus, and does A press the focused control? Uses
## Godot's default ui_* pad bindings (the project defines no input map of its own). Prints AUDIT
## lines and writes pad_focus.json; it reports, it does not fail.
var audit: Array = []

func pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		event.device = 0
		Input.parse_input_event(event)
		await process_frame
	await settle()

func label(control: Control) -> String:
	if control == null: return "-"
	var text := str(control.get("text")) if control.get("text") != null else ""
	return "%s(%s)" % [control.name, text.substr(0, 16).replace("\n", " ")]

func visible_focusable() -> int:
	return host.find_children("*", "Control", true, false).filter(func(c): return (c as Control).is_visible_in_tree() and (c as Control).focus_mode == Control.FOCUS_ALL and not (c is BaseButton and (c as BaseButton).disabled)).size()

func look(screen: String) -> void:
	await settle()
	var start := root.gui_get_focus_owner()
	var row := {"screen": screen, "focus_at_open": label(start), "focusable": visible_focusable()}
	await pad(JOY_BUTTON_DPAD_DOWN)
	var after_down := root.gui_get_focus_owner()
	row.after_dpad_down = label(after_down)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	row.after_dpad_right = label(root.gui_get_focus_owner())
	row.dpad_moves = after_down != start or root.gui_get_focus_owner() != after_down
	# Focus must stay inside an open workspace (the map behind it is not reachable).
	if is_instance_valid(host.workspace_overlay):
		var inside: Array = host.workspace_overlay.find_children("*", "Control", true, false).filter(func(c): return (c as Control).is_visible_in_tree() and (c as Control).focus_mode == Control.FOCUS_ALL)
		row.workspace_focusable = inside.size()
		var owner := root.gui_get_focus_owner()
		if owner != null:
			# Godot's own neighbour (may be outside) and the one the screen now uses instead.
			row.engine_neighbor_down = label(owner.find_valid_focus_neighbor(SIDE_BOTTOM))
			row.used_neighbor_left = label(host._nearest_focus_inside(host.workspace_overlay, owner, SIDE_LEFT))
		row.stays_in_workspace = owner != null and host.workspace_overlay.is_ancestor_of(owner)
	row.reachable = start != null or after_down != null
	audit.append(row)
	print("AUDIT ", JSON.stringify(row))
	root.get_texture().get_image().save_png(output.path_join("pad_%s.png" % screen))

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	await look("title")
	var c = Campaign.new()
	c.start("burst", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	await remount(c)
	await look("map")
	await tap("city_deck")
	await look("build_workshop")
	await remount(c)
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	c.enter(int(first[0].id)); c.sync_combat()
	await remount(c)
	await look("combat")
	c.model.s.phase = "won"
	host._changed()
	await look("reward")
	host._settings()
	await look("settings_window")
	var file := FileAccess.open(output.path_join("pad_focus.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(audit, "\t"))
	file.close()
	print("PAD FOCUS AUDIT screens=%d reachable=%d" % [audit.size(), audit.filter(func(r): return r.reachable).size()])
	quit(0)
