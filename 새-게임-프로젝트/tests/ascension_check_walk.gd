extends "res://tests/launch_tour.gd"
## Walks the prepared 승천 reading-check save (tests/ascension_check_setup.gd) through the real
## screens and captures what the person will see: title → 정상 제어실 → 귀환 → the gloves scene →
## results → 새 원정 → 출발 장비 with 승천 1. Confirms the kit before a person uses it.

func press(key: String) -> bool:
	var button := host.find_child(key, true, false) as Button
	if button == null or not button.is_visible_in_tree() or button.disabled: return false
	button.pressed.emit(); await settle(); await settle()
	return true

func shown() -> String:
	var text := ""
	for node in host.find_children("*", "Label", true, false) + host.find_children("*", "Button", true, false):
		if node.is_visible_in_tree(): text += str(node.text) + "\n"
	return text.replace(char(0x2060), "")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/ascension_check_20261116/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	var size_text := OS.get_environment("QA_TOUR_SIZE")
	if size_text.is_empty(): size_text = "1170x540"
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle(); await settle()
	await snap("title")
	check(shown().contains("정상 제어실로"), "title resumes at the summit")
	check(await press("resume"), "resume")
	await snap("summit")
	check(await press("story_restore"), "restore supply")
	await snap("homecoming")
	check(shown().contains("돌아갈 곳에 불이 켜졌다") and shown().contains("다음"), "first-win homecoming, then 다음")
	check(await press("story_results"), "to the gloves scene")
	await snap("gloves")
	check(shown().contains("제어반 손잡이에 장갑이 걸렸다."), "the gloves scene")
	check(await press("story_results"), "to the results")
	await snap("results")
	check(shown().contains("승천 1 해금"), "results unlock 승천 1")
	check(await press("NewRun"), "새 원정")
	await snap("prepare")
	var key := host.find_child("ascension_select", true, false) as Button
	check(key != null and key.is_visible_in_tree(), "the 승천 key appears after the first win")
	check(shown().contains("승천 1"), "the winning gun (래칫) carries 승천 1")
	host.find_child("weapon_select_burst", true, false).pressed.emit(); await settle()
	await snap("prepare_ratchet")
	check(key.text.begins_with("승천 1"), "picking 래칫 selects its 승천 1")
	print("ASCENSION CHECK WALK COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
