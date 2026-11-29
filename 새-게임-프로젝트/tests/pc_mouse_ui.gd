extends "res://tests/launch_tour.gd"
## PC mouse (2026-11-25, Steam first): right-click on a reward card picks it and opens its details
## in one step; left click still only picks. A real first fight is entered and won by the model.
var mouse_checks := 0
var mouse_fails: Array = []

func ok(value: bool, label: String) -> void:
	mouse_checks += 1
	if not value:
		mouse_fails.append(label)
		print("FAIL: " + label)

func click(at: Vector2, button: MouseButton) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		await process_frame
	await settle()

func windows() -> int:
	return host.get_children().filter(func(n): return str(n.scene_file_path).ends_with("common/window.tscn") and not n.is_queued_for_deletion()).size()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1280, 800)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	var c = Campaign.new()
	c.start("burst", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	c.enter(int(first[0].id)); c.sync_combat()
	await remount(c)
	# The fight's end is the model's; the reward screen is the production one.
	c.model.s.phase = "won"
	host._changed()
	await settle()
	var view: Node = host.body.get_node_or_null("CampaignReward")
	ok(view != null, "reward screen opens after the win")
	if view == null: return finish()
	var ids: Array = view.cards.keys()
	ok(ids.size() >= 2, "two or more reward cards (%d)" % ids.size())
	if ids.size() < 2: return finish()
	var first_id := str(view.selected)
	var other := str(ids[1]) if str(ids[0]) == first_id else str(ids[0])
	var card := view.cards[other] as Control
	var before := windows()
	await click(card.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	ok(str(view.selected) == other, "right-click picks the card")
	ok(windows() == before + 1, "right-click opens the card's details window")
	root.get_texture().get_image().save_png(output.path_join("reward_right_click.png"))
	for window in host.get_children().filter(func(n): return str(n.scene_file_path).ends_with("common/window.tscn")): window.queue_free()
	await settle()
	var back := view.cards[first_id] as Control
	await click(back.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	ok(str(view.selected) == first_id and windows() == 0, "left click only picks")
	ok(c.s.phase == "reward", "nothing is claimed by either click")
	finish()

func finish() -> void:
	print("PC MOUSE UI checks=%d failures=%d" % [mouse_checks, mouse_fails.size()])
	quit(0 if mouse_fails.is_empty() else 1)
