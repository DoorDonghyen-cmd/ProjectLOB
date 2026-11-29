extends "res://tests/firing_fx_ui.gd"
## Regression: the chest must receive recoil while the registered boots remain planted.
var measurements: Array = []
var shot_rows: Array = []
var current_mode := ""

func boots_area(board) -> Rect2i:
	var foot: Vector2 = board.get_global_transform_with_canvas()*board.player_feet()
	var height := 16 if board.character_scale()>0.06 else 9
	return Rect2i(Vector2i(foot)+Vector2i(-30,-height),Vector2i(64,height-3))

func chest_area(board) -> Rect2i:
	var foot: Vector2 = board.get_global_transform_with_canvas()*board.player_feet()
	var factor: float = board.actor_factor()
	return Rect2i(Vector2i(foot+Vector2(-32,-82)*factor),Vector2i(Vector2(74,35)*factor))

func foreground_x(image: Image, empty: Image, area: Rect2i) -> float:
	var sum := 0.0
	var count := 0
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var a:=image.get_pixel(x,y)
			var b:=empty.get_pixel(x,y)
			if Vector3(a.r-b.r,a.g-b.g,a.b-b.b).length()>0.07:
				sum+=x
				count+=1
	return sum/count if count>0 else INF

func rendered_probe(gun: String, extent: Vector2i) -> void:
	root.size=extent
	var c=make(gun,"plain")
	await mount(c)
	host.save_enabled=false
	var board=host.campaign_hud.board
	board.set_process(false)
	board.reduced_feedback=false;board.fast_forward=false
	board.hero_action="aim";board.flash=0;board.shot_power=0
	board._update_weapon_actor()
	var actor=board.weapon_viewport.get_node("Actor")
	actor.hide()
	board.weapon_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	board.queue_redraw()
	await settle()
	var empty:=root.get_texture().get_image()
	actor.show()
	board.weapon_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	board.queue_redraw()
	await settle()
	var aim:=root.get_texture().get_image()
	var area:=boots_area(board)
	var origin:=foreground_x(aim,empty,area)
	var chest:=chest_area(board)
	var chest_origin:=foreground_x(aim,empty,chest)
	check(is_finite(origin),"actual boot pixels visible "+gun+str(extent))
	check(is_finite(chest_origin),"actual chest pixels visible "+gun+str(extent))
	var model_before: String=c.model.serialized_state()
	for power in [0.0,1.0]:
		board.hero_action="fire";board.flash=1;board.shot_power=power
		board._update_weapon_actor();board.queue_redraw()
		await settle()
		var kick:=root.get_texture().get_image()
		var moved:=foreground_x(kick,empty,area)-origin
		var chest_moved:=foreground_x(kick,empty,chest)-chest_origin
		check(is_finite(moved) and absf(moved)<0.25,"rendered boots stay planted on ordinary and amplified attacks "+gun+str(power)+str(extent))
		check(is_finite(chest_moved) and chest_moved<=-1.0,"rendered chest receives ordinary and amplified recoil "+gun+str(power)+str(extent))
		measurements.append({"gun":gun,"viewport":str(extent),"power":power,"boots_dx":moved,"chest_dx":chest_moved,"muzzle":str(board.player_muzzle()),"recoil":str(board._recoil())})
		if power==0.0:
			aim.save_png(output.path_join("aim_%s_%dx%d.png"%[gun,extent.x,extent.y]))
			kick.save_png(output.path_join("kick_%s_%dx%d.png"%[gun,extent.x,extent.y]))
	board.reduced_feedback=true
	board._update_weapon_actor();board.queue_redraw()
	await settle()
	check(board._recoil()==Vector2.ZERO,"reduced feedback retains stationary body")
	check(c.model.serialized_state()==model_before,"visual probes preserve combat and random state")

func record_recoil() -> void:
	if not recording or not is_instance_valid(host.campaign_hud):return
	var board=host.campaign_hud.board
	if board.hero_action!="fire" or board.flash<=0.4:return
	var actor=board.weapon_viewport.get_node("Actor")
	shot_rows.append({"gun":actor.gun_id,"mode":current_mode,"flash":board.flash,"kick":actor.recoil_amount,"moving":not board._recoil().is_zero_approx(),"recoil":str(board._recoil())})

func actual_shot(gun: String, extent: Vector2i, reduced: bool, speed: float) -> void:
	root.size=extent
	var c=make(gun,"plain")
	await mount(c);host.save_enabled=false
	var board=host.campaign_hud.board
	var settings=host.campaign_hud.hud.feedback
	settings.preferences.data.motion="instant" if reduced else "fast" if speed<0.9 else "normal"
	settings.preferences.data.effects_volume=0.0
	settings.configure()
	current_mode="reduced" if reduced else "fast" if speed<0.9 else "normal"
	var oracle=Model.new();oracle.s=c.model.s.duplicate(true)
	check(oracle.fire(),"oracle fires "+gun)
	var start:=shot_rows.size()
	recording=true
	await tap("Fire")
	recording=false
	check(canonical(c.model.s)==canonical(oracle.s),"public fire keeps exact calculation and random state "+gun+current_mode)
	var rows:=shot_rows.slice(start)
	check(not rows.is_empty() or reduced,"real shot presents release frames outside instant mode "+gun+current_mode)
	check(rows.any(func(row):return row.moving)!=reduced,"real shot obeys motion preference "+gun+current_mode)
	check(board._recoil()==Vector2.ZERO and is_zero_approx(board.flash),"actual shot settles to rest "+gun+current_mode)
	await capture("settled_%s_%s"%[gun,current_mode])

func run() -> void:
	output=OS.get_environment("QA_OUTPUT_DIR")
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/recoil_20261120/"):quit(2);return
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1
	Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(record_recoil)
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		for gun in Content.GUNS:
			await rendered_probe(gun,extent)
			if OS.get_environment("QA_RECOIL_BEFORE")!="1":
				await actual_shot(gun,extent,false,1.0 if extent.x==1280 else 0.55)
	if OS.get_environment("QA_RECOIL_BEFORE")!="1":
		for gun in Content.GUNS:await actual_shot(gun,Vector2i(844,390),true,0.55)
	RenderingServer.frame_post_draw.disconnect(record_recoil)
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"rendered":measurements,"real_shots":shot_rows},"  "))
	print("WEAPON RECOIL UI checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
