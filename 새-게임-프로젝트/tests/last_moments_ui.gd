extends "res://tests/supply_live_ui.gd"
## 패배 직전 (2026-11-25): a new live run's first fight lost on purpose (swap after swap). The defeat names the enemy that reached the line and
## where it was, and 상세 기록 shows its distance over the last actions — read from the real history.
## A win or a projectile defeat shows none. Captures last_moments_<w>x<h>.png.
const Map = preload("res://redesign/campaign_content.gd")
const LastMoments = preload("res://redesign/results/last_moments.gd")
const Results = preload("res://redesign/results/screen.gd")

func lost_run(plan: String):
	var c = load("res://redesign/live_campaign.gd").new()
	c.start("single", 41, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	while c.departure_pending(): c.advance_departure(false)
	c.enter(int(c.choices()[0].id))
	var m = c.model
	for i in range(80):
		if not m.s.phase in ["ready", "plan"]: break
		match plan:
			"reload": m.reload_magazine()
	c.sync_combat()
	return c

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	# Rules: the recap matches the fight's own record.
	var swaps = lost_run("reload")
	check(swaps.s.phase == "lost" and str(swaps.model.s.get("loss_reason", "")).is_empty(), "swap after swap loses by contact")
	var found := LastMoments.contact(swaps.model.s)
	check(not found.is_empty(), "a contact defeat has a recap")
	if not found.is_empty():
		var reached: Dictionary = swaps.model.s.enemies[int(found.index)]
		check(int(reached.distance) == 0 and str(found.name) == str(reached.name), "the recap names the enemy standing at 0m")
		check(str(found.last) == "탄창 교체" and int(found.steps.back().to) == 0, "the last step is the swap that let it reach")
		check(found.steps.size() >= 2 and int(found.steps[0].from) > int(found.steps.back().from), "earlier steps show it farther away")
		for i in range(found.steps.size() - 1):
			check(int(found.steps[i].to) == int(found.steps[i + 1].from), "step %d ends where the next begins" % i)
		var text := Results.loss_line(swaps.model.s)
		check(text.begins_with("탄창을 교체하는 동안 ") and text.contains(str(found.name)) and text.contains("%dm에서" % int(found.from)), "the defeat line names the enemy and its distance: " + text)
		check(LastMoments.line(found).ends_with("닿음"), "the recap line ends at the line: " + LastMoments.line(found))
	# Not a contact defeat: nothing to recap, the old lines stay.
	check(LastMoments.contact({"phase": "lost", "loss_reason": "projectile", "history": swaps.model.s.history, "enemies": swaps.model.s.enemies}).is_empty(), "a projectile defeat has no recap")
	check(Results.loss_line({"loss_reason": "projectile"}) == "적의 발사체가 닿았습니다.", "projectile line unchanged")
	check(LastMoments.subject("길목 도둑") == "길목 도둑이" and LastMoments.subject("노역 인형") == "노역 인형이" and LastMoments.subject("재받이") == "재받이가", "subject particle follows the last syllable")
	# UI: summary line and 상세 기록 at a PC size and a short phone size.
	for extent in [Vector2i(1920, 1080), Vector2i(1008, 630)]:
		root.size = extent
		await mount(lost_run("reload"))
		var view: Control = host.body.get_node_or_null("CampaignResults")
		if not check(view != null, "defeat opens results at %dx%d" % [extent.x, extent.y]): continue
		var line: Label = view.find_child("ResultLine", true, false)
		check(line.text.contains(str(found.get("name", "?"))), "summary names the enemy at %dx%d" % [extent.x, extent.y])
		view.set_details(true)
		await settle()
		var moments: Label = view.find_child("LastMoments", true, false)
		check(moments != null and moments.is_visible_in_tree() and moments.text.begins_with("닿기 직전"), "상세 기록 shows the recap at %dx%d" % [extent.x, extent.y])
		if moments != null:
			var bottom := moments.get_global_rect().end.y
			var button: Control = view.find_child("DetailsButton", true, false)
			check(bottom <= button.get_global_rect().position.y, "the recap stays above the buttons at %dx%d" % [extent.x, extent.y])
		root.get_texture().get_image().save_png(output.path_join("last_moments_%dx%d.png" % [extent.x, extent.y]))
	print("LAST MOMENTS UI checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
