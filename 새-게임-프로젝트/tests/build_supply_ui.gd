extends "res://tests/shop_terminal_live_runner.gd"
const Live=preload("res://redesign/live_campaign.gd")
func run()->void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/build_supply_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch=true;Input.emulate_touch_from_mouse=true
	screen=load("res://redesign/main.tscn").instantiate()
	screen.save_enabled=true
	root.add_child(screen);await settle()
	var source:String=OS.get_environment("QA_SOURCE")
	var c:=Live.new();var restored:bool=c.restore(source)
	check(restored,"real earned contextual stock restores into production screen")
	if not restored:quit(1);return
	screen.campaign=c;screen.model=c.model;screen.page="run";screen.debug_session=false
	var index:int=c.s.offers.find_custom(func(o):return o.has("build_supply_version"))
	check(index>=0,"earned connected round exists")
	if index<0:quit(1);return
	screen.city_ui.shop_selection=index
	screen.redraw();await settle()
	for extent in [Vector2i(1280,800),Vector2i(1920,1080)]:
		await set_size(extent)
		check(shop()!=null,"mixed field terminal renders")
		shop().select_offer(index);await settle()
		check(not field("Buy").disabled and field("Buy").is_visible_in_tree(),"actual ammo offer can be purchased through UI")
		check(field("ItemName").text.contains(Data.AMMO[c.s.offers[index].id].name),"connected cartridge has its real name")
		terminal_bounds(["Tools","Leave"])
		await capture("context_stock_%dx%d"%[extent.x,extent.y])
	var offer:Dictionary=c.s.offers[index].duplicate(true)
	var cash:int=c.s.credits;var count:int=c.model.s.deck.count(offer.id)
	await touch_key("Buy")
	check(int(c.s.credits)==cash-int(offer.price) and c.model.s.deck.count(offer.id)==count+1,"production purchase charges displayed price and adds one cartridge")
	var pending:=Live.new()
	check(pending.restore(Live.SAVE) and pending.s.offers[index].sold and pending.s.credits==c.s.credits,"UI autosave retains paid connected offer")
	await capture("context_purchased")
	screen.queue_free();await process_frame
	print("BUILD SUPPLY UI COMPLETE checks=",checks," failures=",failures)
	quit(1 if failures else 0)
