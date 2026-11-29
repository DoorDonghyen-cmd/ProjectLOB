extends "res://tests/launch_tour.gd"
## 2026-11-15: capture the live combat detail of the 2구역 압력공 after the follow-up
## preparation rule, from an earned zone-2 entry (QA_ENTRY). QA_TOUR_SIZE as in launch_tour.

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR"); Input.emulate_mouse_from_touch = true
	var size_text := OS.get_environment("QA_TOUR_SIZE")
	if size_text.is_empty(): size_text = "1170x540"
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	var c = Campaign.new()
	check(c.restore(OS.get_environment("QA_ENTRY")), "earned zone-2 entry restores")
	await remount(c)
	await snap("combat_entry")
	var index := -1
	for i in range(c.model.s.enemies.size()):
		if c.model.s.enemies[i].get("species", "") == "pressure_worker": index = i
	check(index >= 0 and int(c.model.s.enemies[index].get("ranged_rearm", 0)) == 10, "pressure worker in the front line carries the 10-action rule")
	host.campaign_hud.inspect_enemy(index); await settle()
	await snap("pressure_worker_detail")
	var text := ""
	for label in host.find_children("*", "Label", true, false):
		if label.is_visible_in_tree(): text += str(label.text) + "\n"
	for node in host.find_children("*", "RichTextLabel", true, false):
		if node.is_visible_in_tree(): text += str(node.text) + "\n"
	check(text.contains(char(0x2060)), "detail keeps Korean words together")
	check(text.replace(char(0x2060), "").contains("다음 발사까지 10행동 준비"), "detail shows the follow-up preparation")
	print("FOUNDRY PRESSURE DETAIL COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
