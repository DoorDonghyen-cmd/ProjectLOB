extends "res://tests/boss_signals_ui.gd"
var device_rows: Array=[]
var saved_frames: Array[Image]=[]
var capture_device:=false
var bucket_before:=-1
var live_spec:=""

func make_spec(spec: String):
	var c=Cases.make(3 if spec.begins_with("noble") else 4,1,"elite" if spec.ends_with("elite") else "boss","single",17)
	var e: Dictionary=c.model.s.enemies[0]
	c.model.s.heat=5
	if spec.begins_with("noble"):
		e.barrier=0;e.exposure_left=1
		if e.has("shield_open_left"):e.shield_open_left=0
		if spec=="noble_open":
			e.barrier=e.barrier_max;e.exposure_left=0;e.shield_open_left=1
	else:
		e.command_left=1
		e.command_order="shield" if spec in ["central_shield","central_fizzle","central_empty"] else "advance"
		if e.command_order=="shield":e.barrier=0 if spec=="central_fizzle" else maxi(1,int(e.barrier_max)-1)
		if spec=="central_empty":
			e.barrier=0;e.central_version=3;e.erase("final_command_version")
			check(preload("res://redesign/central_guard.gd").valid(e),"supported legacy personal-shield source is valid")
	if spec.ends_with("blocked"):e.jammed=1;e.disrupted=true
	c.sync_combat()
	return c

func observe_device() -> void:
	if not capture_device or not is_instance_valid(host.campaign_hud):return
	var bucket:=int(Time.get_ticks_msec()/66)
	if bucket==bucket_before:return
	bucket_before=bucket
	var b=host.campaign_hud.board
	var row: Dictionary={"case":live_spec,"frame":saved_frames.size(),"motion":b.pattern_motion.duplicate(true),"barrier":b.enemies[0].get("barrier",0),"exposure":b.enemies[0].get("exposure_left",-1),"order":b.enemies[0].get("command_order",""),"left":b.enemies[0].get("command_left",-1),"distance":b.enemies[0].distance,"issuing":b.get("issuing")}
	if revised:
		row.receipts=b.device_receipts.duplicate(true);row.source_layer=b.actor_layer(0)
		if live_spec.begins_with("central") and b.pattern_motion.has(0):check(b.actor_layer(0)==7,"issuing source stays visible without moving its distance")
	check(is_equal_approx(Engine.time_scale,1.0),"local device motion leaves engine clock alone")
	device_rows.append(row);saved_frames.append(root.get_texture().get_image())

func run_case(spec: String, mode: String, extent: Vector2i) -> void:
	root.size=extent
	var c=make_spec(spec)
	await mount(c);host.save_enabled=false
	var feedback=host.campaign_hud.hud.feedback
	feedback.preferences.data.motion="normal" if mode=="skip" else mode;feedback.preferences.data.effects_volume=0.0;feedback.configure()
	var b=host.campaign_hud.board
	if mode=="skip":b.fast_forward=true
	label="%s_%dx%d_%s"%[spec,extent.x,extent.y,mode];live_spec=label
	await capture(label+"_ready")
	if revised:
		var actors: Dictionary=b.house_sprites if spec.begins_with("noble") else b.guard_sprites
		var device=actors[0].get_node("CommandDevice")
		if spec.ends_with("blocked"):check(not device.pending_signal,"blocked device does not promise imminent activation "+label)
		if mode=="instant":check(device.stage.is_empty() and device.pending_signal,"reduced motion retains static readiness "+label)
	saved_frames.clear();bucket_before=-1
	capture_device=mode=="normal" and extent.x==1920
	await command(c,"Cool")
	capture_device=false
	if not saved_frames.is_empty():
		var dest:=output.path_join(label);DirAccess.make_dir_recursive_absolute(dest)
		for i in range(saved_frames.size()):saved_frames[i].save_png(dest.path_join("%03d.png"%i))
	await capture(label+"_result")
	if revised:
		check(b.device_receipts.is_empty(),"command/lock recipients clear "+label)
		if spec.ends_with("blocked"):
			check(not b.visual_events.any(func(e):return str(e.get("action",""))=="rearm" or (str(e.kind)=="central_command" and bool(e.released))),"blocked clock creates no release "+label)
		if spec in ["central_fizzle","central_empty"]:check(not b.visual_events.any(func(e):return str(e.kind)=="central_shield"),"zero barrier creates no successful refill "+label)
		if spec=="central_empty":check(not b.visual_events.any(func(e):return str(e.kind)=="pull"),"ineffective legacy shield command has no movement recipient")
		await command(c,"Reload")
		check(b.device_receipts.is_empty(),"multi-action exchange clears device receipts "+label)
		check(b.actor_layer(0)<7,"source depth returns to ordinary order "+label)
		var actors: Dictionary=b.house_sprites if spec.begins_with("noble") else b.guard_sprites
		var device=actors[0].get_node("CommandDevice")
		device.configure(str(c.model.s.enemies[0].species),Vector2(100,100),1.0,{"stage":"command_release","progress":0.5},true,"advance")
		b.sync(c.model.s)
		check(device.stage.is_empty() and not device.visible and not device.pending_signal,"sync clears source device immediately "+label)
	case_rows.append({"label":label,"species":c.model.s.enemies[0].species,"frames":saved_frames.size(),"phase":c.model.s.phase})
	print("CASE "+label)

