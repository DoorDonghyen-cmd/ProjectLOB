extends "res://tests/supply_live_ui.gd"
## 보스 등장 (2026-11-25): a new live run's gate fights open with the boss band (name and one line),
## it fades by itself, a second draw of the same fight shows nothing, any press clears it, an
## ordinary fight and 즉시 show nothing. Captures boss_intro_<region>.png at 1920×1080.
const Map = preload("res://redesign/campaign_content.gd")
const BossIntro = preload("res://redesign/campaign_hud/boss_intro.gd")

func band() -> Node:
	var found: Node = host.find_child("BossIntroBand", true, false)
	return null if found == null or found.is_queued_for_deletion() or found.get_parent().is_queued_for_deletion() else found

func live_at(region: int, kind: String):
	var c = load("res://redesign/live_campaign.gd").new()
	c.start("single", 31, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(false)
	c.s.region = region
	var nodes: Array = c.current_nodes()
	var pool: Array = nodes.filter(func(n): return bool(n.get("elite", false))) if kind == "elite" else nodes.filter(func(n): return n.kind == kind and not bool(n.get("elite", false)))
	if pool.is_empty(): return null
	var target: Dictionary = pool[-1] if kind == "combat" else pool[0]
	var before: Array = nodes.filter(func(n): return n.next.has(target.id))
	if before.is_empty():
		c.s.floor = 0; c.s.node = -1
	else:
		c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	check(c.enter(int(target.id)), "region %d %s entered" % [region, kind])
	return c

func combat_hud() -> Node:
	var found: Array = host.find_children("*", "", true, false).filter(func(n): return n.get_script() != null and str(n.get_script().resource_path).ends_with("campaign_hud/combat.gd"))
	return null if found.is_empty() else found[0]

## 조명: the lit hole sits on the leader's body (the same body its HP badge uses) and on screen.
func check_spot(label: String) -> void:
	var intro: Node = host.find_child("BossIntro", true, false)
	if not check(intro != null, label + " intro node"): return
	var hole: Rect2 = intro.spot_rect()
	check(hole.has_area() and Rect2(Vector2.ZERO, Vector2(root.size)).has_point(hole.get_center()), label + " spotlight on screen")
	var board: Control = host.campaign_hud.board
	var body: Rect2 = board.concept_rect(intro.spot_index) if board.has_method("concept_rect") else board.enemy_body_rect(intro.spot_index)
	var leader: Dictionary = host.campaign_hud.model.s.enemies[intro.spot_index]
	check(str(leader.get("rank", "")) in ["boss", "elite"], label + " spotlight follows the leader")
	check(hole.grow(1).encloses(intro.get_global_transform_with_canvas().affine_inverse() * (board.get_global_transform_with_canvas() * body)), label + " spotlight holds the whole body")
	var strip: Control = intro.find_child("BossIntroBand", true, false)
	var strip_rect := Rect2(Vector2(0, strip.position.y), Vector2(intro.size.x, strip.size.y))
	check(not strip_rect.intersects(hole) or strip.position.y <= 8.5, label + " band leaves the leader uncovered (or sits at the top)")

func wait_ms(ms: int) -> void:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < ms: await process_frame

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	# Presence checks run in slow time: on a loaded machine (parallel suites) long frames inside
	# mount() could carry the ~2 s band past the check. The fade check below runs at normal speed.
	Engine.time_scale = 0.2
	# Every gate: the band names the real boss and gives its line.
	for region in range(6):
		var c = live_at(region, "boss")
		await mount(c)
		await wait_ms(400)
		var shown := band()
		var boss: Dictionary = BossIntro.boss_of(c.model.s)
		check(shown != null, "region %d gate fight opens with the boss band" % region)
		if shown == null: continue
		var name_label: Label = shown.find_child("BossIntroName", true, false)
		var line_label: Label = shown.find_child("BossIntroLine", true, false)
		check(name_label.text == str(boss.name), "region %d band names the boss (%s)" % [region, boss.name])
		check(BossIntro.LINES.has(str(boss.name)) and line_label.text == BossIntro.LINES[str(boss.name)], "region %d band has the boss's own line" % region)
		check((shown.find_child("BossIntroPlace", true, false) as Label).text.begins_with("%d구역 관문" % c.region_number()), "region %d band says which gate" % region)
		check((shown as Control).get_global_rect().size.x <= root.size.x + 1 and name_label.get_minimum_size().x < root.size.x, "region %d band fits the screen" % region)
		check_spot("region %d boss" % region)
		root.get_texture().get_image().save_png(output.path_join("boss_intro_%d.png" % region))
	# Elite fights (2026-11-26): a smaller band, the elite's own line, what a win gives, the elite cue.
	for region in range(6):
		var e = live_at(region, "elite")
		if e == null: continue
		await mount(e)
		await wait_ms(300)
		var shown := band()
		var elite: Dictionary = BossIntro.elite_of(e.model.s)
		check(shown != null, "region %d elite fight opens with the band" % region)
		if shown == null: continue
		var name_label: Label = shown.find_child("BossIntroName", true, false)
		check(name_label.text == str(elite.name), "region %d band names the elite (%s)" % [region, elite.name])
		check(BossIntro.ELITE_LINES.has(str(elite.name)) and (shown.find_child("BossIntroLine", true, false) as Label).text == BossIntro.ELITE_LINES[str(elite.name)], "region %d band has the elite's own line" % region)
		check((shown.find_child("BossIntroPlace", true, false) as Label).text.contains("파츠"), "region %d elite band says a win gives a part" % region)
		check(name_label.get_theme_font_size("font_size") < 40, "region %d elite name is smaller than a boss's" % region)
		check(host.feedback.trace.has("elite") and not host.feedback.trace.has("gate"), "region %d elite plays its own cue" % region)
		check_spot("region %d elite" % region)
		if region == 1: root.get_texture().get_image().save_png(output.path_join("elite_intro_1.png"))
	# The gate cue.
	await mount(live_at(3, "boss")); await wait_ms(200)
	check(host.feedback.trace.has("gate"), "the gate fight plays the gate cue")
	# It goes away by itself and is not shown again for the same fight.
	var c2 = live_at(1, "boss")
	await mount(c2)
	await wait_ms(300)
	check(band() != null, "foundry gate shows the band")
	Engine.time_scale = 1.0
	await wait_ms(2900)
	check(band() == null, "the band goes away by itself")
	Engine.time_scale = 0.2
	host.redraw(); await settle(); await wait_ms(300)
	check(band() == null, "a second draw of the same fight shows no band")
	var hud: Node = combat_hud()
	check(hud != null and not BossIntro.wanted(hud), "the same run and gate is not shown twice")
	# A press clears it at once; the fight itself is untouched.
	await mount(live_at(1, "boss")); await wait_ms(200)
	check(band() != null, "band shown again for the press check")
	var turns_before := int(host.campaign.model.s.turns)
	for pressed in [true, false]:
		var press := InputEventKey.new(); press.keycode = KEY_SHIFT; press.pressed = pressed
		Input.parse_input_event(press); await process_frame
	await process_frame
	check(band() == null, "a press clears the band")
	check(int(host.campaign.model.s.turns) == turns_before, "the press does not act in the fight")
	# A fight already under way (resumed after a shot) does not show it.
	var going = live_at(1, "boss")
	going.model.s.turns = 1
	await mount(going); await wait_ms(200)
	check(band() == null, "a fight under way shows no band")
	# An ordinary fight shows nothing.
	var plain = live_at(1, "combat")
	await mount(plain); await wait_ms(300)
	check(band() == null, "an ordinary fight shows no band")
	check(not host.feedback.trace.has("gate") and not host.feedback.trace.has("elite"), "an ordinary fight plays neither cue")
	# 즉시 skips it (the same check the fight runs when it is built).
	await mount(live_at(2, "boss"))
	for layer in host.find_children("BossIntroLayer", "CanvasLayer", true, false): layer.free()
	var garden: Node = combat_hud()
	host.preferences.data.motion = "instant"
	host.remove_meta("boss_intro")
	check(garden != null and not BossIntro.wanted(garden), "즉시 shows no band")
	host.preferences.data.motion = "normal"
	host.remove_meta("boss_intro")
	check(garden != null and BossIntro.wanted(garden), "the same fight under 보통 would show it")
	Engine.time_scale = 1.0
	print("BOSS INTRO UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
