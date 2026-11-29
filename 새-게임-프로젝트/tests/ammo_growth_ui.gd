extends "res://tests/ammo_upgrade_live.gd"
const GrowthFixture = preload("res://tests/ammo_growth_fixture.gd")
const LiveGrowth = preload("res://redesign/live_campaign.gd")

func run() -> void:
	output = OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\","/").contains("/qa_runtime/ammo_growth_20261122/"): quit(2); return
	Input.emulate_mouse_from_touch = true
	var authored = load("res://redesign/workbench/upgrade_dialog.tscn").instantiate()
	check(authored.get_node("Center/Panel/Body/Review/Rows/Comparison/Before/Content/Count").text == "성장 0/2 · 1발", "editor shows one-round operation")
	check(authored.get_node("Center/Panel/Body/Review/Rows/Comparison/After/Content/Icon").item_id == "basic_p3_g1", "editor result references actual growth content")
	authored.free()
	# 정비 공방 rebuilt for PC (2026-11-24, workbench/forge.gd): no review modal; choosing a round
	# shows before → after and its price, one confirm spends. Same transactions as before.
	for extent in [Vector2i(1280,800),Vector2i(1170,540),Vector2i(844,390),Vector2i(2160,1032)]:
		var c = GrowthFixture.make()
		await mount_at(c,extent); await stable()
		geometry_forge(extent)
		check(forge_node("TabAmmo") != null and forge_node("TabParts") != null, "ammo and part investments share workshop")
		var id := "pierce_p1"
		check(c.model.s.deck.count(id) == 1, "controlled singleton fixture")
		await tap("Owned_" + id)
		var before = canonical([c.s,c.model.s,c.profile])
		check(apply_button().text.contains("10 Cr") and not apply_button().text.contains("무료") and not apply_button().disabled, "full selected price on the one confirm")
		check(stat_texts().contains("0/2") and stat_texts().contains("1/2"), "before and after stage visible")
		check(canonical([c.s,c.model.s,c.profile]) == before, "choosing a round preserves run")
		scan("growth_%dx%d" % [extent.x,extent.y])
		await capture("growth_%dx%d" % [extent.x,extent.y])
		var target := "pierce_p1_g1"
		var deck_before: Array = c.model.s.deck.duplicate()
		await tap("Apply")
		check(c.s.credits == 110 and c.model.s.deck.size() == deck_before.size() and c.model.s.deck.has(target), "native confirmation pays for one round")
		check(c.workshop_works() == 1 and view() != null, "one transaction, still in the 공방")
		check(forge_node("Budget").text == "보유 110 Cr", "wallet after the work")
		save_matches(c)
		await capture("committed_%dx%d" % [extent.x,extent.y])
		await tap("Owned_" + target)
		check(apply_button().text.contains("40 Cr"), "second tier includes extra work fee")
		# Public title/resume handlers use the actual isolated production save.
		host._to_menu(); await stable()
		host._resume(); await stable()
		check(host.campaign is LiveGrowth and host.campaign.model.s.deck.has(target) and host.campaign.s.credits == 110, "title resume keeps paid growth")
		await capture("resumed_%dx%d" % [extent.x,extent.y])
	# Insufficient funds and stale ownership are checked again at confirmation.
	var c = GrowthFixture.make()
	await mount_at(c,Vector2i(844,390)); await stable()
	await tap("Owned_pierce_p1")
	c.s.credits = 9
	var before = canonical([c.s,c.model.s,c.profile])
	view().apply(); await stable()
	view().refresh(); await stable()
	check(canonical([c.s,c.model.s,c.profile]) == before and apply_button().disabled and forge_node("Condition").text.contains("크레딧 부족"), "live wallet change rejects stale confirmation")
	await capture("insufficient_844x390")
	c.s.credits = 120
	c.model.s.deck.erase("pierce_p1")
	before = canonical([c.s,c.model.s,c.profile])
	view().apply(); await stable()
	check(canonical([c.s,c.model.s,c.profile]) == before, "lost source rejects stale confirmation")
	# A capped round remains inspectable, with no charge or confirm action.
	c = GrowthFixture.make()
	c.model.s.deck[0] = "basic_p2_g2"
	c.normalize_for_save()
	await mount_at(c,Vector2i(844,390)); await stable()
	await tap("Owned_basic_p2_g2")
	check(apply_button().disabled and forge_node("Condition").text == "최대 성장", "max stage cannot be bought")
	await capture("max_844x390")
	# Current workshop investments share the real public UI and persisted visit.
	for extent in [Vector2i(1170,540),Vector2i(844,390)]:
		c = GrowthFixture.make("single")
		c.s.parts = ["lens","coil","siege_drive"]
		c.s.equipped_parts = c.s.parts.duplicate()
		c._sync_equipped_parts()
		await mount_at(c,extent); await stable()
		await tap("TabParts"); await tap("Part_lens")
		check(apply_button().text.contains("15 Cr"), "star total visible on button")
		check(c.s.credits == 120, "part preview does not spend")
		await capture("star_quote_%dx%d" % [extent.x,extent.y])
		await tap("Apply")
		check(c.s.credits == 105 and c.workshop_part_used(), "actual star input charges15 and consumes visit quota")
		check(apply_button().disabled, "another star cannot be confirmed")
		await tap("Part_coil")
		check(apply_button().disabled and forge_node("Condition").text.contains("파츠 개조 1회 완료") and forge_node("Condition").text.contains("탄환 강화 가능"), "used star restriction readable")
		await capture("star_used_%dx%d" % [extent.x,extent.y])
		save_matches(c)
		host._to_menu(); await stable(); host._resume(); await stable()
		c = host.campaign
		await tap("TabParts")
		check(c.workshop_part_used() and apply_button().disabled, "title resume preserves quota in public screen")
		await tap("TabAmmo"); await tap("Owned_pierce_p1")
		check(apply_button().text.contains("30 Cr") and not apply_button().disabled, "ammo remains available after star with extra fee")
		await tap("Apply")
		check(c.s.credits == 75 and c.model.s.deck.has("pierce_p1_g1"), "actual ammo follow-up pays correct total")
	FileAccess.open(output.path_join("metrics.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"screens":metrics},"  "))
	print("AMMO GROWTH UI checks=%d failures=%d" % [checks,failures.size()])
	host.free(); await settle()
	quit(0 if failures.is_empty() else 1)

func apply_button() -> Button:
	return forge_node("Apply") as Button

func stat_texts() -> String:
	var stats: Control = forge_node("Stats")
	return " ".join(stats.get_children().map(func(label): return str((label as Label).text))) if stats != null else ""

## The rebuilt 공방 fills the screen without page scroll; its confirm is on screen.
func geometry_forge(extent: Vector2i) -> void:
	var v = view()
	check(v != null and v.get_script() == preload("res://redesign/workbench/forge.gd"), "current runs mount the rebuilt 공방 %dx%d" % [extent.x, extent.y])
	if v == null: return
	var visible := root.get_visible_rect().grow(1)
	check(visible.encloses(apply_button().get_global_rect()), "confirm on screen %dx%d" % [extent.x, extent.y])

func forge_node(id: String) -> Control:
	var v = view()
	return v.find_child(id, true, false) as Control if v != null else null
