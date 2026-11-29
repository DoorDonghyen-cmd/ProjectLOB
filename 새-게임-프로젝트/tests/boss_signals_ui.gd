extends "res://tests/campaign_magazine_ui.gd"
## Authored regional fixtures; public commands compare the full real resolver state.
const Cases=preload("res://tests/faction_combat_cases.gd")
const Live=preload("res://redesign/live_campaign.gd")
var revised:=false
var recording:=false
var label:=""
var last_frame:=-1
var native_frames: Array[Image]=[]
var rows: Array=[]
var case_rows: Array=[]

func observe_boss() -> void:
	if not recording or not is_instance_valid(host.campaign_hud):return
	var bucket:=int(Time.get_ticks_msec()/66)
	if bucket==last_frame:return
	last_frame=bucket
	var b=host.campaign_hud.board
	var e: Dictionary=b.enemies[0]
	var row: Dictionary={"case":label,"frame":native_frames.size(),"turn":b.reload_tick,"march":b.march_phase,"distance":e.distance,"rush":e.get("rush_phase",-1),"windup":e.get("windup",-1),"recovering":e.get("recovering",false),"leap_left":e.get("leap_left",-1),"bounds":str(b.actor_pick_rect(0))}
	if revised:
		row.motion=b.pattern_motion.duplicate(true)
	check(is_equal_approx(Engine.time_scale,1.0),"presentation leaves engine time scale alone")
	rows.append(row)
	native_frames.append(root.get_texture().get_image())

func fixture(region: int, role: String):
	var c=Cases.make(region,1,role,"single",17)
	var deck: Array=[]
	for i in range(14):deck.append("basic")
	Cases.load_deck(c.model,deck,17)
	for e in c.model.s.enemies:
		e.hp=500;e.max_hp=500;e.distance+=32
	c.sync_combat()
	return c

func command(c, id: String) -> void:
	var oracle=Model.new();oracle.s=c.model.s.duplicate(true)
	var legal: bool=oracle.fire() if id=="Fire" else oracle.cool_magazine() if id=="Cool" else oracle.reload_magazine()
	if not check(legal,"legal public command "+id+label):return
	await tap(id)
	check(canonical(c.model.s)==canonical(oracle.s),"full state/history/RNG exact "+id+label)
	var b=host.campaign_hud.board
	if revised:check(b.pattern_motion.is_empty(),"transient action clears "+id+label)
	check(canonical(b.enemies)==canonical(c.model.s.enemies),"view returns to resolved enemy state "+id+label)

func inspect(region: int, role: String, mode: String, extent: Vector2i) -> void:
	root.size=extent
	var c=fixture(region,role)
	await mount(c);host.save_enabled=false
	var feedback=host.campaign_hud.hud.feedback
	feedback.preferences.data.motion="normal" if mode=="skip" else mode;feedback.preferences.data.effects_volume=0.0;feedback.configure()
	var b=host.campaign_hud.board
	b.speed_scale=feedback.preferences.motion_scale()
	if mode=="skip":b.fast_forward=true
	host.campaign_hud.select_budget(1)
	label="region%d_%s_%dx%d_%s"%[region,role,extent.x,extent.y,mode]
	await capture(label+"_start")
	native_frames.clear();last_frame=-1
	recording=mode=="normal" and extent.x==1920
	for id in ["Fire","Fire","Cool","Reload","Fire"]:
		await command(c,id)
		await capture(label+"_"+str(c.model.s.turns))
	recording=false
	if not native_frames.is_empty():
		var dest:=output.path_join(label)
		DirAccess.make_dir_recursive_absolute(dest)
		for i in range(native_frames.size()):native_frames[i].save_png(dest.path_join("%03d.png"%i))
	# A jumped regional art fixture has no legal route history. Save validation
	# belongs to the independently earned live campaign below, not this fixture.
	case_rows.append({"label":label,"species":c.model.s.enemies[0].species,"frames":native_frames.size(),"turns":c.model.s.turns,"phase":c.model.s.phase})
	print("CASE "+label)

func natural_save_roundtrip() -> void:
	var c=Live.new()
	c.draw_seed_for_replay=func():return "731043"
	c.start("single",731042,0,"balanced",c.Content.RouteMap.VERSION,"work",true)
	while c.departure_pending():c.advance_departure(false)
	var nodes: Array=c.choices().filter(func(n):return str(n.kind)=="combat")
	check(not nodes.is_empty() and c.enter(int(nodes[0].id)),"natural current first fight")
	await mount(c);host.save_enabled=false
	label="natural_first_fight"
	host.campaign_hud.select_budget(1)
	for id in ["Fire","Cool","Reload"]:await command(c,id)
	var path:=output.path_join("natural_resume.json")
	var restored=Live.new()
	check(c.save(path)==OK and restored.restore(path) and canonical(restored.model.s)==canonical(c.model.s),"natural campaign full state saves and resumes")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/boss_signals_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");revised=OS.get_environment("QA_BOSS_STAGE")=="after"
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1.0
	Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(observe_boss)
	if OS.get_environment("QA_BOSS_MODES_ONLY")!="1":
		for entry in [[0,"boss"],[1,"boss"],[1,"elite"],[2,"boss"],[2,"elite"]]:
			await inspect(entry[0],entry[1],"normal",Vector2i(1920,1080))
	if revised:
		for entry in [[0,"boss"],[1,"boss"],[2,"elite"]]:
			for mode in ["fast","skip","instant"]:await inspect(entry[0],entry[1],mode,Vector2i(1280,800))
		await natural_save_roundtrip()
	if is_instance_valid(host):host.free()
	var f:=FileAccess.open(output.path_join("result.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":case_rows,"frames":rows},"\t"));f.close()
	print("COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
