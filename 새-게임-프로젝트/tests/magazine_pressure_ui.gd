extends "res://tests/campaign_magazine_ui.gd"
const Trial=preload("res://redesign/samples/magazine_pressure/model.gd")
var runs:Array=[]

func open_trial(gun:String="single",timed:bool=true) -> void:
	if is_instance_valid(host):host.free()
	host=load("res://redesign/samples/magazine_pressure/preview.tscn").instantiate()
	host.manual_clock=true;root.add_child(host);await settle();host.suspended=false
	host.start_trial(gun,timed);await settle()
	host.campaign_hud.board.speed_scale=0.01

func settled_action() -> void:
	var started:=Time.get_ticks_msec()
	while host.busy and Time.get_ticks_msec()-started<15000:await process_frame
	check(not host.busy,"pressure replay completes")
	await settle()

func pairs() -> void:
	for gun in ["single","amplifier","deadbolt"]:
		var first:Dictionary={}
		for timed in [false,true]:
			await open_trial(gun,timed)
			var m=host.model
			if not timed:first=canonical(m.s)
			else:check(canonical(m.s)==first,"same initial deck/actors/RNG across modes "+gun)
			var before:Dictionary=m.s.duplicate(true)
			host.campaign_hud.advance_pressure(100.0)
			check(canonical(m.s)==canonical(before),"no pre-fire time pressure "+gun)
			var expected=Model.new();expected.s=m.s.duplicate(true);check(expected.fire(),"native first fire legal "+gun)
			await tap("Fire")
			check(canonical(m.s)==canonical(expected.s),"rapid first fire costs exactly existing action "+gun)
			if m.s.phase!="ready":continue
			var initial_turns:int=m.s.turns
			host.campaign_hud.advance_pressure(3.1);await settled_action()
			check(int(m.s.turns)==initial_turns+(1 if timed else 0),"idle adds only one enemy action in timed mode "+gun)
			check(is_equal_approx(Engine.time_scale,1.0),"global clock untouched")
			runs.append({"gun":gun,"timed":timed,"phase":m.s.phase,"turns":m.s.turns,"extra":host.clock.idle_ticks})

func transitions() -> void:
	print("PHASE transitions")
	await open_trial()
	await tap("Fire")
	if not check(host.model.s.phase=="ready","transition case survives first shot"):return
	var hud=host.campaign_hud
	hud.advance_pressure(0.8)
	var left:float=host.clock.remaining
	await tap("Bag");hud.advance_pressure(50.0)
	check(is_equal_approx(host.clock.remaining,left),"detail pauses without deadline reset")
	await capture("detail_paused");await tap("CloseDetail")
	host._notification(NOTIFICATION_APPLICATION_FOCUS_OUT);hud.advance_pressure(50.0)
	check(is_equal_approx(host.clock.remaining,left),"focus loss cannot consume time")
	host._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	var old:Dictionary=host.model.s.duplicate(true)
	await tap("Cool")
	var expected=Model.new();expected.s=old;check(expected.cool_magazine(),"native cool legal")
	check(canonical(host.model.s)==canonical(expected.s) and host.clock.stage=="active" and is_equal_approx(host.clock.remaining,left),"cool retains deadline and native cost")
	# While a real shot is replaying, a large presentation interval cannot charge
	# an additional enemy action. The normal view duration is deliberately kept.
	hud.board.speed_scale=1.0
	hud.fire()
	if check(hud.busy,"real shot owns the presentation lock"):
		var during:Dictionary=host.model.s.duplicate(true);var remaining:float=host.clock.remaining
		hud.advance_pressure(50.0)
		check(canonical(host.model.s)==canonical(during) and is_equal_approx(host.clock.remaining,remaining),"long FX never doubles the paid enemy cost")
	await settled_action()
	if not is_instance_valid(host.campaign_hud) or host.model.s.phase!="ready":return
	hud=host.campaign_hud;hud.board.speed_scale=0.01
	await tap("Reload")
	check(host.clock.stage=="planning" and host.clock.remaining==3.0,"paid reload restores preparation")
	await capture("reload_planning")
	await tap("Fire");hud=host.campaign_hud;hud.advance_pressure(0.7);host._persist()
	print("PHASE save active")
	var state=canonical(host.model.s);var clock=host.clock.snapshot()
	host._to_menu();await settle()
	check(host.resume_trial(),"trial uses real campaign/model validators for saved continuation")
	print("PHASE restored")
	await settle()
	check(canonical(host.model.s)==state and host.clock.snapshot()==clock,"exact active deadline/model/history/RNG resume")

