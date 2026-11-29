extends "res://tests/ammo_growth_ui.gd"
## Real earned workshop: current ★1 -> ★2 quote, native purchase and title resume.
func run() -> void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\","/").contains("/qa_runtime/ammo_growth_power_20261122/"):quit(2);return
	Input.emulate_mouse_from_touch=true
	for extent in [Vector2i(1170,540),Vector2i(844,390)]:
		var c:=LiveGrowth.new()
		check(c.restore(OS.get_environment("QA_JOURNEY_ROOT").path_join("states/mid_single_r3.json")),"earned workshop loads without grants")
		var money: int=c.s.credits
		await mount_at(c,extent);await stable()
		await tap("Tab5");await tap("Part_siege_drive")
		var labels: Array=host.find_children("*","Label",true,false).filter(func(label):return label.is_visible_in_tree()).map(func(label):return label.text)
		var text: String="\n".join(labels)
		check(text.contains("×2.3") and text.contains("×2.6"),"real current/next siege factors visible together")
		var quote: Label=view().content.get_node("Stats/Value2")
		var scroll: ScrollContainer=view().get_node("Inspector/Inset/BodyScroll")
		scroll.ensure_control_visible(quote);await stable()
		check(quote.text.contains("×2.3") and quote.text.contains("×2.6") and scroll.get_global_rect().encloses(quote.get_global_rect()),"current/next factors fit the scrolled viewport")
		check(view().proposal.valid and view().get_node("Inspector/Inset/Actions/Apply").text.contains("45 Cr"),"actual second star total is45")
		await capture("quote_%dx%d" % [extent.x,extent.y])
		await tap("Apply")
		check(c.s.credits==money-45 and c.model.s.engine.levels.siege_drive==8,"native purchase pays once and retains star2 levels")
		save_matches(c)
		host._to_menu();await stable();host._resume();await stable()
		c=host.campaign
		check(c.s.credits==money-45 and c.model.s.engine.levels.siege_drive==8,"title resume retains spent money and existing star format")
		await tap("Tab5")
		check(c.workshop_part_used() and not view().proposal.valid and view().get_node("Inspector/Inset/Actions/Apply").disabled,"used visit cannot buy maximum star twice")
		await capture("resumed_%dx%d" % [extent.x,extent.y])
	print("LATE POWER UI checks=%d failures=%d" % [checks,failures.size()])
	FileAccess.open(output.path_join("ui.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures},"  "))
	if is_instance_valid(host):host.free()
	quit(0 if failures.is_empty() else 1)
