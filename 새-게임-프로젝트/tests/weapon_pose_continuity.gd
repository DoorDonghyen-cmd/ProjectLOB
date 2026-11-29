extends SceneTree
## Native art review using the production actor, combat scale and all registered outfits/guns.
const Actor = preload("res://redesign/weapon_actor.gd")
const Content = preload("res://redesign/content.gd")
const Screen = preload("res://redesign/screen.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
const ACTIONS = ["idle", "aim", "recoil", "reload_open", "reload_seat", "cooling"]
var output := ""
var rows: Array = []

class Gallery extends Node2D:
	var pictures: Array = []
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 1920, 2100), Color("273235"))
		for item in pictures:
			var corner: Vector2 = Vector2(item.column * 320, item.row * 296)
			draw_texture_rect(item.texture, Rect2(corner, Vector2(320, 213)), false)
			draw_string(FONT, corner + Vector2(10, 236), item.title, HORIZONTAL_ALIGNMENT_LEFT, 310, 16, Color("dfd7bf"))
			draw_string(FONT, corner + Vector2(10, 258), item.note, HORIZONTAL_ALIGNMENT_LEFT, 310, 16, Color("aeb7b1"))

func _initialize() -> void: run.call_deferred()

func render_actor(actor, viewport: SubViewport) -> Image:
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	actor._refresh_weapon_layer()
	actor.queue_redraw()
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

func comparison() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 888)
	root.add_child(viewport)
	var gallery := Gallery.new()
	gallery.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	viewport.add_child(gallery)
	var row := 0
	for gun in ["single", "deadbolt", "amplifier"]:
		var col := 0
		for action in ["idle", "cooling", "aim"]:
			for stage in ["before", "after"]:
				var path := ProjectSettings.globalize_path("res://../qa_runtime/weapon_pose_continuity_20261124/%s_poses_1920x1080/carrier_%s_%s.png" % [stage, gun, action])
				gallery.pictures.append({"texture": ImageTexture.create_from_image(Image.load_from_file(path)), "row": row, "column": col, "title": Content.GUNS[gun].name + " / " + action, "note": "이전" if stage == "before" else "수정"})
				col += 1
		row += 1
	gallery.queue_redraw()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png(output.path_join("comparison.png"))
	print("WEAPON POSE COMPARISON COMPLETE")

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/weapon_pose_continuity_20261124/"): quit(2); return
	if OS.get_environment("QA_POSE_COMPARE") == "1":
		await comparison()
		quit(); return
	var vp = load("res://redesign/weapon_actor.tscn").instantiate()
	root.add_child(vp)
	var actor = vp.get_node("Actor")
	actor.combat_pose = true
	actor.weapon_size_multiplier = Screen.COMBAT_WEAPON_SCALE
	var gallery_vp := SubViewport.new()
	gallery_vp.size = Vector2i(1920, 2072)
	gallery_vp.handle_input_locally = false
	root.add_child(gallery_vp)
	var gallery := Gallery.new()
	gallery.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	gallery_vp.add_child(gallery)
	for outfit in Content.OUTFITS:
		actor.set_outfit(outfit)
		gallery.pictures.clear()
		var row := 0
		for gun in Content.GUNS:
			var col := 0
			for action in ACTIONS:
				actor.configure(gun, action, 1.0 if action == "recoil" else 0.0, 0.35 if action == "reload_open" else 0.75 if action == "reload_seat" else -1.0, 0.8 if action == "cooling" else 0.0)
				var image: Image = await render_actor(actor, vp)
				var frame: Dictionary = Actor.frame_for(outfit, gun, actor._art_action())
				var transform: Transform2D = actor.registered_transform()
				var grip: Vector2 = Actor.FOOT + (frame.grip - frame.foot) * float(frame.scale)
				var rear_error: float = grip.distance_to(transform * Actor.WEAPONS[gun].grip)
				var front_error := -1.0
				if frame.has("support"):
					front_error = (Actor.FOOT + (frame.support - frame.foot) * float(frame.scale)).distance_to(transform * Actor.WEAPONS[gun].support)
				var used := image.get_used_rect()
				rows.append({"outfit": outfit, "gun": gun, "action": action, "body_action": actor._art_action(), "rear_error": rear_error, "front_error": front_error, "angle": rad_to_deg(transform.get_rotation()), "bounds": str(used), "muzzle": str(transform * Actor.WEAPONS[gun].muzzle)})
				gallery.pictures.append({"texture": ImageTexture.create_from_image(image), "row": row, "column": col, "title": Content.GUNS[gun].name + " / " + action, "note": "grip %.1f / front %.1f" % [rear_error, front_error]})
				if outfit in ["work", "carrier"]: image.save_png(output.path_join(outfit + "_" + gun + "_" + action + ".png"))
				col += 1
			row += 1
		gallery.queue_redraw()
		gallery_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		for i in range(3): await process_frame
		await RenderingServer.frame_post_draw
		gallery_vp.get_texture().get_image().save_png(output.path_join("poses_" + outfit + ".png"))
	FileAccess.open(output.path_join("poses.json"), FileAccess.WRITE).store_string(JSON.stringify({"combat_scale": Screen.COMBAT_WEAPON_SCALE, "rows": rows}, "  "))
	print("WEAPON POSE CONTINUITY COMPLETE rows=%d" % rows.size())
	quit()