func empty_and_terminal() -> void:
	print("PHASE exhaustion")
	await open_trial()
	# Controlled durability/distance fixture only for legal magazine exhaustion.
	for e in host.model.s.enemies:e.hp=500;e.max_hp=500;e.distance=100
	host.campaign_hud.refresh()
	for i in range(8):
		print("EXHAUST ",i," size=",host.model.s.magazine.size())
		if host.model.s.magazine.size()<=1:break
		host.campaign_hud.select_budget(1,false);await tap("Fire")
	if host.model.s.magazine.size()==1:
		await tap("Select0");await tap("EjectToggle")
	check(host.model.s.magazine.size()==1 and host.clock.stage=="active","Rivet preserves its native back-of-magazine move without pausing")
	await tap("Fire")
	check(host.model.s.magazine.is_empty() and host.clock.stage=="active","firing the last round cannot create a safe pause")
	var turns:int=host.model.s.turns
	host.campaign_hud.advance_pressure(3.1);await settled_action()
	check(int(host.model.s.turns)==turns+1,"empty magazine still pays idle threat")
	await tap("Reload");check(host.clock.stage=="planning","empty magazine regains preparation only after actual swap")
	await open_trial("amplifier")
	for e in host.model.s.enemies:e.hp=500;e.max_hp=500;e.distance=100
	host.campaign_hud.refresh()
	for i in range(8):
		if host.model.s.magazine.size()<=1:break
		await tap("Fire")
	await tap("Select0");await tap("EjectToggle")
	check(host.model.s.magazine.is_empty() and host.clock.stage=="active","Spike really ejects its last round while pressure stays active")
	await open_trial()
	var e:Dictionary=host.model.s.enemies[0];e.distance=1;e.speed=2
	host.campaign_hud.refresh();host.clock.fired();host.campaign_hud.advance_pressure(3.1);await settled_action()
	check(host.model.s.phase=="lost" and host.clock.stage=="ended","idle contact really loses and stops the clock")
	await capture("idle_contact_loss")
	# Terminal burn is a controlled event/teardown fixture, not an earned win.
	await open_trial()
	host.model.s.reinforcements=[];host.model.s.projectiles=[]
	for enemy in host.model.s.enemies:enemy.hp=0
	host.model.s.enemies[0].hp=1;host.model.s.enemies[0].burn=1
	host.campaign_hud.refresh();host.clock.fired();host.campaign_hud.advance_pressure(3.1);await settled_action()
	check(host.model.s.phase in ["reward","won"] and host.clock.stage=="ended","idle burn can finish the battle without another shot")
	check(is_instance_valid(host.setup) and not is_instance_valid(host.campaign_hud),"terminal win returns to trial settings without live pressure")
	await capture("idle_burn_win")

func native_tick() -> void:
	print("PHASE native timer")
	await open_trial()
	host.campaign_hud.board.speed_scale=1.0
	await tap("Fire")
	var turns:int=host.model.s.turns
	await capture("active_before_wait")
	host.manual_clock=false;host.suspended=false
	var started:=Time.get_ticks_msec()
	while host.model.s.turns==turns and Time.get_ticks_msec()-started<6000:await process_frame
	host.manual_clock=true
	await settled_action()
	check(host.model.s.turns==turns+1,"native process timer advances after waiting")
	await capture("active_after_wait")

func run() -> void:
	ProjectSettings.set_setting("debug/gdscript/warnings/enable",false)
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/magazine_pressure_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	if OS.get_environment("QA_PRESSURE_EXIT_PROBE")=="1":
		await open_trial();host.queue_free();host=null;await settle()
		print("MAGAZINE PRESSURE EXIT COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1);return
	host=load("res://redesign/samples/magazine_pressure/preview.tscn").instantiate()
	host.manual_clock=true;root.add_child(host);await settle();await capture("setup")
	for id in ["TrialGun","TrialMode","TrialStart","TrialQuit"]:
		var control:Control=host.find_child(id,true,false)
		check(control!=null and Rect2(Vector2.ZERO,root.size).encloses(control.get_global_rect()),"setup input within window "+id)
	await open_trial();await capture("ready")
	for dimensions in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size=dimensions;await settle()
		var row:Control=host.find_child("PressureClock",true,false)
		check(Rect2(Vector2.ZERO,root.size).encloses(row.get_global_rect()),"clock within window "+str(dimensions))
		check(not row.get_global_rect().intersects(host.campaign_hud.node("EjectToggle").get_global_rect()),"clock avoids eject input "+str(dimensions))
		if dimensions.x==1920:await capture("ready_1920")
	await pairs();await transitions();await empty_and_terminal();await native_tick()
	if is_instance_valid(host):host.queue_free();host=null
	await settle()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"runs":runs},"\t"))
	print("MAGAZINE PRESSURE UI COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
