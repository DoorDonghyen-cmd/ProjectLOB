extends "res://tests/text_harvest_ui.gd"
const Ammo = preload("res://redesign/content.gd")
## 문구 수집 2차 (2026-11-22): the screens the first pass did not open — title, the common windows,
## preparation and weapon details, combat pop-ups, the encounter, defeat and victory. Overlays are
## harvested without the text of the screen underneath. QA_OUTPUT_DIR/text_harvest_more.txt.
## Not a pass/fail check.

func visible_texts() -> Dictionary:
	await settle()
	var seen: Dictionary = {}
	for node in host.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree(): continue
		var text := ""
		if control is Label: text = (control as Label).text
		elif control is Button: text = (control as Button).text
		elif control is RichTextLabel: text = (control as RichTextLabel).get_parsed_text()
		text = text.strip_edges()
		if not text.is_empty(): seen[text] = true
	return seen

func harvest_over(screen: String, base: Dictionary) -> void:
	var now := await visible_texts()
	lines.append("== %s ==" % screen)
	for text in now:
		if base.has(text): continue
		lines.append("  " + str(text).replace("\n", " ⏎ "))
	lines.append("")

func clear_overlays() -> void:
	if host.has_method("_close_workspace"): host._close_workspace()
	for child in host.get_children():
		if child.has_method("setup") or str(child.name).begins_with("ConsoleDialog") or child.get_class() == "Control" and child.z_index >= 200: child.queue_free()
	await settle()

func fresh_title() -> void:
	if is_instance_valid(host): host.free()
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host)
	await settle()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1280, 800)
	# Title and the common windows.
	await fresh_title()
	await harvest("타이틀")
	var base := await visible_texts()
	for entry in [["설정", "_settings"], ["게임 안내", "_guide"], ["게임 규칙", "_rules"], ["기록실", "_city_archive"]]:
		host.call(entry[1])
		await harvest_over(entry[0], base)
		await clear_overlays()
	# Preparation and each weapon's details.
	host._open_preparation(false)
	await harvest("출발 준비")
	base = await visible_texts()
	for gun in Ammo.GUNS:
		host._weapon_details(str(gun))
		await harvest_over("총기 상세 · " + str(Ammo.GUNS[gun].name), base)
		await clear_overlays()
	# Combat pop-ups.
	var c = new_run()
	var first: Dictionary = c.choices().filter(func(n): return str(n.kind) == "combat")[0]
	c.enter(int(first.id))
	c.s.parts = ["igniter"]; c.s.equipped_parts = ["igniter"]; c._sync_equipped_parts()
	await mount(c)
	host.save_enabled = false
	var hud = host.campaign_hud
	base = await visible_texts()
	hud.select_budget(1, false)
	await tap("SelectedDetail")
	await harvest_over("전투 · 탄 상세", base)
	for entry in [["적 상세", "inspect_enemy", [0]], ["파츠 상세", "show_part", ["igniter"]], ["전투 도움말", "show_help", []], ["원정 현황", "show_route", []], ["보유 탄약", "show_deck", []], ["총기와 빌드", "show_parts", []]]:
		await mount(c)
		host.save_enabled = false
		base = await visible_texts()
		host.campaign_hud.callv(str(entry[1]), entry[2])
		await harvest_over("전투 · " + str(entry[0]), base)
	# Encounter: the first region has no 조우 room on the current map; the second does.
	c = new_run()
	c.s.region = 1
	var rooms: Array = c.current_nodes().filter(func(n): return str(n.kind) == "event")
	if not rooms.is_empty():
		walk_to(c, rooms[0])
		c.s.credits = 60
		await mount(c)
		await harvest("조우")
	else:
		lines.append("== 조우 == (no room on this map)")
	# Defeat.
	c = new_run()
	first = c.choices().filter(func(n): return str(n.kind) == "combat")[0]
	c.enter(int(first.id))
	c.s.phase = "lost"; c.model.s.phase = "lost"; c.model.s.loss_reason = "contact"
	await mount(c)
	await harvest("패배 결과")
	# Victory (the first win: homecoming scenes, then results).
	c = new_run()
	c.begin_ascension()
	c.s.departure_step = 3
	c.s.phase = "won"; c.s.restoration_done = true
	c.settle(true)
	await mount(c)
	for step in range(4):
		await harvest("승리 · %d" % (step + 1))
		var next := host.find_child("story_results", true, false) as Button
		if next == null or not next.is_visible_in_tree(): break
		await tap("story_results")
	FileAccess.open(output.path_join("text_harvest_more.txt"), FileAccess.WRITE).store_string("\n".join(lines))
	print("TEXT HARVEST MORE lines=%d" % lines.size())
	quit(0)
