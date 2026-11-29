extends "res://tests/campaign_magazine_ui.gd"
## Integrated presentation review. Actual model and inputs; no balance claim.
const Live=preload("res://redesign/live_campaign.gd")
const Cases=preload("res://tests/faction_combat_cases.gd")
var label:=""
var mode:="normal"
var revised:=false
var recording:=false
var collect_images:=false
var action_index:=0
var started:=0
var last_bucket:=-1
var frames:Array[Image]=[]
var trace:Array=[]
var actions:Array=[]
var runs:Array=[]
var previous_positions:Dictionary={}
var observed_concurrent:=false
var current_action:=""
var expected_swap_ticks:=0

class MovementProbe:
	extends "res://redesign/samples/ranged_battle_view.gd"
	var beats:Array=[]
	func _animate(duration:float,callback:Callable) -> void:
		callback.call(0.5)
		beats.append({"duration":duration,"projectiles":projectiles.duplicate(true)})
		callback.call(1.0)
	func _feedback(stage:String,detail:Dictionary={}) -> void:
		var event:=detail.duplicate(true);event.kind=stage;visual_events.append(event)
	func pressure_origin(_projectile:Dictionary) -> Dictionary:return {}

func movement_edges() -> void:
	for kind in ["four","ticks","arrival"]:
		var c=Cases.make(5,1,"boss","single",17)
		var state:Dictionary=c.model.s.duplicate(true)
		state.projectiles=[]
		for i in range(4):
			Model.Ranged._launch(state,0,0)
			state.projectiles[-1].distance=Model.Ranged.PROJECTILE_SPEED if kind=="arrival" else 80+i*4
		var view=MovementProbe.new()
		view.enemies=state.enemies.duplicate(true);view.projectiles=state.projectiles.duplicate(true)
		var events:Array=Model.Ranged.advance(state,0)
		if kind=="ticks":events.append_array(Model.Ranged.advance(state,1))
		await view._after_advance_tick(events)
		var beats:Array=view.beats.filter(func(beat):return is_equal_approx(float(beat.duration),0.28))
		check(beats.size()==(2 if kind=="ticks" else 1),"one movement beat per actual tick "+kind)
		check(canonical(view.projectiles)==canonical(state.projectiles),"all projectile endpoints exact "+kind)
		check(canonical(view.visual_events.filter(func(e):return e.kind=="projectile_move"))==canonical(events.filter(func(e):return e.kind=="projectile_move")),"movement receipts keep order and multiplicity "+kind)
		if kind=="arrival":check(state.phase=="lost" and view.projectiles.all(func(p):return is_zero_approx(float(p.distance))),"arrival is still a real terminal threat")
		else:
			for p in beats[0].projectiles:
				var original:Dictionary=events.filter(func(e):return e.kind=="projectile_move" and int(e.turn)==0 and int(e.target)==Model.Ranged.target_id(p))[0]
				check(is_equal_approx(float(p.distance),lerpf(float(original.from),float(original.to),0.5)),"four projectiles share the same eased midpoint "+kind)
		view.free()

func observe() -> void:
	if not recording or not is_instance_valid(host.campaign_hud):return
	var b=host.campaign_hud.board
	var points:Dictionary={}
	var moving:Array=[]
	for p in b.projectiles:
		var uid:=str(p.uid)
		points[uid]=float(p.distance)
		if previous_positions.has(uid) and not is_equal_approx(float(previous_positions[uid]),float(p.distance)):moving.append(uid)
	if moving.size()>1:observed_concurrent=true
	previous_positions=points.duplicate()
	check(is_equal_approx(Engine.time_scale,1.0),"presentation leaves global clock unchanged "+label)
	if revised and b.reload_tick>0:
		if current_action=="Reload":
			check(b.hero_action=="reload" and not b.cooling and b.reload_total==expected_swap_ticks,"whole separate swap stays reload for its actual ticks "+label)
			check(not b.get_node("HeatReadout").text.contains("추가 냉각"),"current swap never publishes legacy extra-cooling label "+label)
		elif current_action=="Cool" or b.cooling_cost>0:
			check(b.hero_action=="cooling" and b.cooling,"manual and forced cooling retain their cooling motion "+label)
	if mode in ["instant","skip"]:check(not b.hit_stop_active and b.shake_offset().is_zero_approx(),"reduced feedback stays stationary "+label)
	var bucket:=int(Time.get_ticks_msec()/100)
	var row:Dictionary={"ms":Time.get_ticks_msec()-started,"projectiles":points,"moving":moving,"hero":b.hero_action,"pulse":b.pulse,"target":b.float_target,"finish":b.finish_active,"pattern":b.pattern_motion.duplicate(true),"feedback":b.feedback_stage,"readouts":b.damage_popups.size()}
	if not moving.is_empty() or bucket!=last_bucket:trace.append(row)
	if collect_images and bucket!=last_bucket:
		frames.append(root.get_texture().get_image())
	last_bucket=bucket

