extends "res://tests/boss_signals_ui.gd"
var expected_ticks: Array=[]
var phase_before:=0
var checked_ticks:=0
var tick_rows: Array=[]

func tick_receipt(event: Dictionary) -> void:
	if str(event.kind)!="turn_complete":return
	var tick:=int(event.turn)
	var shown: Dictionary=event.shown_enemies[0]
	var moves:=expected_ticks.filter(func(e):return str(e.kind)=="move" and int(e.target)==0 and int(e.turn)<=tick)
	if str(shown.species)=="slum_chieftain":
		tick_rows.append({"case":label,"tick":tick,"before":phase_before,"moves":moves.size(),"shown":shown.rush_phase,"receipts":expected_ticks})
		check(int(shown.rush_phase)==(phase_before+moves.size())%4,"chief clock follows real receipt %s tick%d before%d moves%d shown%d"%[label,tick,phase_before,moves.size(),int(shown.rush_phase)])
	for row in expected_ticks:
		if int(row.turn)!=tick or int(row.get("target",-1))!=0:continue
		if str(row.kind)=="foundry_state":check(int(shown.windup)==int(row.windup) and bool(shown.recovering)==bool(row.recovering),"foundry shown clock matches resolved tick")
		if str(row.kind)=="garden_state":check(int(shown.leap_left)==int(row.left) and bool(shown.recovering)==bool(row.recovering),"garden shown clock matches resolved tick")
	checked_ticks+=1

func edge(region: int, kind: String, mode: String) -> void:
	root.size=Vector2i(1280,800)
	var c=fixture(region,"boss")
	c.model.s.enemies.resize(1);c.model.s.reinforcements=[]
	var e: Dictionary=c.model.s.enemies[0]
	if region==0:e.rush_phase=2
	if region==1:e.windup=int(e.windup_max)-1
	if region==2:e.leap_left=1
	if kind=="blocked":e.jammed=1;e.disrupted=true
	if kind=="death":e.hp=1;e.def=0;e.barrier=0
	c.model.s.heat=5
	c.sync_combat();await mount(c);host.save_enabled=false
	var feedback=host.campaign_hud.hud.feedback
	feedback.preferences.data.motion=mode;feedback.preferences.data.effects_volume=0.0;feedback.configure()
	var b=host.campaign_hud.board
	label="edge_%d_%s_%s"%[region,kind,mode]
	if mode=="instant":
		check(b.human_frame(0)==1 if region==0 else b.machine_frame(0)==1 if region==1 else b.hunter_frame(0)==1,"static preparation survives reduced motion "+label)
	var oracle=Model.new();oracle.s=c.model.s.duplicate(true)
	phase_before=int(e.get("rush_phase",0))
	var id:="Fire" if kind=="death" else "Cool" if kind=="blocked" else "Reload"
	host.campaign_hud.select_budget(1)
	var legal: bool=oracle.fire() if id=="Fire" else oracle.cool_magazine() if id=="Cool" else oracle.reload_magazine()
	check(legal,"edge fixture action is legal "+label)
	var receipts: Array=oracle.s.history.filter(func(row):return row.detail.has("advance_events"))
	expected_ticks=receipts[-1].detail.advance_events if not receipts.is_empty() else []
	b.feedback_changed.connect(tick_receipt)
	await tap(id)
	check(canonical(c.model.s)==canonical(oracle.s),"edge public action preserves full state/history/RNG "+label)
	if not is_instance_valid(b):
		check(kind=="death" and str(c.model.s.phase) in ["reward","won"],"completed death exits the battlefield cleanly "+label)
		await capture(label)
		return
	check(b.pattern_motion.is_empty(),"interruption/death/reload leaves no pending action "+label)
	if kind=="blocked" and region in [1,2]:check(not b.visual_events.any(func(row):return str(row.kind) in ["foundry_surge"] or str(row.get("action",""))=="leap"),"blocked clock creates no release "+label)
	await capture(label)
	b.pattern_motion[0]={"stage":"travel","progress":0.5};b.sync(c.model.s)
	check(b.pattern_motion.is_empty(),"sync clears reused presentation state "+label)

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/boss_signals_20261125/edges/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");revised=true
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1.0;Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(observe_boss)
	# Re-capture the final chief attack pose; the first pass exposed its idle
	# frame during travel. The original baseline remains untouched.
	var quick:=OS.get_environment("QA_BOSS_QUICK")=="1"
	if not quick:
		await inspect(0,"boss","normal",Vector2i(1920,1080))
		await inspect(0,"boss","skip",Vector2i(1280,800))
	for region in range(1 if quick else 3):
		for kind in ["blocked","death","reload"]:await edge(region,kind,"instant" if kind=="reload" else "fast")
	if not quick:await natural_save_roundtrip()
	if is_instance_valid(host):host.free()
	FileAccess.open(output.path_join("quick_result.json" if quick else "result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"ticks":checked_ticks,"tick_rows":tick_rows,"cases":case_rows,"frames":rows},"\t"))
	print("COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
