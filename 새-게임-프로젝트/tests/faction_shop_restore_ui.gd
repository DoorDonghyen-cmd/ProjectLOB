extends "res://tests/supply_live_ui.gd"
const Live = preload("res://redesign/live_campaign.gd")

func boot_title() -> void:
	if is_instance_valid(host): host.free()
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host)
	await settle()
	check(find("resume") != null and find("resume").is_visible_in_tree(), "title exposes real resume")
	await tap("resume")
	check(host.campaign != null and host.campaign.region_number()==3 and host.campaign.s.phase=="shop", "title resumes actual patrol shop")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/faction_campaign_20261120/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	var source := "res://tests/fixtures/faction_patrol_shop.json"
	for extent in [Vector2i(1280, 800), Vector2i(844, 390)]:
		root.size = extent
		var c := Live.new()
		check(c.restore(source) and c.save()==OK, "put actual unsold shop in isolated main save")
		await boot_title()
		if host.campaign == null: break
		await tap("Offer2")
		check(find("Buy") != null and not find("Buy").disabled, "actual response bundle is purchasable")
		await capture("before_%dx%d" % [extent.x, extent.y])
		var before: int = host.campaign.s.credits
		var price: int = host.campaign.s.offers[2].price
		await tap("Buy")
		check(int(host.campaign.s.credits)==before-price and host.campaign.s.offers[2].sold, "native purchase pays exactly once")
		var deck: Array = host.campaign.model.s.deck.duplicate()
		await boot_title()
		check(host.campaign.model.s.deck==deck and int(host.campaign.s.credits)==before-price and host.campaign.s.offers[2].sold, "purchase and wallet survive native restart")
		await tap("Offer2")
		check(find("Buy").disabled, "restored bought product cannot be bought again")
		await capture("after_%dx%d" % [extent.x, extent.y])
	FileAccess.open(output.path_join("ui.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures},"  "))
	print("FACTION SHOP UI checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
