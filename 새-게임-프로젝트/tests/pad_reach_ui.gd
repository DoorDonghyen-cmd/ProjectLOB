extends "res://tests/launch_tour.gd"
## Gamepad reach (2026-11-25, Steam Deck readiness). With Godot's default pad bindings:
## - the map and the reward screen open with nothing focused; the first d-pad press focuses the
##   chosen place / card (before, the pad did nothing there);
## - an open 빌드 작업실 keeps d-pad focus inside it (before, a direction walked onto the map's
##   메뉴 behind it), and the d-pad still moves between its controls;
## - A presses the focused control.
## Uses the earned map state with five equipped and four stored parts (QA_BUILD_DIR).
var pad_checks := 0
var pad_fails: Array = []

func ok(value: bool, label: String) -> void:
	pad_checks += 1
	if not value:
		pad_fails.append(label)
		print("FAIL: " + label)

func pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
	await settle()

func focus() -> Control:
	return root.gui_get_focus_owner()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	var c = Campaign.new()
	ok(c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_BUILD_DIR").path_join("entry_single_17_r5.json")))), "earned map state restores")
	await mount(c)
	if focus() != null: focus().release_focus()
	ok(focus() == null, "map opens with nothing focused")
	await pad(JOY_BUTTON_DPAD_DOWN)
	var place := focus()
	ok(place != null and (str(place.name).begins_with("map_node_") or str(place.name).begins_with("city_enter_")), "first d-pad press focuses the chosen place (%s)" % (str(place.name) if place != null else "-"))
	# 빌드 작업실: twenty presses in every direction never leave it.
	await tap("city_deck")
	var overlay: Control = host.workspace_overlay
	ok(is_instance_valid(overlay), "build workshop opens")
	var seen: Dictionary = {}
	var escaped := false
	for button in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]:
		await pad(button)
		var owner := focus()
		if owner == null: continue
		seen[str(owner.name)] = true
		if not overlay.is_ancestor_of(owner):
			escaped = true
			print("ESCAPED to ", owner.name)
	ok(not escaped, "d-pad focus never leaves the open workshop")
	ok(seen.size() >= 4, "d-pad moves between the workshop's controls (%d visited: %s)" % [seen.size(), ", ".join(seen.keys())])
	# A presses: a stored part row selects it.
	var stored := overlay.find_children("Stored_*", "Button", true, false).filter(func(b): return (b as Control).is_visible_in_tree())
	if ok_has(stored, "stored parts listed"):
		var row := stored.back() as Control
		row.grab_focus()
		await pad(JOY_BUTTON_A)
		var mounts: Array = overlay.find_children("*", "", true, false).filter(func(n): return "selected_id" in n and "outgoing" in n)
		var wanted := str(row.name).trim_prefix("Stored_")
		ok(not mounts.is_empty() and str(mounts[0].selected_id) == wanted, "A on a stored part chooses it (%s)" % wanted)
	root.get_texture().get_image().save_png(output.path_join("pad_workshop.png"))
	# B goes back: the workshop closes to the map.
	await pad(JOY_BUTTON_B)
	ok(not is_instance_valid(host.workspace_overlay), "B closes the workshop")
	if is_instance_valid(host.workspace_overlay): host._close_workspace()
	await settle()
	# Reward: nothing focused at open, the d-pad reaches the cards.
	var fight = Campaign.new()
	fight.start("burst", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while fight.departure_pending(): fight.advance_departure(false)
	var first: Array = fight.choices().filter(func(n): return str(n.kind) == "combat")
	fight.enter(int(first[0].id)); fight.sync_combat()
	await remount(fight)
	# Combat pad: LB/RB step the volley, B opens and closes the menu, X fires once, a held trigger
	# fires only once per pull.
	var hud = host.campaign_hud
	ok(hud != null, "combat HUD mounted")
	if hud != null:
		await idle(hud)
		if Trial.range_enabled(fight.model.s) and hud.maximum_budget() >= 2:
			var start_budget: int = hud.current_budget()
			await pad(JOY_BUTTON_RIGHT_SHOULDER)
			ok(hud.current_budget() == mini(start_budget + 1, hud.maximum_budget()), "RB adds a round to the volley (%d → %d)" % [start_budget, hud.current_budget()])
			var raised: int = hud.current_budget()
			await pad(JOY_BUTTON_LEFT_SHOULDER)
			ok(hud.current_budget() == maxi(1, raised - 1), "LB takes one round off (%d → %d)" % [raised, hud.current_budget()])
		await pad(JOY_BUTTON_B)
		ok(hud.node("MenuLayer").visible, "B opens the combat menu")
		var turns := int(fight.model.s.turns)
		await pad(JOY_BUTTON_X)
		await idle(hud)
		ok(int(fight.model.s.turns) == turns, "X does nothing under the menu")
		await pad(JOY_BUTTON_B)
		ok(not hud.node("MenuLayer").visible, "B closes the menu again")
		var shots := int(fight.model.s.shots)
		await pad(JOY_BUTTON_X)
		await idle(hud)
		ok(int(fight.model.s.shots) > shots, "X fires the volley (%d → %d shots)" % [shots, int(fight.model.s.shots)])
		if fight.s.phase == "combat":
			shots = int(fight.model.s.shots)
			for value in [1.0, 0.9, 1.0]:
				var pull := InputEventJoypadMotion.new()
				pull.axis = JOY_AXIS_TRIGGER_RIGHT
				pull.axis_value = value
				Input.parse_input_event(pull)
				await process_frame
				await idle(hud)
			var after_pull := int(fight.model.s.shots)
			ok(after_pull > shots, "RT fires (%d → %d)" % [shots, after_pull])
			var release := InputEventJoypadMotion.new()
			release.axis = JOY_AXIS_TRIGGER_RIGHT
			release.axis_value = 0.0
			Input.parse_input_event(release)
			await idle(hud)
			ok(int(fight.model.s.shots) == after_pull, "a held trigger fires once per pull")
	fight.model.s.phase = "won"
	host._changed()
	await settle()
	if focus() != null: focus().release_focus()
	await pad(JOY_BUTTON_DPAD_RIGHT)
	var card := focus()
	ok(card != null and str(card.name).begins_with("city_reward_"), "first d-pad press on the reward screen focuses a card (%s)" % (str(card.name) if card != null else "-"))
	await pad(JOY_BUTTON_DPAD_RIGHT)
	ok(focus() != null and focus() != card, "the d-pad then moves between the cards")
	var view: Node = host.body.get_node_or_null("CampaignReward")
	var target := focus()
	await pad(JOY_BUTTON_A)
	ok(view != null and target != null and str(view.selected) != "" and str(target.name).ends_with(str(view.selected)), "A picks the focused card (%s)" % (str(view.selected) if view != null else "-"))
	print("PAD REACH UI checks=%d failures=%d" % [pad_checks, pad_fails.size()])
	quit(0 if pad_fails.is_empty() else 1)

const Trial = preload("res://redesign/fire_heat_trial.gd")

func idle(hud) -> void:
	var waited := Time.get_ticks_msec()
	while is_instance_valid(hud) and hud.busy and Time.get_ticks_msec() - waited < 20000: await process_frame
	await settle()

func ok_has(items: Array, label: String) -> bool:
	ok(not items.is_empty(), label)
	return not items.is_empty()
