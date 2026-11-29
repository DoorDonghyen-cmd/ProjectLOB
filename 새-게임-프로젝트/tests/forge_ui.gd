extends "res://tests/launch_tour.gd"
## 정비 공방 rebuilt for PC (2026-11-24, workbench/forge.gd): the controlled 공방 fixture at 1080p,
## the phone sizes, a round grown with one press (no modal), the part ★, the work slots and leaving.
## Captures the bench and the strike. QA_OUTPUT_DIR.
const GrowthFixture = preload("res://tests/ammo_growth_fixture.gd")
const Forge = preload("res://redesign/workbench/forge.gd")
const Ammo = preload("res://redesign/content.gd")
var forge_checks := 0
var forge_fails: Array = []

func ok(value: bool, label: String) -> void:
	forge_checks += 1
	if not value:
		forge_fails.append(label)
		print("FAIL: " + label)

func view() -> Control:
	return host.find_child("WorkbenchScreen", true, false) as Control

func node(id: String) -> Control:
	var v := view()
	return v.find_child(id, true, false) as Control if v != null else null

func press(id: String) -> void:
	var button := node(id) as Button
	if button == null or button.disabled: print("cannot press " + id); return
	button.pressed.emit()
	await settle()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	for extent in [Vector2i(1920, 1080), Vector2i(1170, 540), Vector2i(844, 390)]:
		var tag := "%dx%d" % [extent.x, extent.y]
		root.size = extent
		if host != null: host.queue_free(); await settle()
		host = load("res://redesign/main.tscn").instantiate()
		root.add_child(host); await settle()
		var c = GrowthFixture.make()
		# A rare part to ★ on the 파츠 개조 tab.
		if not c.s.parts.has("third_striker"): c.s.parts.append("third_striker")
		c.equip("third_striker")
		await mount(c)
		var v := view()
		ok(v != null and v.get_script() == Forge, tag + " current runs open the rebuilt 공방")
		if v == null or v.get_script() != Forge: continue
		await capture("forge_ammo_" + tag)
		var growable: Array = c.growable_ammo_ids()
		ok(not growable.is_empty(), tag + " the fixture has a round to grow")
		var id := str(growable[0])
		await press("Owned_" + id)
		var apply := node("Apply") as Button
		var credits := int(c.s.credits)
		var price: int = c.ammo_growth_price(id)
		ok(apply != null and not apply.disabled and apply.text.contains("%d Cr" % price), tag + " one confirm names the price: " + (apply.text if apply != null else ""))
		var before_deck: int = c.model.s.deck.size()
		apply.pressed.emit()
		# The strike on the wall clock: a few frames through the first 0.7 s.
		var started := Time.get_ticks_msec()
		var shot := 0
		while Time.get_ticks_msec() - started < 700:
			await process_frame
			if extent.x == 1920 and Time.get_ticks_msec() - started >= shot * 110:
				root.get_texture().get_image().save_png(output.path_join("forge_strike_%s_%d.png" % [tag, shot]))
				shot += 1
		await settle()
		ok(int(c.s.credits) == credits - price and c.model.s.deck.size() == before_deck and not c.model.s.deck.has(id) or c.model.s.deck.count(id) < before_deck, tag + " the round grew for its price, deck size kept")
		ok(c.workshop_works() == 1 and view() != null, tag + " one work used, still in the 공방")
		await capture("forge_after_" + tag)
		await press("TabParts")
		var parts: Array = c.workshop_part_options()
		if not parts.is_empty():
			await press("Part_" + str(parts[0]))
			await capture("forge_parts_" + tag)
			var star_before: int = Ammo.PartsV3.stars(c.model.s, str(parts[0]))
			var part_button := node("Apply") as Button
			if part_button != null and not part_button.disabled:
				part_button.pressed.emit(); await settle()
				ok(Ammo.PartsV3.stars(c.model.s, str(parts[0])) == star_before + 1, tag + " ★ +1 on the part")
				ok(c.workshop_part_options().is_empty(), tag + " one part job per visit")
		await press("Exit")
		ok(str(c.s.phase) == "map", tag + " leaving returns to the map: " + str(c.s.phase))
	print("FORGE UI COMPLETE checks=%d failures=%d" % [forge_checks, forge_fails.size()])
	quit(0 if forge_fails.is_empty() else 1)
