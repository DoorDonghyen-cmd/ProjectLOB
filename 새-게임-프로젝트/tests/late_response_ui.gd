extends "res://tests/supply_live_ui.gd"
const Live = preload("res://redesign/live_campaign.gd")
var expected_region := 4
func key(code: Key) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new(); event.keycode=code; event.pressed=pressed
		root.push_input(event,true); await process_frame
	await settle()
func touch(control: Control) -> void:
	var owner: Node = control.get_parent()
	while owner!=null:
		if owner is ScrollContainer: owner.ensure_control_visible(control)
		owner=owner.get_parent()
	await settle()
	var point := control.get_global_transform_with_canvas()*(control.size*0.5)
	for pressed in [true,false]:
		var event := InputEventScreenTouch.new();event.index=0;event.position=point;event.pressed=pressed
		root.push_input(event,true);await process_frame
	await settle()
func boot() -> void:
	if is_instance_valid(host): host.free()
	host=load("res://redesign/main.tscn").instantiate();root.add_child(host);await settle()
	await tap("resume")
	check(host.campaign!=null and host.campaign.region_number()==expected_region and host.campaign.s.phase=="shop","title resumes actual late-region terminal")
func run() -> void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	if not output.replace("\\","/").contains("/qa_runtime/"):quit(2);return
	Input.emulate_mouse_from_touch=true
	for extent in [Vector2i(1170,540),Vector2i(844,390)]:
		root.size=extent
		var c:=Live.new()
		check(c.restore(OS.get_environment("QA_RESPONSE_SHOP_V2")) and c.save()==OK,"isolate earned response shop")
		expected_region=c.region_number()
		await boot();c=host.campaign
		var ai: int = c.s.offers.find_custom(func(o):return o.type=="ammo" and o.has("response_stock_version"))
		await tap("Offer%d" % ai)
		check(find("Buy").text=="교체 구매" and not find("Buy").disabled,"response round exchanges even with spare bag capacity")
		check(find("Outcome").text.contains("보유 탄 1발과 교체") and not find("Outcome").text.contains("추가"),"checkout states one owned-round exchange")
		check(find("Balance").text=="결제 후 %d Cr" % (int(c.s.credits)-int(c.s.offers[ai].price)),"checkout uses the selected round price")
		check(find("Feedback").text=="물품 1개 구매 가능","field terminal purchase category includes response rounds")
		await capture("ammo_%dx%d" % [extent.x,extent.y])
		var before: int = c.s.credits
		var deck_size: int = c.model.s.deck.size()
		var incoming: String = c.s.offers[ai].id
		if int(c.s.offers[ai].get("response_stock_version",0))>=2:
			var family:=Live.Ammo.source_id(incoming)
			var count: int=c.model.s.deck.filter(func(id):return Live.Ammo.source_id(id)==family).size()
			check(find("Owned").text.contains("%d발" % count) and find("Owned").text.contains("성장"),"current stock shows family inventory rather than only exact grown ID")
		if Live.Ammo.source_id(incoming)=="arc":
			await touch(host.find_child("ItemArt",true,false))
			check(host.find_children("*","Label",true,false).any(func(label):return label.is_visible_in_tree() and label.text.contains("3회분")),"native electric detail states three-layer response")
			await capture("electric_rules_%dx%d" % [extent.x,extent.y])
			host._close_workspace();await settle()
		await tap("Buy")
		check(find("ReplaceOverlay").visible,"native purchase opens owned-round selection")
		var candidate: Control = find("Candidates").get_children()[0]
		if int(c.s.offers[ai].get("response_stock_version",0))>=2:
			check(candidate.text.begins_with(Live.Ammo.AMMO[Live.Ammo.source_id(incoming)].name),"same-family upgrade appears first in native exchange list")
			check(find("Confirm").disabled,"exchange still requires explicit owned-round selection")
		await touch(candidate)
		await tap("Confirm")
		check(c.s.credits==before-24 and c.model.s.deck.size()==deck_size and c.model.s.deck.has(incoming),"native round trade pays once and preserves deck size")
		await boot();c=host.campaign
		await tap("Offer%d" % ai)
		check(c.s.credits==before-24 and c.s.offers[ai].sold and find("Buy").disabled,"native restart preserves paid round and field lock")
		# Independent same-save choice: buy a part and commit the compared outgoing slot.
		c=Live.new();check(c.restore(OS.get_environment("QA_RESPONSE_SHOP_V2")) and c.save()==OK,"same earned shop for part alternative")
		await boot();c=host.campaign
		var pi: int = c.s.offers.find_custom(func(o):return o.type=="part" and o.has("response_stock_version"))
		var part: String = c.s.offers[pi].id
		var price: int = c.s.offers[pi].price
		before=c.s.credits
		await tap("Offer%d" % pi)
		var art: Control = host.find_child("ItemArt",true,false)
		await touch(art)
		var selector := find("PreviewPartSlot") as OptionButton
		if not check(selector!=null,"real part comparison offers slot selector"):break
		var target := -1
		for i in range(selector.item_count):
			if selector.get_item_text(i).begins_with(Live.Ammo.PARTS.opening.name):target=i;break
		check(target>=0,"damage part appears as a replacement choice")
		await touch(selector)
		for i in range(target):await key(KEY_DOWN)
		await key(KEY_ENTER)
		check(selector.selected==target,"native keyboard chooses the compared outgoing slot")
		await capture("part_%dx%d" % [extent.x,extent.y])
		await tap("BuyResponsePart")
		check(c.s.credits==before-price and c.is_equipped(part) and not c.is_equipped("opening") and c.s.parts.has("opening"),"native buy mounts selected part and retains old part")
		await boot();c=host.campaign
		check(c.s.credits==before-price and c.is_equipped(part) and not c.is_equipped("opening"),"selected-slot purchase persists through title resume")
		await capture("mounted_%dx%d" % [extent.x,extent.y])
	FileAccess.open(output.path_join("ui.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures},"  "))
	print("LATE RESPONSE UI checks=%d failures=%d" % [checks,failures.size()])
	if is_instance_valid(host):host.free()
	quit(0 if failures.is_empty() else 1)