func contact_registration() -> void:
	var Device=preload("res://redesign/enemy_command_device.gd")
	var NobleArt=preload("res://redesign/noble_art.gd")
	var CentralArt=preload("res://redesign/central_art.gd")
	var device=Device.new()
	for id in ["cupronickel_marquis","chief_servant","tower_ruler","guard_captain"]:
		for frame in range(3 if id in ["cupronickel_marquis","chief_servant"] else 1):
			var pose: Dictionary=NobleArt.pose(id,frame) if id in ["cupronickel_marquis","chief_servant"] else CentralArt.pose(id)
			device.configure(id,pose.source.size,1.0,{},true,"advance",frame)
			var image: Image=pose.texture.get_image()
			for point in device.contact_points():
				var p: Vector2=(pose.source.position+point*pose.source.size).round()
				check(image.get_pixelv(Vector2i(p)).a>=0.5,"registered contact lies on opaque source joint "+id+str(frame))
	device.free()

func source_death(region: int) -> void:
	var c=Cases.make(region,1,"boss","single",17)
	Cases.load_deck(c.model,Array(["basic","basic","basic","basic","basic","basic","basic","basic","basic","basic","basic","basic","basic","basic"]),17)
	c.model.s.enemies.resize(1);c.model.s.reinforcements=[]
	var e: Dictionary=c.model.s.enemies[0]
	e.hp=1;e.def=0;e.barrier=0
	if region==3:e.exposure_left=1;e.shield_open_left=0
	else:e.command_left=1
	c.sync_combat();await mount(c);host.save_enabled=false
	host.campaign_hud.select_budget(1);label="source_death_%d"%region
	var b=host.campaign_hud.board
	var actors: Dictionary=b.house_sprites if region==3 else b.guard_sprites
	var device_ref: WeakRef=weakref(actors[0].get_node("CommandDevice"))
	var oracle=Model.new();oracle.s=c.model.s.duplicate(true)
	check(oracle.fire(),"source death uses a legal public shot")
	await tap("Fire")
	check(canonical(c.model.s)==canonical(oracle.s),"source death preserves complete result/history/RNG")
	check(int(c.model.s.enemies[0].hp)==0,"prepared source is actually defeated")
	if is_instance_valid(b):
		check(b.pattern_motion.is_empty() and b.device_receipts.is_empty(),"dead prepared source has no pending command or relock")
		check(not b.visual_events.any(func(row):return str(row.kind)=="central_command" or str(row.get("action",""))=="rearm"),"dead source emits no command/relock receipt")
	else:
		check(device_ref.get_ref()==null and not is_instance_valid(host.campaign_hud),"battle completion frees the prepared device with its HUD")

func earned_save() -> void:
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/ammo_growth_final_command_20261123/cases.json")))
	var item: Dictionary=index.cases.filter(func(row):return str(row.gun)=="single")[0]
	var c=Live.new()
	if not check(c.restore(item.source),"actual earned final entry restores"):return
	await mount(c);host.save_enabled=false;label="earned_final"
	host.campaign_hud.select_budget(1)
	await command(c,"Fire")
	if int(c.model.s.heat)>0:await command(c,"Cool")
	var path:=output.path_join("earned_resume.json");var restored=Live.new()
	check(c.save(path)==OK and restored.restore(path) and canonical(c.model.s)==canonical(restored.model.s),"earned final state/history/RNG resumes after actual input")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/command_devices_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");revised=OS.get_environment("QA_DEVICE_STAGE")=="after"
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1.0;Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(observe_device)
	if revised:contact_registration()
	if OS.get_environment("QA_DEVICE_CHECKS")!="1":
		for spec in ["noble_relock","central_advance","central_shield"]:await run_case(spec,"normal",Vector2i(1920,1080))
	if revised:
		for spec in ["noble_relock","central_advance","central_shield","noble_open","noble_blocked","central_blocked","central_fizzle","central_empty","noble_elite","central_elite"]:
			await run_case(spec,"fast",Vector2i(1280,800))
		for spec in ["noble_relock","central_advance"]:
			for mode in ["instant","skip"]:await run_case(spec,mode,Vector2i(1280,800))
		await earned_save()
		await source_death(3);await source_death(4)
	if is_instance_valid(host):host.free()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":case_rows,"frames":device_rows},"\t"))
	print("COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
