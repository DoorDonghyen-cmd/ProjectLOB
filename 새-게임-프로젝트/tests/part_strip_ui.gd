extends "res://tests/build_engine_ui.gd"
## Combat part row and larger heat readout (2026-11-14, user: "총기 파츠가 좌측 붉은 네모칸에 5개
## 일렬로 있고, 냉각 표시가 중앙 붉은색 박스에 조금 더 크게"). Real campaign battle, real forecast.

const Ember = preload("res://redesign/conditional_parts.gd")
const PartFeedback = preload("res://redesign/part_feedback.gd")
const Content = preload("res://redesign/content.gd")
const EQUIPPED := [Ember.PART, "loader", "lens"]

func battle(extent: Vector2i):
	root.size = extent
	var campaign := Campaign.new()
	campaign.start("single", 17, 0, "balanced", 4, "carrier", true)
	if not check(campaign.advance_departure(true) and campaign.enter(int(campaign.choices()[0].id)), "real campaign battle %dx%d" % [extent.x, extent.y]): return null
	campaign.s.parts = EQUIPPED.duplicate()
	campaign.s.equipped_parts = EQUIPPED.duplicate()
	campaign._sync_equipped_parts()
	campaign.model.s.magazine = ["bore", "pierce", "basic_p2"]
	campaign.model.s.deck = campaign.model.s.hand + campaign.model.s.draw + campaign.model.s.discard + campaign.model.s.magazine
	campaign.model.s.heat = 0
	campaign.model.s.enemies[0].hp = 9
	campaign.model.s.enemies[0].max_hp = 9
	await mount(campaign)
	host.save_enabled = false
	var hud = host.campaign_hud
	hud.select_budget(2, false)
	await settle()
	return hud

func check_size(extent: Vector2i) -> void:
	var suffix := "%dx%d" % [extent.x, extent.y]
	var hud = await battle(extent)
	if hud == null: return
	var strip: Control = hud.part_strip
	var equipped: Array = Content.equipped_parts(hud.model.s)
	var chips: Array = strip.get_children().filter(func(chip): return chip.visible)
	check(strip.is_visible_in_tree() and chips.size() == equipped.size() and equipped.size() >= 2, "one chip per equipped part " + suffix)
	var expected: Array = equipped.filter(func(id): return not PartFeedback.slots(hud.last_prediction, str(id)).is_empty())
	check(expected.has(Ember.PART) and strip.lit_ids() == expected, "lit chips are the parts the forecast triggers " + suffix)
	check(not strip.lit_ids().has("loader"), "a passive part stays unlit " + suffix)
	var board: Control = hud.board
	var stage: Rect2 = board.get_global_rect()
	var row: Rect2 = strip.get_global_rect()
	check(stage.encloses(row) and row.position.y >= stage.end.y - 30.0 - 0.5, "the row sits in the stage's bottom status row " + suffix)
	if not board.reinforcements.is_empty():
		var reserve: Rect2 = board.reinforcement_strip_rect()
		check(not Rect2(row.position - stage.position, row.size).intersects(reserve), "the row clears the reinforcement strip " + suffix)
	var compact: bool = board.compact()
	check(strip.compact == compact, "chip size follows the stage height " + suffix)
	for chip in chips:
		check(row.encloses(chip.get_global_rect()), "chip inside the row " + suffix)
	# Heat readout: right-aligned above the cooling key, larger on wide consoles.
	var gauge: Control = hud.node("HeatGauge")
	var panel: Rect2 = hud.get_global_rect()
	check(panel.encloses(hud.node("HeatGroup").get_global_rect()), "heat readout stays on screen " + suffix)
	check(gauge.size.x >= (220.0 if hud.size.x >= 1000.0 else 132.0) and gauge.size.y >= (28.0 if hud.size.x >= 1000.0 else 22.0), "heat gauge is enlarged " + suffix)
	var cool: Rect2 = hud.node("Cool").get_global_rect()
	check(hud.node("HeatGroup").get_global_rect().end.x >= cool.end.x - 40.0, "heat readout stays over the cooling key " + suffix)
	check(hud.combo_label.is_visible_in_tree() and panel.encloses(hud.combo_label.get_global_rect()), "magazine line still fits " + suffix)
	# Heat number (2026-11-14, user chose "남는 여유만"): one margin instead of "0 → 8 / 10".
	var limit: int = Content.heat_limit(hud.model.s)
	var peak: int = int(hud.last_prediction.get("heat", {}).get("peak_max", hud.model.s.heat))
	var label: Label = hud.node("HeatLabel")
	# 2026-11-22: the margin names what it counts toward (과열까지 N / 과열 직전).
	check(label.text == ("과열 직전" if limit - 1 - peak == 0 else "과열까지 %d" % (limit - 1 - peak)) and not label.text.contains("/"), "heat number is the margin after this volley " + suffix)
	check(panel.encloses(label.get_global_rect()), "heat number fits " + suffix)
	await capture("part_strip_" + suffix)
	hud.model.s.heat = limit - 1
	hud.refresh()
	await settle()
	check(label.text.begins_with("과열 +") and label.get_theme_color("font_color").r > 0.9, "a predicted overheat reads 과열 +N " + suffix)
	await capture("heat_overheat_" + suffix)
	hud.model.s.heat = 0
	hud.refresh()
	await settle()
	# Taps: wide chips open that part; compact rows open the whole build window.
	if compact:
		await press(strip)
		check(hud.node("Detail").visible and hud.node("DetailTitle").text == "총기와 빌드", "compact row opens the build window " + suffix)
	else:
		var lit: Control = chips[equipped.find(Ember.PART)]
		await press(lit)
		var body: String = hud.node("DetailBody").text
		check(hud.node("Detail").visible and hud.node("DetailTitle").text == str(Content.PARTS[Ember.PART].name), "a chip opens its own part " + suffix)
		check(body.contains("2번째 탄에서 발동 예상"), "part detail names the triggering round " + suffix)
	await capture("part_detail_" + suffix)
	hud.close_detail()
	await settle()
	# The magazine line opens in full.
	await press(hud.combo_label)
	check(hud.node("Detail").visible and hud.node("DetailBody").text.contains(Ember.LABEL), "the magazine line opens in full " + suffix)
	hud.close_detail()
	await settle()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"):
		quit(2)
		return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	for extent in [Vector2i(1280, 800), Vector2i(1170, 540), Vector2i(1008, 454), Vector2i(844, 390)]:
		await check_size(extent)
	print("PART STRIP UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
