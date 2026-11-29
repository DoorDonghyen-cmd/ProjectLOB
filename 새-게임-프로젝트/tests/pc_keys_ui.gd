extends "res://tests/launch_tour.gd"
## PC keys in combat (2026-11-24, Steam first): 1–9 and Q/E pick the rounds of the next volley,
## Space fires, C cools, nothing fires under the menu, and the help names the keys.
const Trial = preload("res://redesign/fire_heat_trial.gd")
var key_checks := 0
var key_fails: Array = []

func ok(value: bool, label: String) -> void:
	key_checks += 1
	if not value:
		key_fails.append(label)
		print("FAIL: " + label)

func key(code: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = code; down.keycode = code; down.pressed = true
	Input.parse_input_event(down)
	await process_frame
	var up := InputEventKey.new()
	up.physical_keycode = code; up.keycode = code; up.pressed = false
	Input.parse_input_event(up)
	await process_frame

func idle() -> void:
	var waited := Time.get_ticks_msec()
	while host.campaign_hud != null and host.campaign_hud.busy and Time.get_ticks_msec() - waited < 20000: await process_frame
	await settle()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	var c = Campaign.new()
	c.start("burst", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	c.enter(int(first[0].id)); c.sync_combat()
	await remount(c)
	var hud = host.campaign_hud
	ok(hud != null, "combat HUD mounted")
	if hud == null: return finish()
	var model = hud.model
	if Trial.range_enabled(model.s) and hud.maximum_budget() >= 2:
		await key(KEY_1)
		ok(hud.current_budget() == 1, "1 picks one round: %d" % hud.current_budget())
		await key(KEY_E)
		ok(hud.current_budget() == 2, "E steps up: %d" % hud.current_budget())
		await key(KEY_Q)
		ok(hud.current_budget() == 1, "Q steps down: %d" % hud.current_budget())
		await key(KEY_9)
		ok(hud.current_budget() == hud.maximum_budget(), "9 caps at the most rounds allowed: %d" % hud.current_budget())
	var turns := int(model.s.turns)
	await key(KEY_ESCAPE)
	ok(hud.node("MenuLayer").visible, "Esc opens the menu")
	await key(KEY_SPACE)
	await settle()
	ok(int(model.s.turns) == turns and not hud.busy, "Space does nothing under the menu")
	# Under the menu Space is the GUI's (it may press the focused menu item); Esc backs out of all of it.
	for i in range(3):
		if not (hud.node("MenuLayer").visible or hud.node("Detail").visible): break
		await key(KEY_ESCAPE)
	ok(not hud.node("MenuLayer").visible and not hud.node("Detail").visible, "Esc backs out of the menu")
	# A HUD button other than 사격 holds the focus: Space still fires.
	var cool_focus := hud.node("Cool") as Button
	if cool_focus != null: cool_focus.grab_focus()
	turns = int(model.s.turns)
	await key(KEY_SPACE)
	await idle()
	ok(int(model.s.turns) > turns or str(c.s.phase) != "combat", "Space fires: turns %d → %d" % [turns, int(model.s.turns)])
	if str(c.s.phase) == "combat" and host.campaign_hud != null:
		hud = host.campaign_hud; model = hud.model
		var heat := int(model.s.get("heat", 0))
		var cool := hud.node("Cool") as Button
		if cool != null and not cool.disabled and heat > 0:
			var before := int(model.s.turns)
			await key(KEY_C)
			await idle()
			ok(int(model.s.turns) > before and int(host.campaign_hud.model.s.get("heat", 0)) < heat, "C cools")
		hud.show_help(); await settle()
		var body: String = str(hud.node("DetailBody").text) if hud.node("DetailBody") != null else ""
		var texts := " ".join(host.find_children("*", "Label", true, false).filter(func(l): return (l as Label).is_visible_in_tree()).map(func(l): return (l as Label).text))
		ok((body + texts).replace(char(0x2060), "").contains("Space 사격"), "the help names the keys")
		await capture("pc_keys_help")
	finish()

func finish() -> void:
	print("PC KEYS UI COMPLETE checks=%d failures=%d" % [key_checks, key_fails.size()])
	quit(0 if key_fails.is_empty() else 1)
