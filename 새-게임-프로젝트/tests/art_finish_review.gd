extends "res://tests/pc_quality_review_capture.gd"
## Current production presentation audit; controlled place/end states are marked.
const RegionCases=preload("res://tests/faction_combat_cases.gd")
var screens:Array=[]
var audit_context:=""

func inventory(node:Node,items:Array) -> void:
	if node is CanvasItem and not node.is_visible_in_tree():return
	if node is Label or node is Button or node is RichTextLabel:
		var text:String=node.get_parsed_text() if node is RichTextLabel else node.text
		if not text.strip_edges().is_empty():
			var transform:Transform2D=node.get_viewport().get_final_transform()*node.get_global_transform_with_canvas()
			items.append({"path":str(host.get_path_to(node)),"text":text,"disabled":node.disabled if node is Button else false,"font_px":node.get_theme_font_size("normal_font_size" if node is RichTextLabel else "font_size")*transform.get_scale().y,"rect":str(transform*Rect2(Vector2.ZERO,node.size))})
	for child in node.get_children():inventory(child,items)

func photo(label:String) -> void:
	for frame in range(18):await process_frame
	await RenderingServer.frame_post_draw
	var filename:="%s_%dx%d"%[label,root.size.x,root.size.y]
	var image:Image=root.get_texture().get_image();image.save_png(output.path_join(filename+".png"))
	var texts:Array=[];inventory(host,texts)
	screens.append({"name":filename,"context":audit_context,"window":[root.size.x,root.size.y],"logical":str(root.get_visible_rect().size),"scale":root.content_scale_factor,"texts":texts})
	print("REVIEW "+filename)

func controlled_place(kind:String):
	var c=fresh_run();var rooms:Array=[];var targets:Array=[]
	for region in range(6):
		c.s.region=region;rooms=c.current_nodes()
		targets=rooms.filter(func(n):return str(n.kind)==kind)
		if not targets.is_empty():break
	if targets.is_empty():push_error("Current map has no requested display place "+kind);return null
	var target:Dictionary=targets[0]
	var walk:Dictionary=rooms.filter(func(n):return n.next.has(target.id))[0]
	var path:Array=[walk.id]
	while int(walk.floor)>1:
		walk=rooms.filter(func(n):return n.next.has(walk.id))[0];path.push_front(walk.id)
	c.s.node=path.back();c.s.floor=int(target.floor)-1;c.s.visited=path
	c.enter(int(target.id));return c

func shop_and_build() -> void:
	audit_context="controlled shop route/120Cr and one owned part; actual current screen and commands"
	var c=controlled_shop();await remount(c);await photo("shop")
	await tap("Offer1");await photo("shop_selected")
	var wallet:int=c.s.credits
	await tap("Buy");await photo("shop_purchased")
	check(int(c.s.credits)<wallet,"real selected shop purchase spends credits")
	await remount(c);host.city_ui.deck();await settle();await photo("build_owned")
	var part:Button=host.find_child("Stored_third_striker",true,false)
	if part!=null and not part.disabled:
		await tap("Stored_third_striker");await photo("build_comparison")
		var overlay:Node=host.find_child("WorkspaceOverlay",true,false)
		var apply:Button=overlay.find_child("Apply",true,false)
		if apply!=null and not apply.disabled:
			var point:Vector2=apply.get_global_transform_with_canvas()*(apply.size*0.5)
			for pressed in [true,false]:
				var event:=InputEventScreenTouch.new();event.index=0;event.position=point;event.pressed=pressed;root.push_input(event,true);await process_frame
			await settle();check(c.is_equipped("third_striker"),"workspace's actual visible Apply installs selected part")
			await photo("build_equipped")
	host._close_workspace();await settle()
	var earned_index:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../qa_runtime/ammo_growth_final_command_20261123/cases.json"))
	var earned_row:Dictionary=earned_index.cases.filter(func(row):return row.gun=="single")[0]
	var earned=CurrentRun.new()
	if check(earned.restore(earned_row.source),"actual earned inventory restores for full build view"):
		audit_context="actual earned final-entry inventory; controlled map phase solely to inspect editable build UI"
		earned.s.phase="map"
		await remount(earned);host.city_ui.deck();await settle();await photo("build_earned_full")
		host._close_workspace();await settle()
	var forge=WorkbenchFixture.make("single")
	if not forge.s.parts.has("third_striker"):forge.s.parts.append("third_striker")
	forge.equip("third_striker")
	audit_context="controlled current live ammo-growth forge; real purchase commands"
	await remount(forge);await photo("forge_ammo")
	var owned:String=str(forge.growable_ammo_ids()[0]);await tap("Owned_"+owned);await photo("forge_selected")
	await tap("Apply");await create_timer(1.0).timeout;await photo("forge_upgraded")
	await tap("TabParts");await photo("forge_parts")

