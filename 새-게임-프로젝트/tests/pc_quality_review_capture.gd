extends "res://tests/launch_tour.gd"
## Read-only presentation audit. Natural opening; shop/workbench are controlled display fixtures.
const CurrentRun = preload("res://redesign/live_campaign.gd")
const WorkbenchFixture = preload("res://tests/ammo_growth_fixture.gd")
const DisplayOptions = preload("res://redesign/display_settings.gd")

func fresh_run():
	var c = CurrentRun.new()
	c.draw_seed_for_replay = func(): return "241124"
	c.start("single", 17, 0, "balanced", CurrentRun.Content.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(true)
	return c

func controlled_shop():
	var c = fresh_run()
	var rooms: Array = c.current_nodes()
	var target: Dictionary = rooms.filter(func(n): return str(n.kind) == "shop")[0]
	var walk: Dictionary = rooms.filter(func(n): return n.next.has(target.id))[0]
	var path: Array = [walk.id]
	while int(walk.floor) > 1:
		walk = rooms.filter(func(n): return n.next.has(walk.id))[0]
		path.push_front(walk.id)
	c.s.node = path.back(); c.s.floor = int(target.floor) - 1; c.s.visited = path
	c.enter(int(target.id)); c.s.credits = 120
	for id in ["third_striker"]:
		if not c.s.parts.has(id): c.s.parts.append(id)
	c.normalize_for_save()
	return c

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	var prefs = preload("res://redesign/preferences.gd").new()
	prefs.data.window_mode = "windowed"
	prefs.data.window_size = "1920x1080"
	prefs.save_preferences()
	DisplayOptions.in_tests = true
	root.size = Vector2i(1920,1080)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	await snap("title")
	host._settings(); await settle(); await snap("settings")
	var settings: Node = host.find_child("SettingsDialog", true, false)
	if settings != null: settings.get_meta("dialog").close()
	await settle()
	host._to_menu(); await settle()
	host._open_preparation(false); await settle(); await snap("prepare")
	var c = fresh_run()
	await remount(c); await snap("map")
	host.city_ui.deck(); await settle(); await snap("build_empty")
	host._close_workspace(); await settle()
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	c.enter(int(first[0].id)); await remount(c); await snap("combat")
	var won: bool = await solve_and_win(c)
	print("NATURAL_OPENING_SOLVED ",won," phase=",c.s.phase)
	await remount(c); await snap("first_result")
	var shop = controlled_shop()
	await remount(shop); await snap("shop_controlled")
	host.city_ui.deck(); await settle(); await snap("build_owned_controlled")
	host._close_workspace(); await settle()
	var forge = WorkbenchFixture.make("single")
	await remount(forge); await snap("forge_controlled")
	print("PC_QUALITY_CAPTURE_COMPLETE captures=",order.size())
	quit(0)
