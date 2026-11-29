extends "res://tests/launch_tour.gd"
## 첫 전투 안내 (2026-11-24, campaign_hud/first_steps.gd): shown in the first fight of a first run,
## each step frames a real HUD part, a real shot moves the firing step on, the last step closes it
## and it does not come back; 상황 도움말 off or a later fight shows nothing. Captures each step.
const FirstSteps = preload("res://redesign/campaign_hud/first_steps.gd")
var steps_checks := 0
var steps_fails: Array = []

func ok(value: bool, label: String) -> void:
	steps_checks += 1
	if not value:
		steps_fails.append(label)
		print("FAIL: " + label)

func guide() -> Control:
	return host.find_child("FirstSteps", true, false) as Control

func fresh_combat(clears: int = 0):
	var c = Campaign.new()
	c.start("single", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	c.enter(int(first[0].id)); c.sync_combat()
	c.s.clears = clears
	await remount(c)
	return c

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	FirstSteps.in_tests = true
	root.size = Vector2i(1920, 1080)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	host.preferences.set_value("first_steps_done", false)
	host.preferences.set_value("hints", true)
	var c = await fresh_combat()
	var g := guide()
	ok(g != null, "the first fight of a first run shows the guide")
	if g == null: return finish()
	var count: int = g.steps.size()
	ok(count >= 4, "four or five steps: %d" % count)
	var shot := 0
	while is_instance_valid(guide()) and shot < 8:
		g = guide()
		ok(g.target_rect().has_area(), "step %d frames %s" % [g.step + 1, g.steps[g.step].target])
		await capture("first_steps_%d" % (g.step + 1))
		if str(g.steps[g.step].get("advance", "")) == "fire":
			var at := int(c.model.s.turns)
			host.campaign_hud.node("Fire").pressed.emit()
			var waited := Time.get_ticks_msec()
			while host.campaign_hud.busy and Time.get_ticks_msec() - waited < 20000: await process_frame
			await settle()
			ok(int(c.model.s.turns) > at and (not is_instance_valid(guide()) or guide().step > 0), "a real shot moves the firing step on")
		elif g.step == 0:
			# 게임패드 (2026-11-25): A moves a reading step on, the HUD's own selection untouched.
			var selected_before: int = host.campaign_hud.current_budget() if host.campaign_hud.has_method("current_budget") else -1
			for pressed in [true, false]:
				var a := InputEventJoypadButton.new()
				a.button_index = JOY_BUTTON_A
				a.pressed = pressed
				Input.parse_input_event(a)
				await process_frame
			await settle()
			ok(is_instance_valid(guide()) and guide().step == 1, "pad A moves a reading step on")
			ok(selected_before < 0 or host.campaign_hud.current_budget() == selected_before, "pad A on the guide does not change the volley")
		else:
			(g.find_child("FirstStepsNext", true, false) as Button).pressed.emit()
			await settle()
		shot += 1
	await settle()
	ok(not is_instance_valid(guide()) and host.find_child("FirstStepsLayer", true, false) == null and bool(host.preferences.data.first_steps_done), "the last step closes it and it is remembered")
	await fresh_combat()
	ok(guide() == null, "it does not come back")
	host.preferences.set_value("first_steps_done", false)
	host.preferences.set_value("hints", false)
	await fresh_combat()
	ok(guide() == null, "상황 도움말 off shows no guide")
	host.preferences.set_value("hints", true)
	await fresh_combat(1)
	ok(guide() == null, "a later fight shows no guide")
	FirstSteps.in_tests = false
	finish()

func finish() -> void:
	print("FIRST STEPS UI COMPLETE checks=%d failures=%d" % [steps_checks, steps_fails.size()])
	quit(0 if steps_fails.is_empty() else 1)