func gate_picture() -> void:
	var c=RegionCases.make(1,1,"boss","single",17)
	c.model.s.phase="won";c.sync_combat()
	for i in range(4):
		if c.s.phase!="reward":break
		if not c.reward("skip"):break
	audit_context="controlled boss-complete gate staging, not an earned gate or balance test"
	if check(c.s.phase=="gate","controlled boss reward reaches actual gate screen"):
		await remount(c);await photo("gate")

func endings() -> void:
	audit_context="controlled current won/restoration phase for art inspection, not earned completion"
	var c=fresh_run();c.s.phase="won";c.s.restoration_done=false
	await remount(c);await photo("restoration")
	if c.restore_supply():
		await remount(c);await create_timer(3.5).timeout;await photo("homecoming")
		var next:Button=host.find_child("story_results",true,false)
		if next!=null and not next.disabled:await tap("story_results");await photo("results_win")
	c=fresh_run();c.s.phase="lost";c.model.s.phase="lost"
	await remount(c);await photo("results_loss")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/art_finish_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	var prefs=preload("res://redesign/preferences.gd").new();prefs.data.first_steps_done=true;prefs.save_preferences()
	for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size=extent
		if is_instance_valid(host):host.free()
		# Exact file in the already-guarded QA user directory; do not inherit a
		# half-finished audit run's Continue state between screen-size captures.
		if FileAccess.file_exists(Campaign.SAVE):DirAccess.remove_absolute(Campaign.SAVE)
		host=load("res://redesign/main.tscn").instantiate();host.save_enabled=false;root.add_child(host);await settle()
		audit_context="current production title; isolated profile"
		await photo("title")
		DisplayOptions.in_tests=true;host._settings();await settle();DisplayOptions.in_tests=false;await photo("settings")
		var settings:Node=host.find_child("SettingsDialog",true,false)
		if settings!=null:settings.get_meta("dialog").close()
		host._to_menu();await settle();host._open_preparation(false);await settle();await photo("preparation")
		var c=fresh_run();await remount(c)
		audit_context="real current fresh-run map; departure skipped, no battle simulated"
		await create_timer(2.2).timeout;await photo("map")
		await tap("map_node_"+str(c.choices()[0].id));await photo("map_selected")
		host.city_ui.deck();await settle();await photo("build_empty");host._close_workspace();await settle()
		var first:Array=c.choices().filter(func(n):return str(n.kind)=="combat")
		c.enter(int(first[0].id));await remount(c);await photo("combat_opening")
		await tap("Parts");await photo("combat_parts_detail");await tap("CloseDetail")
		audit_context="real opening automatically solved solely to inspect result/reward UI; not human play"
		check(await solve_and_win(c),"first real combat reaches result")
		await remount(c);await photo("first_result")
		await shop_and_build()
		audit_context="controlled current event route; no result granted"
		await remount(controlled_place("event"));await photo("event")
		await gate_picture()
		for region in range(6):
			audit_context="controlled regional boss roster; current production renderer, not earned battle"
			await remount(RegionCases.make(region,1,"boss","single",17));await photo("boss_region_"+str(region))
		await endings()
	if is_instance_valid(host):host.queue_free();host=null
	await settle()
	FileAccess.open(output.path_join("screens.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"screens":screens},"\t"))
	print("ART FINISH REVIEW COMPLETE captures=%d checks=%d failures=%d"%[screens.size(),checks,failures.size()]);quit(0 if failures.is_empty() else 1)