func configure(c, extent:Vector2i, setting:String) -> void:
	root.size=extent
	await mount(c);host.save_enabled=false
	mode=setting
	var feedback=host.campaign_hud.hud.feedback
	feedback.preferences.data.motion="normal" if setting=="skip" else setting
	feedback.preferences.data.effects_volume=0.0;feedback.configure()
	var b=host.campaign_hud.board
	b.speed_scale=feedback.preferences.motion_scale()
	if setting=="skip":b.fast_forward=true

func perform(c, id:String, amount:int=1) -> void:
	var b=host.campaign_hud.board
	if id=="Fire":host.campaign_hud.select_budget(amount,false)
	var oracle=Model.new();oracle.s=c.model.s.duplicate(true)
	var legal:bool=oracle.fire() if id=="Fire" else oracle.cool_magazine() if id=="Cool" else oracle.reload_magazine()
	if not check(legal,"legal "+label+" "+id):return
	var detail:Dictionary=oracle.last_reload_detail if id=="Reload" else oracle.s.history.back().detail
	var events:Array=detail.get("advance_events",[])
	var groups:Dictionary={}
	for event in events:
		if str(event.kind)=="projectile_move":
			var key:=str(event.turn)
			if not groups.has(key):groups[key]=[]
			groups[key].append(event.target)
	frames.clear();trace.clear();previous_positions.clear();last_bucket=-1;observed_concurrent=false
	current_action=id;expected_swap_ticks=int(oracle.s.turns)-int(c.model.s.turns)
	started=Time.get_ticks_msec();recording=true
	await tap(id)
	recording=false
	var elapsed:=Time.get_ticks_msec()-started
	check(canonical(c.model.s)==canonical(oracle.s),"full state/history/RNG exact "+label+id)
	if is_instance_valid(host.campaign_hud):
		b=host.campaign_hud.board
		check(b.pattern_motion.is_empty() and b.damage_popups.is_empty() and not b.hit_stop_active and b.bullet.is_empty(),"all action transients settle "+label+id)
		check(canonical(b.enemies)==canonical(c.model.s.enemies),"visible final actors exact "+label+id)
		var kinds:Array=["projectile_move","projectile_launch","ranged_prepare","ranged_recover"]
		var shown:Array=b.visual_events.filter(func(e):return str(e.kind) in kinds)
		# Forced cooling is a second, separate playback in the real controller.
		var shown_events:Array=detail.forced_cooling.advance_events if not detail.get("forced_cooling",{}).is_empty() else events
		check(canonical(shown)==canonical(shown_events.filter(func(e):return str(e.kind) in kinds)),"latest replay movement/launch/recovery order and birth tick stay exact "+label+id)
	var multi:bool=groups.values().any(func(group):return group.size()>1)
	if revised and multi and mode not in ["instant","skip"]:check(observed_concurrent,"same tick projectiles move together "+label+id)
	var image_dir:=""
	if not frames.is_empty():
		image_dir="%s_%02d_%s"%[label,action_index,id]
		var dest:=output.path_join(image_dir);DirAccess.make_dir_recursive_absolute(dest)
		# Repeated captures must not retain the previous take's longer tail.
		for file in DirAccess.open(dest).get_files():
			if file.ends_with(".png"):DirAccess.remove_absolute(dest.path_join(file))
		for i in range(frames.size()):frames[i].save_png(dest.path_join("%03d.png"%i))
	var row:Dictionary={"case":label,"action":id,"amount":amount,"index":action_index,"elapsed_ms":elapsed,"capture":collect_images,"mode":mode,"groups":groups,"concurrent":observed_concurrent,"frames":image_dir,"image_count":frames.size(),"trace":trace.duplicate(true),"phase":c.model.s.phase}
	actions.append(row)
	print("ACTION %s %s ms=%d concurrent=%s groups=%s phase=%s"%[label,id,elapsed,observed_concurrent,str(groups),c.model.s.phase])
	action_index+=1

