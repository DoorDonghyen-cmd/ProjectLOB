extends "res://tests/campaign_magazine_ui.gd"

const Trial = preload("res://redesign/samples/wreckage_trial_data.gd")

func exercise_campaign() -> void:
	root.size = Vector2i(1008, 454)
	var campaign := Campaign.new()
	campaign.start("single", 17, 0, "balanced", Trial.Data.RouteMap.VERSION, "carrier", true)
	campaign.s.visited = Trial.Setup.path_to(campaign.current_nodes(), func(room): return room.kind == "boss")
	campaign.s.region = 1
	var rooms := campaign.choices().filter(func(room): return room.kind == "combat")
	if not check(not rooms.is_empty() and campaign.enter(int(rooms[0].id)), "enter the foundry through the production map"): return
	var state: Dictionary = campaign.model.s
	var index: int = state.enemies.find_custom(func(enemy): return enemy.get("wreckage", 0) == -1)
	if not check(index >= 0, "seed 17 arms a live mold worker through the campaign"): return
	var mold: Dictionary = state.enemies[index]
	mold.hp = 1
	mold.distance = 12
	await mount(campaign)
	host.save_enabled = false
	var hud = host.campaign_hud
	hud.select_budget(1, false)
	await tap("Fire")
	check(int(hud.board.enemies[index].get("wreckage", 0)) == 2 and hud.combo_label.text.contains("잔해"), "a normal encounter shows the spawned cover and next hit")
	await capture("campaign_wreckage_1008")

func exercise(extent: Vector2i) -> void:
	root.size = extent
	var campaign := Trial.make()
	if not check(campaign != null, "enter foundry trial"): return
	await mount(campaign)
	host.save_enabled = false
	var hud = host.campaign_hud
	var board = hud.board
	var tag := str(extent.x)
	check(board.get_script().resource_path.ends_with("/foundry_view.gd"), "uses live foundry campaign HUD")
	await capture("standing_" + tag)
	hud.select_budget(1, false)
	await tap("Fire")
	check(board.enemies[0].wreckage == 2 and hud.combo_label.text.contains("잔해") and board.target == 0, "real shot leaves visible wreckage and forecasts its next hit")
	var wreck_rect: Rect2 = board._wreckage_rect(0)
	check(is_equal_approx(wreck_rect.end.y, board.enemy_feet(0).y) and wreck_rect.has_point(board._wreckage_point(0)), "sprite and bullet impact share the registered wreck position")
	var rear_hp := int(board.enemies[1].hp)
	await capture("wreckage_" + tag)
	hud.select_budget(1, false)
	await tap("Fire")
	check(board.enemies[0].wreckage == 1 and board.enemies[1].hp == rear_hp, "normal round chips cover")
	await capture("chipped_" + tag)
	hud.select_budget(1, false)
	await tap("Fire")
	check(board.enemies[0].wreckage == 0 and board.enemies[1].hp == rear_hp, "piercing round removes cover")
	await capture("cleared_" + tag)
	hud.select_budget(1, false)
	await tap("Fire")
	check(campaign.model.s.enemies[1].hp < rear_hp, "next cartridge reaches exposed target")
	if is_instance_valid(hud):
		check(not hud.combo_label.text.contains("잔해"), "no stale cover in the next prediction")
		hud_bounds()

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\", "/").contains("/qa_runtime/wreckage_trial/"): quit(2); return
	Input.emulate_mouse_from_touch = true
	root.content_scale_size = Vector2i.ZERO
	root.content_scale_factor = 1
	await exercise(Vector2i(1280, 800))
	await exercise(Vector2i(1008, 454))
	await exercise_campaign()
	if is_instance_valid(host): host.free()
	print("WRECKAGE UI COMPLETE checks=%d failures=%d" % [checks, failures.size()]); quit(0 if failures.is_empty() else 1)
