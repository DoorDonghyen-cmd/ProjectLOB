extends "res://tests/supply_live_ui.gd"
## Read-only audit of discoverability of the existing live shop menu.
const Live = preload("res://redesign/live_campaign.gd")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/recycle_economy_20261119/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	for size in [Vector2i(844, 390), Vector2i(1280, 800)]:
		root.size = size
		for kind in ["full", "space"]:
			var c := Live.new()
			var source: String = "res://../qa_runtime/recycle_economy_20261119/opportunity/amplifier_baseline/shop_r5_f4.json" if kind == "full" else "res://../qa_runtime/recycle_economy_20261119/spending/amplifier_owned_tools_capacity_2/shop_r5_f4.json"
			if not check(c.restore(source), kind + " earned shop restores"): continue
			var before: int = c.s.credits
			await mount(c)
			var suffix := "%s_%dx%d" % [kind, size.x, size.y]
			var visible_before: Array = []
			for id in ["shop_tool_shelf", "shop_boss_supply"]:
				var button := host.find_child(id, true, false) as Button
				if button != null and button.is_visible_in_tree(): visible_before.append(id)
			check(visible_before.is_empty(), suffix + " optional services are not on the main shop face")
			await capture("main_" + suffix)
			await tap("Tools")
			for id in ["shop_tool_shelf", "shop_boss_supply"]:
				var button := host.find_child(id, true, false) as Button
				check(button != null and button.is_visible_in_tree(), suffix + " menu exposes " + id)
			await capture("menu_" + suffix)
			await tap("shop_tool_shelf")
			var buy := host.find_child("shop_buy_tool", true, false) as Button
			check(buy != null and buy.disabled == (kind == "full"), suffix + " tool carry capacity controls purchase")
			await capture("tool_" + suffix)
			check(c.s.credits == before, suffix + " audit spends nothing")
	if is_instance_valid(host): host.queue_free()
	await settle()
	print("LATE OPPORTUNITY UI checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