func salvo(extent:Vector2i, setting:String) -> void:
	# Regional art state: unchanged authored boss/escorts and real two-shot resolver.
	var c=Cases.make(5,1,"boss","single",17)
	for e in c.model.s.enemies:e.distance+=32
	c.model.s.enemies[0].ranged_phase="prepare";c.model.s.enemies[0].ranged_left=1
	c.model.s.heat=7;c.sync_combat()
	label="salvo_%dx%d_%s"%[extent.x,extent.y,setting];action_index=0
	await configure(c,extent,setting)
	await perform(c,"Cool")
	await perform(c,"Reload")
	check(actions.back().groups.values().any(func(group):return group.size()==2),"real first and second launch share a later movement tick "+label)
	# Both full clips have an interception/shot, heat servicing and the next action.
	await perform(c,"Fire")
	if c.model.s.phase=="ready" and int(c.model.s.heat)>0:await perform(c,"Cool")
	# Jumped regional art states are not campaign-valid saves. The two actual
	# campaign runs below exercise persistence without forged route histories.
	runs.append({"case":label,"kind":"controlled current regional art fixture","phase":c.model.s.phase,"actions":action_index})

func whole_fight(earned:bool,extent:Vector2i) -> void:
	var c=Live.new()
	if earned:
		var index:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/ammo_growth_final_command_20261123/cases.json")))
		var item:Dictionary=index.cases.filter(func(row):return row.gun=="single")[0]
		if not check(c.restore(item.source),"actual earned final combat restores"):return
	else:
		c.draw_seed_for_replay=func():return "731043"
		c.start("single",731042,0,"balanced",c.Content.RouteMap.VERSION,"work",true)
		while c.departure_pending():c.advance_departure(false)
		var choices:Array=c.choices().filter(func(n):return n.kind=="combat")
		if not check(not choices.is_empty() and c.enter(int(choices[0].id)),"actual current new-run entry"):return
	label=("earned_final" if earned else "natural_opening")+"_%dx%d"%[extent.x,extent.y];action_index=0
	await configure(c,extent,"normal")
	var before_actions:=actions.size()
	for step in range(60):
		if c.model.s.phase!="ready":break
		var id:="Fire"
		if c.model.s.magazine.is_empty():id="Reload"
		elif int(c.model.s.heat)>=Model.Content.heat_limit(c.model.s)-4:id="Cool"
		await perform(c,id,2)
	check(c.model.s.phase!="ready","whole battle reaches its actual terminal outcome "+label)
	# Existing acquired saves remain campaign-valid; nothing from the art state is saved here.
	var path:=output.path_join(label+"_resume.json");var restored=Live.new()
	check(c.save(path)==OK and restored.restore(path),"actual campaign saves/restores "+label)
	check(canonical(restored.model.s)==canonical(c.model.s),"full campaign combat resumes exact "+label)
	runs.append({"case":label,"kind":"existing earned inventory" if earned else "current new run","phase":c.model.s.phase,"actions":actions.size()-before_actions,"policy":"fixed two-shot; cool at limit-4; swap empty; no future-draw search; not a balance proof"})

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/combat_flow_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");revised=OS.get_environment("QA_FLOW_STAGE")=="after"
	collect_images=OS.get_environment("QA_FLOW_CAPTURE")=="1"
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(observe)
	if OS.get_environment("QA_FLOW_MODES")=="1":
		if revised:await movement_edges()
		for setting in ["fast","instant","skip"]:await salvo(Vector2i(1920,1080),setting)
	else:
		await salvo(Vector2i(1280,800),"normal")
		if not collect_images or OS.get_environment("QA_FLOW_WHOLE")=="1":
			await whole_fight(false,Vector2i(1280,800))
			await whole_fight(true,Vector2i(1280,800))
	RenderingServer.frame_post_draw.disconnect(observe)
	if is_instance_valid(host):host.free()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"runs":runs,"actions":actions},"\t"))
	print("COMBAT FLOW COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
