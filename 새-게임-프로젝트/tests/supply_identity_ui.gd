extends "res://tests/supply_live_ui.gd"
const Live=preload("res://redesign/live_campaign.gd")

func touch_control(control: Control) -> void:
	check(control!=null and control.is_visible_in_tree(),"visible actual control")
	if control==null:return
	var parent: Node=control.get_parent()
	while parent!=null:
		if parent is ScrollContainer:parent.ensure_control_visible(control)
		parent=parent.get_parent()
	await settle()
	var point:=control.get_global_transform_with_canvas()*(control.size*0.5)
	for pressed in [true,false]:
		var event:=InputEventScreenTouch.new();event.index=0;event.position=point;event.pressed=pressed
		root.push_input(event,true);await process_frame
	await settle()

func resume() -> void:
	host._to_menu();await settle();host._resume();await settle()
	check(host.campaign is Live,"real title resumes production campaign")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	var fixtures: String=OS.get_environment("QA_SUPPLY_CASES").get_base_dir().path_join("final_rules")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		for mode in ["legacy","factory","explicit"]:
			var c:=Live.new()
			var source: String=OS.get_environment("QA_SUPPLY_RESPONSE_SHOP") if mode=="explicit" else fixtures.path_join("shop_%s_pending.json" % mode)
			check(c.restore(source),"old/new/fixed pending shop fixture")
			if mode=="explicit":c.model.s.ammo_supply_version=Live.Ammo.Supply.VERSION
			var original: Array=c.model.s.deck.duplicate();var grown: int=original.count("arc_starter_g2")
			var index: int=c.s.offers.find_custom(func(o):return o.type=="ammo")
			var incoming: String=c.s.offers[index].id;var price: int=c.s.offers[index].price;var money: int=c.s.credits
			await mount(c);await tap("Offer%d" % index)
			check(not find("Buy").disabled,"actual offered round can be bought")
			check(Live.Ammo.Growth.level(incoming,Live.Ammo.AMMO)==(2 if mode=="legacy" else 1 if mode=="explicit" else 0),"screen selects actual legacy/factory/fixed profile")
			check(c.model.s.deck==original,"selecting new factory stock preserves owned growth")
			await capture("shop_%s_%dx%d" % [mode,extent.x,extent.y])
			await tap("Buy")
			if find("ReplaceOverlay").visible:
				await touch_control(find("Candidates").get_children()[0]);await tap("Confirm")
			check(c.s.credits==money-price and c.s.offers[index].sold,"real buy pays exact profile price once")
			check(c.model.s.deck.has(incoming),"real purchase adds offered cartridge")
			check(c.save()==OK,"real purchased shop saves")
			await resume();c=host.campaign
			check(c.s.offers[index].sold and c.s.credits==money-price and c.model.s.deck.has(incoming),"title resume preserves paid stock and wallet")
			await capture("purchased_%s_%dx%d" % [mode,extent.x,extent.y])
		for active in [false,true]:
			var c:=Live.new();check(c.restore(fixtures.path_join("pending_reward_%s.json" % str(active))),"real earned pending boss reward")
			var options: Array=c.reward_options()
			var selected: String=options.filter(func(id):return Live.Ammo.AMMO.has(id) and Live.Ammo.source_id(id)=="arc")[0]
			var owned: Array=c.model.s.deck.duplicate()
			await mount(c);await tap("city_reward_"+selected)
			# Old earned profiles can announce equipment while the reward opens.
			# Observe its actual expiry before assessing the underlying action row.
			for frame in range(600):
				if host.get_node_or_null("EquipmentAcquiredNotice")==null:break
				await process_frame
			check(c.model.s.deck==owned,"reward inspection preserves invested inventory")
			if active:
				var body: Control=find("Fit")
				check(body!=null and body.text.contains("주력 탄"),"factory reward gives plain family ownership label")
			await capture("reward_%s_%dx%d" % [str(active),extent.x,extent.y])
			check(c.save()==OK,"pending reward saves from actual screen")
			await resume()
			check(host.campaign.s.phase=="reward" and host.campaign.reward_options()==options and host.campaign.model.s.deck==owned,"title resume preserves pending reward options")
	# Public default launch, independent of the authored transaction fixtures.
	host._to_menu();await settle()
	await tap("new_run_setup");await tap("weapon_select_single");await tap("outfit_select_work")
	await tap("start_single")
	check(host.campaign is Live and Live.Ammo.Supply.enabled(host.campaign.model.s),"default new-run UI opts into factory supply")
	var deck: Array=host.campaign.model.s.deck.duplicate()
	check(host.campaign.save()==OK,"default new-run state saves")
	await resume()
	check(Live.Ammo.Supply.enabled(host.campaign.model.s) and host.campaign.model.s.deck==deck,"default launch resumes supply rule and exact starting inventory")
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"scope":"production native touch/rendering at PC and simulated small mobile; controlled legal-route shop and earned boss reward; exact purchase/restart; no physical phone"},"  "))
	print("SUPPLY IDENTITY UI COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
