extends "res://tests/supply_live_ui.gd"
const Live = preload("res://redesign/live_campaign.gd")
const FILES := ["r1_n301", "r2_n10101", "r3_n20101", "r4_n30101", "r5_n40101"]
const FAMILIES := ["slum", "foundry", "garden", "noble", "central"]
var measurements: Array = []

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/pressure_art_20261119/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	for viewport in [Vector2i(1280, 800), Vector2i(844, 390)]:
		root.size = viewport
		for region in range(5):
			var c := Live.new()
			var path := "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/burst_17/combat_burst_17_%s.json" % FILES[region]
			if not check(c.restore(path), "earned ranged encounter restores " + FILES[region]): continue
			for step in range(3):
				if not c.model.Ranged.active(c.model.s).is_empty(): break
				if not check(c.model.reload_magazine(), "legal reload prepares the launcher"): break
				c.sync_combat()
			var active: Array = c.model.Ranged.active(c.model.s)
			if not check(c.s.phase == "combat" and not active.is_empty(), "real encounter launches pressure"): continue
			await mount(c)
			var board = host.campaign_hud.board
			board.set_process(false)
			await settle()
			var model_before: String = c.model.serialized_state()
			var projectile: Dictionary = active.back()
			var source: int = projectile.source
			var point: Vector2 = board.enemy_position(c.model.Ranged.target_id(projectile))
			var bounds: Rect2 = board.actor_pick_rect(source)
			var shape: Vector2 = board.projectile_size(projectile)
			check(board.projectile_profile(projectile).id == FAMILIES[region], "actual launcher selects its own visual family")
			var texture: Texture2D = board.PressureArt.display_texture(board.projectile_profile(projectile), shape)
			var pixel_scale := shape / texture.get_size()
			check(pixel_scale.x == pixel_scale.y and pixel_scale.x == floorf(pixel_scale.x) and pixel_scale.x >= 1, "actual sprite uses a uniform integer pixel scale")
			var pick: Rect2 = board.projectile_pick_rect(projectile)
			check(pick.size.x >= 48 and pick.size.y >= 48 and pick.has_point(point + Vector2(20, 0)), "small projectile retains a full touch target")
			check(not board.has_method("projectile_label_rect"), "no permanent projectile nameplate remains")
			var entry := {"region": region + 1, "viewport": [viewport.x, viewport.y],
				"source": c.model.s.enemies[source].name, "projectile": projectile.duplicate(true),
				"source_distance": c.model.s.enemies[source].distance,
				"source_bounds": [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y],
				"point": [point.x, point.y], "shape": [shape.x, shape.y], "family": board.projectile_profile(projectile).id,
				"front_gap": bounds.position.x - point.x - shape.x * 0.5}
			measurements.append(entry)
			if OS.get_environment("QA_PRESSURE_CAPTURE_BEFORE") != "1":
				check(point.x + shape.x * 0.5 <= bounds.position.x, "pressure body is wholly in front of launcher")
				check(point.y >= bounds.position.y and point.y <= bounds.end.y, "pressure launches at the source body height")
			await capture("region%d_%dx%d" % [region + 1, viewport.x, viewport.y])
			if OS.get_environment("QA_PRESSURE_CAPTURE_BEFORE") != "1":
				var saved_hp: int = board.enemies[source].hp
				board.enemies[source].hp = 0
				check(board.enemy_position(c.model.Ranged.target_id(projectile)) == point, "source death cannot move an in-flight projectile")
				board.enemies[source].hp = saved_hp
				var visual: Dictionary = board._visual_entity(c.model.Ranged.target_id(projectile))
				var saved_distance: float = visual.distance
				visual.distance = 0
				var reached: Vector2 = board.enemy_position(c.model.Ranged.target_id(projectile))
				check(reached == Vector2(board._distance_x(0), board.player_muzzle().y).round(), "visual converges to the existing player impact location")
				visual.distance = saved_distance
				check(board._get_tooltip(point).begins_with("발사체") and not board._get_tooltip(point).contains("압력탄"), "inspection uses the generic projectile name")
				check(c.model.serialized_state() == model_before, "drawing and geometry checks do not mutate combat")
				var distance_before: float = board.enemies[source].distance
				board.enemies[source].distance = 6
				visual.distance = 6
				board.pressure_origins.clear()
				board.pressure_launch_distances[int(projectile.uid)] = 6.0
				var close_point: Vector2 = board.enemy_position(c.model.Ranged.target_id(projectile))
				check(close_point.x + shape.x * 0.5 <= board.actor_pick_rect(source).position.x, "a close-range launch also starts wholly in front")
				board.enemies[source].distance = distance_before
				board.pressure_origins.clear()
				board.pressure_launch_distances.clear()
				board.sync(c.model.s)
				check(board.enemy_position(c.model.Ranged.target_id(projectile)) == point, "action history restores the same launch geometry")
				var screen_point: Vector2 = board.get_global_transform_with_canvas() * point
				var image := root.get_texture().get_image()
				var crop := Rect2i(Vector2i(screen_point) - Vector2i(90, 65), Vector2i(340, 140)).intersection(Rect2i(Vector2i.ZERO, root.size))
				var detail := image.get_region(crop)
				detail.resize(detail.get_width() * 2, detail.get_height() * 2, Image.INTERPOLATE_NEAREST)
				detail.save_png(output.path_join("detail_region%d_%dx%d.png" % [region + 1, viewport.x, viewport.y]))
				if region == 0:
					var screen: Vector2 = board.get_global_transform_with_canvas() * point
					for pressed in [true, false]:
						if viewport.x < 1000:
							var event := InputEventScreenTouch.new()
							event.pressed = pressed; event.index = 0; event.position = screen
							root.push_input(event, true)
						else:
							var event := InputEventMouseButton.new()
							event.pressed = pressed; event.button_index = MOUSE_BUTTON_LEFT; event.position = screen
							root.push_input(event, true)
						await process_frame
					await settle()
					check(host.campaign_hud.node("Detail").visible and host.campaign_hud.node("DetailTitle").text == "발사체", "clicking the small bullet opens its real detail window")
					await capture("projectile_details_%dx%d" % [viewport.x, viewport.y])
					host.campaign_hud.close_detail()
				# One legal reload moves the shell away from its source;
				# these captures show the actual in-flight scale, not a painted mockup.
				check(c.model.reload_magazine(), "legal reload advances the live projectile")
				c.sync_combat()
				await mount(c)
				await capture("flight_region%d_%dx%d" % [region + 1, viewport.x, viewport.y])
				var flying: Array = c.model.Ranged.active(c.model.s)
				if not flying.is_empty():
					save_detail(host.campaign_hud.board, flying.back(), "flight_detail_region%d_%dx%d" % [region + 1, viewport.x, viewport.y])
				if viewport.x == 1280:
					await capture_interception(c, region)
	if OS.get_environment("QA_PRESSURE_CAPTURE_BEFORE") != "1":
		# The live Reload control drives the existing presentation, including
		# its actual launch event and authored firing pose.
		root.size = Vector2i(1280, 800)
		var animated := Live.new()
		check(animated.restore("res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/burst_17/combat_burst_17_r2_n10101.json"), "animation source restores")
		await mount(animated)
		host.presentation_speed = 0.03
		host.campaign_hud.board.speed_scale = 0.03
		await tap("Reload")
		for frame in range(120):
			if not host.campaign_hud.board.projectiles.is_empty(): break
			await process_frame
		await settle()
		var board = host.campaign_hud.board
		check(not board.projectiles.is_empty(), "live reload animation displays the real pressure launch")
		if not board.projectiles.is_empty():
			var p: Dictionary = board.projectiles.back()
			var point: Vector2 = board.enemy_position(animated.model.Ranged.target_id(p))
			check(point.x + board.projectile_size(p).x * 0.5 <= board.actor_pick_rect(int(p.source)).position.x, "animated launch stays outside the firing pose")
			await capture("animated_launch_1280x800")
		# Two simultaneously live projectiles use their own stable UID origins.
		var salvo := Live.new()
		check(salvo.restore("res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/burst_17/combat_burst_17_r1_n802.json"), "real two-shot boss restores")
		for step in range(8):
			if salvo.model.Ranged.active(salvo.model.s).size() >= 2: break
			if not salvo.model.reload_magazine(): break
			salvo.sync_combat()
		check(salvo.model.Ranged.active(salvo.model.s).size() == 2, "real boss launches two concurrent projectiles")
		if salvo.model.Ranged.active(salvo.model.s).size() == 2:
			await mount(salvo)
			board = host.campaign_hud.board
			var boxes: Array = []
			for p in salvo.model.Ranged.active(salvo.model.s):
				var point: Vector2 = board.enemy_position(salvo.model.Ranged.target_id(p))
				var shape: Vector2 = board.projectile_size(p)
				check(point.x + shape.x * 0.5 <= board.actor_pick_rect(int(p.source)).position.x, "both salvo bodies remain in front")
				check(board.projectile_profile(p).id == "foundry", "large first-region boss uses industrial shells rather than human bullets")
				boxes.append(Rect2(point - shape * 0.5, shape))
			check(not boxes[0].intersects(boxes[1]), "two live projectile bodies remain distinct")
			await capture("two_projectiles_1280x800")
	if is_instance_valid(host): host.queue_free()
	await settle()
	FileAccess.open(output.path_join("audit.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures, "measurements": measurements}, "  "))
	print("PRESSURE ART UI checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)

func capture_interception(c, region: int) -> void:
	# Controlled near-impact fixture, retaining the earned gun/deck/parts.
	var active: Array = c.model.Ranged.active(c.model.s)
	if not check(not active.is_empty(), "moving projectile remains active"): return
	var projectile: Dictionary = active.back()
	projectile.distance = 6
	c.model.s.fire_heat_trial.rounds = 1
	c.sync_combat()
	await mount(c)
	var board = host.campaign_hud.board
	host.presentation_speed = 0.6; board.speed_scale = 0.6
	await tap("Fire")
	var captured := false
	for frame in range(360):
		if board.Ranged.is_projectile(board.float_target) and board.pulse > 0.12 and board.pulse < 0.65:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output.path_join("intercept_region%d_1280x800.png" % [region + 1]))
			save_detail(board, projectile, "intercept_detail_region%d_1280x800" % [region + 1])
			captured = true
			break
		await process_frame

	check(captured, "real fire animation shows the material-specific interception")
	# Finish presentation before freeing its actual scene on the next mount.
	for frame in range(900):
		if not host.busy: break
		await process_frame

func save_detail(board, projectile: Dictionary, label: String) -> void:
	var point: Vector2 = board.get_global_transform_with_canvas() * board.enemy_position(board.Ranged.target_id(projectile))
	var image := root.get_texture().get_image()
	var bounds := Rect2i(Vector2i(point) - Vector2i(80, 60), Vector2i(300, 140)).intersection(Rect2i(Vector2i.ZERO, root.size))
	var detail := image.get_region(bounds)
	detail.resize(detail.get_width() * 2, detail.get_height() * 2, Image.INTERPOLATE_NEAREST)
	detail.save_png(output.path_join(label + ".png"))
