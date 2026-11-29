extends "res://tests/launch_tour.gd"
## 승천 screens (2026-11-15, wording 11-16, docs/direction/ascension-endgame.md): the equipment selector
## key and gun badges, the 승천 window, 원정 설정, a new run on the ladder and the map
## header. QA_TOUR_SIZE as in launch_tour (1170x540 default, 844x390).
const Ascension = preload("res://redesign/ascension.gd")

func press(key: String) -> bool:
	var button := host.find_child(key, true, false) as Button
	if button == null or not button.is_visible_in_tree() or button.disabled: return false
	button.pressed.emit(); await settle(); await settle()
	return true

func visible_text() -> String:
	var text := ""
	for label in host.find_children("*", "Label", true, false):
		if label.is_visible_in_tree(): text += str(label.text) + "\n"
	for button in host.find_children("*", "Button", true, false):
		if button.is_visible_in_tree(): text += str(button.text) + "\n"
	return text.replace(char(0x2060), "")

func close_dialog() -> void:
	var close := host.find_child("DialogClose", true, false) as Button
	if close != null and close.is_visible_in_tree(): close.pressed.emit()
	else: host._close_workspace()
	await settle()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/ascension_20261115/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR"); Input.emulate_mouse_from_touch = true
	var size_text := OS.get_environment("QA_TOUR_SIZE")
	if size_text.is_empty(): size_text = "1170x540"
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	if FileAccess.file_exists(Campaign.SAVE): DirAccess.remove_absolute(Campaign.SAVE)
	# A profile that has climbed: rivet 7대 open (6 won), ratchet 3, reactor 1, spike 20 won.
	var seed_run = Campaign.new()
	seed_run.profile.runs = 40; seed_run.profile.wins = 31
	seed_run.profile.ascension_open = {"single": 7, "burst": 3, "heavy": 1, "amplifier": 21}
	seed_run.profile.ascension_clear = {"single": 6, "burst": 2, "heavy": 0, "amplifier": 20}
	seed_run.profile.ascension_best = {"single:7": [3, 2]}
	seed_run.profile.ascension_notes = [5, 10, 15, 20]
	seed_run.profile.ascension = 21
	seed_run.start("single", 17, 7, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	# This is a profile earned before the equipment list was added.
	seed_run.profile.erase("equipment")
	seed_run.begin_ascension()
	check(seed_run.save() == OK and Campaign.new().restore(), "profile saved with a resumable run")
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	host.selected_weapon_id = "single"
	host._open_preparation(false); await settle(); await settle()
	await snap("prepare")
	var key := host.find_child("ascension_select", true, false) as Button
	check(key != null and key.is_visible_in_tree(), "selector key visible after wins")
	check(key != null and key.text == "승천 7\n규칙 7개 · 보기", "key shows the gun's highest open level")
	var text := visible_text()
	check(text.contains("승천 7") and text.contains("승천 3") and text.contains("승천 1") and text.contains("★ 승천 21"), "gun badges")
	check(await press("ascension_select"), "open the ladder")
	await snap("ladder")
	text = visible_text()
	check(text.contains("비상 보급에 적 1행동이 더 걸린다.") and text.contains("적용 중인 규칙") and text.contains("1 · 전투 보상이 2 Cr 줄어든다.") and not text.contains("포고"), "window: the level's sentence and the rules in force")
	check(text.contains("승천 8  잠김") and not text.contains("승천 9"), "next locked level shown, nothing beyond")
	check(text.contains("최고 기록 · 4구역 2층"), "best record of the level")
	check(await press("ascension_level_3"), "pick 3대")
	key = host.find_child("ascension_select", true, false) as Button
	check(key != null and key.text.begins_with("승천 3") and int(host.selected_difficulty) == 3, "picked 대 applied to the key")
	await snap("prepare_picked")
	check(await press("preparation_options"), "open 원정 설정")
	await snap("options")
	text = visible_text()
	check(host.find_child("CityDifficulty", true, false) != null and text.contains("승천 3") and text.contains("상점과 관문 가격이 15% 오른다.") and not text.contains("난도"), "원정 설정 shows the 대, no 난도")
	await close_dialog()
	# Switching guns starts at that gun's own ladder.
	host.find_child("weapon_select_burst", true, false).pressed.emit(); await settle()
	key = host.find_child("ascension_select", true, false) as Button
	check(int(host.selected_difficulty) == 3 and key.text.begins_with("승천 3"), "ratchet starts at its 승천 3")
	host.find_child("weapon_select_single", true, false).pressed.emit(); await settle()
	check(int(host.selected_difficulty) == 7, "rivet back to 7대")
	# Start the run: on the ladder at 7대.
	host._start("single", false); await settle(); await settle()
	await snap("departure")
	text = visible_text()
	var at: Array = Ascension.place(int(host.campaign.s.seed))
	check(text.contains("%s %s 정지." % [at[0], at[1]]) and text.contains("이름이 7개") and not text.contains("포고"), "ladder departure: a lower district, the rental gun with 7 names")
	while host.campaign != null and host.campaign.departure_pending(): host.campaign.advance_departure(false)
	host._changed(); await settle(); await settle()
	check(host.campaign != null and Ascension.enabled(host.campaign.s) and int(host.campaign.s.difficulty) == 7, "new run climbs at 7대")
	await snap("map")
	text = visible_text()
	check(text.contains("· 승천 7 ›") and not text.contains("난도"), "map header shows the 대")
	check(text.contains(Ascension.objective(7, int(host.campaign.s.seed))), "map objective names the district")
	host._ascension_rules(); await settle(); await settle()
	await snap("map_rules")
	check(visible_text().contains("비상 보급에 적 1행동이 더 걸린다."), "read-only rules from the map")
	await close_dialog()
	# Combat: the 대 after the place name (7-4).
	for option in host.campaign.choices():
		if str(option.kind) == "combat":
			host.campaign.enter(int(option.id)); host.campaign.sync_combat(); break
	host._changed(); await settle(); await settle()
	await snap("combat")
	check(visible_text().contains("· 승천 7"), "combat title shows the level")
	# 기록실 · 역대 주인 (7-9).
	host._city_archive(); await settle(); await settle()
	check(await press("MastersTab"), "승천 tab")
	await snap("archive_masters")
	text = visible_text()
	check(text.contains("최고 승천 21") and text.contains("클리어 승천 6 · 해금 승천 7") and text.contains("기본 원정만") and text.contains("★ 승천 20 클리어 · 최고 승천 20"), "per-gun ladder rows")
	check(text.contains("제어반 일지 4 / 4") and text.contains("제어반 일지 1 · 승천 5"), "제어반 일지")
	host._close_workspace(); await settle()
	# Results: a 7대 win opens 8대 with its 포고; a 7대 defeat shows this 대's furthest point.
	var host_profile: Dictionary = host.campaign.profile.duplicate(true)
	host._to_menu(); await settle(); await settle()
	for case in [["won", true], ["lost", false]]:
		var run = Campaign.new()
		run.profile = host_profile.duplicate(true)
		run.start("single", 17, 7, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
		run.begin_ascension()
		if not case[1]: run.s.region = 2; run.s.floor = 5
		run.s.phase = str(case[0])
		run.settle(bool(case[1]))
		var view = preload("res://redesign/results/screen.tscn").instantiate()
		host.add_child(view); await settle()
		view.present(run, 0.0, "")
		view.fit_available(Vector2(root.size)); await settle(); await settle()
		await snap("results_" + str(case[0]))
		var shown := ""
		for label in view.find_children("*", "Label", true, false):
			if label.is_visible_in_tree(): shown += str(label.text) + "
"
		if case[1]: check(shown.contains("승천 7 클리어") and shown.contains("승천 8 해금") and shown.contains("관문 유료 정비가 6 Cr 더 비싸다."), "won: 승천 7 클리어 and 승천 8 해금")
		else: check(shown.contains("· 승천 7 · 최고 기록 4구역 2층") and not shown.contains("최고 갱신"), "lost: 7대 and the earlier, further best (3구역 5층 does not replace 4구역 2층)")
		view.queue_free(); await settle()
	# Story: summit gloves at 7대, and the account's first win shows 주인의 자리 after the homecoming.
	var summit_run = Campaign.new()
	summit_run.profile = host_profile.duplicate(true)
	summit_run.start("single", 17, 7, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	summit_run.begin_ascension()
	summit_run.s.departure_step = 3
	summit_run.s.phase = "won"; summit_run.s.restoration_done = false
	host.campaign = summit_run; host.model = summit_run.model; host.page = "run"
	host._changed(); await settle(); await settle()
	await snap("summit_7")
	check(visible_text().contains("손잡이에 장갑이 7켤레"), "summit gloves at 승천 7")
	var first_run = Campaign.new()
	first_run.start("single", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	first_run.begin_ascension()
	first_run.s.departure_step = 3
	first_run.s.phase = "won"; first_run.s.restoration_done = true
	first_run.settle(true)
	host.campaign = first_run; host.model = first_run.model
	host._changed(); await settle(); await settle()
	await snap("homecoming_first")
	check(visible_text().contains("돌아갈 곳에 불이 켜졌다") and visible_text().contains("다음"), "first win keeps the homecoming, then 다음")
	check(await press("story_results"), "continue from homecoming")
	await snap("master_seat")
	check(visible_text().contains("제어반 손잡이에 장갑이 걸렸다.") and visible_text().contains("며칠만 지키고 온다더니"), "the gloves scene after the first win")
	check(await press("story_results"), "the gloves scene continues")
	await snap("results_after_seat")
	check(visible_text().contains("승천 1 해금"), "results after the scene show 승천 1 해금")
	# Shop at 3대: the stocked price is what is paid, and the checkout names the 물가 상승 (7-5).
	var shop_run = Campaign.new()
	shop_run.profile = host_profile.duplicate(true)
	shop_run.start("single", 17, 3, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	shop_run.begin_ascension()
	shop_run.s.departure_step = 3
	var shop_node: Dictionary = shop_run.choices()[0].duplicate(true)
	shop_node.kind = "shop"
	shop_run.s.phase = "shop"
	shop_run._stock_shop(shop_node)
	shop_run.s.credits = 60
	check(int(shop_run.s.offers[0].price) == Ascension.price(int(Ascension.base_price(int(shop_run.s.offers[0].price), 3)), 3) and int(shop_run.s.offers[0].price) > Ascension.base_price(int(shop_run.s.offers[0].price), 3), "stocked price carries 물가 상승")
	host.campaign = shop_run; host.model = shop_run.model; host.page = "run"
	host._changed(); await settle(); await settle()
	await snap("shop_3")
	check(visible_text().contains("· 승천 +"), "checkout names the 승천 surcharge")
	var paid_before := int(shop_run.s.credits)
	var first_price := int(shop_run.s.offers[0].price)
	check(shop_run.buy(0, shop_run.replaceable_basics()[0] if not shop_run.can_acquire_ammo(str(shop_run.s.offers[0].id)) else "") and int(shop_run.s.credits) == paid_before - first_price, "paid exactly the shown price")
	# A first-time profile: nothing of the ladder shows.
	if FileAccess.file_exists(Campaign.SAVE): DirAccess.remove_absolute(Campaign.SAVE)
	host.queue_free(); await settle()
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	host._open_preparation(false); await settle(); await settle()
	await snap("prepare_first_time")
	key = host.find_child("ascension_select", true, false) as Button
	check(key == null or not key.is_visible_in_tree(), "no selector before the first win")
	check(not visible_text().contains("승천"), "no ladder text before the first win")
	FileAccess.open(output.path_join("ascension_ui.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks": checks, "failures": failures, "captures": order}, "  "))
	print("ASCENSION UI COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
