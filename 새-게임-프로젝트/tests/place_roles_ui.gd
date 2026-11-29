extends "res://tests/launch_tour.gd"
## Place roles on the live 공방 screen (2026-11-19): a new run (map version 5) at the workshop
## before the boss, with an upgradable part and a drive. The 파츠 개조 and 구동 성장 tabs sit on
## screen with the four old ones, 파츠 개조 lists the part and applies it as the free work, and
## 구동 성장 previews the step. After the free work the 공방 stays open for paid extra works
## (20 Cr, then 35 Cr; 2026-11-19). 844×390 and 1170×540.
const Data = preload("res://redesign/campaign_content.gd")

func control(id: String) -> Control:
	return host.find_child(id, true, false) as Control

func press(id: String) -> void:
	var button := control(id) as Button
	if check(button != null and button.is_visible_in_tree() and not button.disabled, id + " can be pressed"):
		button.pressed.emit()
	await settle()

func workshop_run(part: String):
	var c = Campaign.new()
	c.start("burst", 17, 0, "balanced", Data.RouteMap.VERSION, "carrier", true)
	for id in [part, "volley_drive"]:
		c.s.parts.append(id)
		c.equip(id)
	var rooms: Array = c.current_nodes()
	var target: Dictionary = rooms.filter(func(n): return str(n.kind) == "supply" and n.get("workshop", false))[0]
	var parent: Dictionary = rooms.filter(func(n): return n.next.has(target.id))[0]
	var path: Array = [parent.id]
	var walk: Dictionary = parent
	while int(walk.floor) > 1:
		walk = rooms.filter(func(n): return n.next.has(walk.id))[0]
		path.push_front(walk.id)
	c.s.node = parent.id; c.s.floor = parent.floor; c.s.visited = path
	c.enter(int(target.id))
	return c

func _stats_text() -> String:
	var parts: Array = []
	for i in range(4):
		var value := control("Value%d" % i) as Label
		if value != null and value.is_visible_in_tree(): parts.append(value.text)
	return " / ".join(parts)

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/place_roles_20261119/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	for size in [Vector2i(844, 390), Vector2i(1170, 540)]:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var part := "support_link"
		var c = workshop_run(part)
		c.s.credits = 40
		check(str(c.s.phase) == "supply" and c.node().get("workshop", false) and c.place_roles(), tag + " at the workshop before the boss")
		await mount(c)
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		# 파츠 등급 v3 (2026-11-19): the drive's ★ sits in 파츠 개조, so there is no 구동 성장 tab.
		check(control("Tab6") == null, tag + " v3: no 구동 성장 tab")
		# 파츠 등급 v3 공방 (2026-11-20): 탄환 강화 and 파츠 개조 only.
		for i in [0, 3, 4]: check(control("Tab%d" % i) == null or not control("Tab%d" % i).is_visible_in_tree(), "%s Tab%d hidden on v3" % [tag, i])
		for i in [1, 5]:
			var tab := control("Tab%d" % i)
			check(tab != null and tab.is_visible_in_tree() and screen.encloses(tab.get_global_rect()), "%s Tab%d on screen" % [tag, i])
			var inspector := control("Inspector")
			check(tab != null and not tab.get_global_rect().intersects(inspector.get_global_rect()), "%s Tab%d clear of the inspector" % [tag, i])
			check(tab != null and tab.get_global_rect().size.y >= 40, "%s Tab%d is a touch target" % [tag, i])
		await press("Tab5")
		check(control("Part_" + part) != null and control("Part_" + part).is_visible_in_tree(), tag + " 파츠 개조 lists the equipped part")
		var drive_button := control("Part_volley_drive") as Button
		check(drive_button != null and drive_button.text.ends_with("★0/2") and (control("Part_" + part) as Button).text.ends_with("★0/1"), tag + " the list shows ★ per part (에픽 ★2, 일반 ★1)")
		await press("Part_" + part)
		await capture("part_tune_" + tag)
		await press("Part_volley_drive")
		await capture("drive_" + tag)
		check(not (control("Apply") as Button).disabled and _stats_text().contains("★1"), tag + " the drive ★ can be applied: " + _stats_text())
		await press("Part_" + part)
		await press("Apply")
		check(c.Model.PartTuning.shop_upgraded(c.model.s, part) and c.s.resolved, tag + " 파츠 개조 applied as the free work")
		await capture("done_" + tag)
		# Paid extra works: the tabs stay open with the price on the header and the button.
		var budget := control("Budget") as Label
		check(budget != null and budget.text.begins_with("추가 작업 2/3 · 20 Cr") and budget.text.contains("보유 40 Cr"), tag + " header offers the second work: " + (budget.text if budget else ""))
		check((control("Exit") as Button).text == "나가기", tag + " exit reads 나가기 after the free work")
		var detail := control("Detail") as Label
		check(detail != null and detail.is_visible_in_tree() and detail.text.begins_with("방금: ") and not detail.text.contains("이번 정비"), tag + " the last work stays on the inspector")
		check(control("Tab5") != null and not (control("Tab5") as Button).disabled, tag + " tabs stay open for the extra work")
		await press("Tab5")
		await press("Part_volley_drive")
		var apply := control("Apply") as Button
		check(apply.text.ends_with("· 20 Cr") and not apply.disabled, tag + " the extra work's button shows 20 Cr: " + apply.text)
		await capture("extra_" + tag)
		var level: int = c.drive_level()
		await press("Apply")
		check(c.drive_level() == level + 4 and int(c.s.credits) == 20 and c.workshop_works() == 2, tag + " the paid drive ★ took 20 Cr")
		budget = control("Budget") as Label
		check(budget != null and budget.text.begins_with("추가 작업 3/3 · 35 Cr"), tag + " the third work costs 35 Cr")
		await press("Part_volley_drive")
		apply = control("Apply") as Button
		var condition := control("Condition") as Label
		check(apply.text == "크레딧 부족 · 35 Cr", tag + " the button names the shortfall: " + apply.text)
		check(apply.disabled and condition != null and condition.is_visible_in_tree() and condition.text.contains("35 Cr"), tag + " short of credits: the work is shown but refused")
		var inspector_rect := control("Inspector").get_global_rect()
		check(Rect2(Vector2.ZERO, Vector2(size)).encloses(inspector_rect) and Rect2(Vector2.ZERO, Vector2(size)).encloses(apply.get_global_rect()), tag + " inspector and button on screen")
		await capture("short_" + tag)
		await press("Exit")
		check(str(c.s.phase) == "map" and not c.s.has("workshop_works"), tag + " leaving ends the visit")
	print("PLACE ROLES UI COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
