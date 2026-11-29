extends "res://tests/campaign_magazine_ui.gd"
var records:Array=[]

func measure(label:String) -> void:
	var hud=host.campaign_hud;var b=hud.board
	b.set_process(false);b.actor_clock=0.0;b.queue_redraw();await settle();await RenderingServer.frame_post_draw
	var state=canonical(host.model.s)
	var transform:Transform2D=root.get_final_transform()*b.get_global_transform_with_canvas()
	var factor:float=transform.get_scale().y
	var used:Rect2i=b.weapon_viewport.get_texture().get_image().get_used_rect()
	var hero_height:float=used.size.y*b.character_scale()*b.WeaponActor.BODY_SCALE*factor
	var console_height:float=hud.node("Console").size.y*root.get_final_transform().get_scale().y
	var enemies:Array=[]
	for index in b._alive_indices():
		var body:Rect2=b.concept_rect(index)
		enemies.append({"index":index,"height":body.size.y*factor,"foot":str(b.enemy_feet(index))})
		check(Rect2(Vector2.ZERO,b.size).encloses(b.enemy_plaque(index)),"HP plaque within stage "+label)
		for other in b._alive_indices():
			if other>index:check(not b.enemy_plaque(index).intersects(b.enemy_plaque(other)),"HP plaques remain distinct "+label)
	for id in ["Fire","Cool","Reload","MagazineHousing","HeatGroup"]:
		var control:Control=hud.node(id)
		check(Rect2(Vector2.ZERO,root.size).encloses(root.get_final_transform()*control.get_global_rect()),"input inside window "+label+" "+id)
	for id in ["Name0","Cost0","Value0","FireName"]:
		check(hud.node(id).get_theme_font_size("font_size") in [16,32],"pixel font steps retained "+id)
	if host.candidate:check(hud.node("FireName").get_theme_font_size("font_size")==32,"candidate keeps primary action font")
	var filename:="%s_%dx%d"%[label,root.size.x,root.size.y]
	await capture(filename)
	check(canonical(host.model.s)==state,"presentation preserves full model/history/RNG "+label)
	records.append({"case":label,"window":[root.size.x,root.size.y],"profile":host.mounted_profile,"hero_height":hero_height,"hero_percent":100.0*hero_height/root.size.y,"console_height":console_height,"console_percent":100.0*console_height/root.size.y,"battle_percent":100.0*b.size.y*factor/root.size.y,"hp_row":b.line_readout.row_layout,"fire_font":hud.node("FireName").get_theme_font_size("font_size"),"enemies":enemies,"capture":filename+".png"})

func live_inputs() -> void:
	var paired:Dictionary={}
	for candidate in [false,true]:
		host.set_mode(candidate);host.set_case(0);await settle()
		host.campaign_hud.board.speed_scale=0.01
		var expected=Model.new();expected.s=host.model.s.duplicate(true)
		check(expected.fire(),"existing command legal")
		await tap("Fire")
		check(canonical(host.model.s)==canonical(expected.s),"display leaves real shot/RNG exact")
		if not candidate:paired=canonical(host.model.s)
		else:check(canonical(host.model.s)==paired,"current/candidate produce same complete shot state")
		var state=canonical(host.model.s)
		host.set_mode(not candidate);await settle()
		check(canonical(host.model.s)==state,"live mode switch preserves battle state")
	host.set_mode(true);host.set_case(0);await settle()
	await tap("Select0");await tap("SelectedDetail");check(host.campaign_hud.node("Detail").visible,"candidate card opens actual detail")
	await tap("CloseDetail");await tap("EjectToggle")
	check(host.model.s.magazine.size()>0 and not host.busy,"candidate native ejection completes")
	for region in [1,2,5]:
		var c=host.Cases.make(region,1,"boss","single",17)
		host.campaign=c;host.model=c.model;host.redraw(true);await settle()
		await measure("extra_region_%d_candidate"%region)
		host.campaign_hud.board.set_process(true);host.campaign_hud.board.speed_scale=0.01
		var expected=Model.new();expected.s=host.model.s.duplicate(true)
		check(expected.fire(),"other regional shot legal")
		await tap("Fire");check(canonical(host.model.s)==canonical(expected.s),"other regional candidate uses same resolver")
	host.set_case(0);await settle()
	var board=host.campaign_hud.board;board.speed_scale=1.0
	var marks:Dictionary={"started":false,"hit":false}
	board.shot_started.connect(func(_shot):marks.started=true)
	board.shot_impacted.connect(func(_shot):marks.hit=true)
	var expected=Model.new();expected.s=host.model.s.duplicate(true);expected.fire()
	host.campaign_hud.fire()
	var started:=Time.get_ticks_msec();var flight:=false;var impact:=false
	while host.busy and Time.get_ticks_msec()-started<12000:
		if marks.started and not flight and board.bullet_progress>0.2 and board.bullet_progress<0.9:
			await capture("candidate_native_flight");flight=true
		if marks.hit and not impact:await capture("candidate_native_hit");impact=true
		await process_frame
	check(not host.busy and marks.started and marks.hit,"native candidate shot completes with launch and hit")
	check(canonical(host.model.s)==canonical(expected.s),"native visual timing leaves complete model/RNG exact")
	await settle()
	var target:int=host.model.target_index()
	await tap("enemy_info_%d"%target)
	check(host.campaign_hud.node("Detail").visible,"scaled enemy HP opens its real detail")
	await tap("CloseDetail")
	for action in ["Cool","Reload"]:
		var oracle=Model.new();oracle.s=host.model.s.duplicate(true)
		check(oracle.cool_magazine() if action=="Cool" else oracle.reload_magazine(),"candidate service command legal "+action)
		await tap(action)
		check(canonical(host.model.s)==canonical(oracle.s),"candidate service cost/state/RNG exact "+action)
	for key in [KEY_F1,KEY_F2,KEY_F3,KEY_F4]:
		var event:=InputEventKey.new();event.physical_keycode=key;event.pressed=true
		var old_case:int=host.case_index
		root.push_input(event,true);await settle()
		check(not host.candidate if key==KEY_F1 else host.candidate if key==KEY_F2 else host.case_index==posmod(old_case+1,3) if key==KEY_F3 else host.case_index==old_case,"native review key "+str(key))

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/pc_balance_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	host=load("res://redesign/samples/pc_balance/preview.tscn").instantiate();root.add_child(host);await settle()
	for extent in [Vector2i(1920,1080),Vector2i(1280,800),Vector2i(2560,1440)]:
		root.size=extent;await settle()
		for case_index in range(3):
			host.set_case(case_index);await settle()
			var before=canonical(host.model.s)
			for candidate in [false,true]:
				host.set_mode(candidate);await settle()
				check(canonical(host.model.s)==before,"paired snapshot exact")
				await measure(["opening","noble","final"][case_index]+("_candidate" if candidate else "_current"))
	root.size=Vector2i(1920,1080);await settle();await live_inputs()
	host.queue_free();host=null;await settle()
	FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":records},"\t"))
	print("PC BALANCE UI COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
