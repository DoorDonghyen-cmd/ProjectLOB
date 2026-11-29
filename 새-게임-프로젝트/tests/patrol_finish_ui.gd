extends "res://tests/boss_signals_ui.gd"
const WreckTrial=preload("res://redesign/samples/wreckage_trial_data.gd")
var sampling:=false
var sample_bucket:=-1
var sample_images: Array[Image]=[]
var sample_rows: Array=[]
var subject:=0
var spec_id:=""
var probe_row: Dictionary={}

func make_patrol(spec: String):
	if spec=="wreck":return WreckTrial.make()
	var c=Cases.make(5,4 if spec.begins_with("support") or spec=="death" else 1,"elite" if spec=="artillery" else "boss" if spec.begins_with("boss") else "normal","single",17)
	if spec.begins_with("support"):
		subject=c.model.s.enemies.find_custom(func(e):return e.has("support_left"))
		check(subject>=0,"authored pack has a live support clock")
		c.model.s.enemies[subject].support_left=1
	elif spec=="artillery":subject=0
	elif spec.begins_with("boss"):
		subject=0
		var e: Dictionary=c.model.s.enemies[0]
		e.ranged_phase="guard" if spec=="boss_open" else "prepare"
		e.ranged_left=1;e.def=e.guard_armor if spec=="boss_open" else 0
	elif spec=="death":
		subject=0
		var deck: Array=[]
		for i in range(14):deck.append("pierce")
		Cases.load_deck(c.model,deck,17)
		c.model.s.enemies[0].hp=1;c.model.s.enemies[0].def=0
		# The support formation deliberately puts a guard in front of the
		# absorber. This art fixture must actually target the hovering subject.
		var lead:=int(c.model.target_index())
		c.model.s.enemies[0].distance=maxi(1,int(c.model.s.enemies[lead].distance)-1)
		check(c.model.target_index()==0,"controlled hovering subject is the legal first target")
	if spec.ends_with("blocked"):
		c.model.s.enemies[subject].jammed=1;c.model.s.enemies[subject].disrupted=true
	c.model.s.heat=5
	c.sync_combat();return c

func observe_patrol() -> void:
	if not sampling or not is_instance_valid(host.campaign_hud):return
	var bucket:=int(Time.get_ticks_msec()/66)
	if bucket==sample_bucket:return
	sample_bucket=bucket
	var b=host.campaign_hud.board
	var e: Dictionary=b.enemies[subject]
	var row: Dictionary={"case":spec_id,"frame":sample_images.size(),"phase":e.get("ranged_phase",""),"hp":e.hp,"barrier":e.get("barrier",0),"distance":e.distance,"pulse":b.pulse,"closed":e.get("stance_closed",false),"support_left":e.get("support_left",-1),"wreckage":e.get("wreckage",0),"motion":b.pattern_motion.duplicate(true)}
	if revised and b.has_method("patrol_progress"):
		row.receipt=b.patrol_support.duplicate(true)
		row.shot=b.patrol_shot.duplicate(true)
		if not b.patrol_shot.is_empty():
			var actor: Sprite2D=b.creature_sprites[subject]
			var pose: Dictionary=b.ChallengeArt.pose(e)
			var pivot: Vector2=actor.position+(pose.anchor*actor.scale).rotated(actor.rotation)
			var expected: Vector2=b.finish_camera()*(b.enemy_feet(subject)+b._actor_offset(subject))
			row.rotation=actor.rotation;row.pivot_error=pivot.distance_to(expected)
			row.source_layer=b.actor_layer(subject)
			check(pivot.distance_to(expected)<1.5,"launched recoil keeps the registered foot pivot")
			check(b.actor_layer(subject)==7,"actual launch source is visible through its escorts")
	check(is_equal_approx(Engine.time_scale,1.0),"presentation keeps engine clock alone")
	sample_rows.append(row);sample_images.append(root.get_texture().get_image())

func run_spec(spec: String, mode: String, extent: Vector2i) -> void:
	root.size=extent;subject=0
	var c=make_patrol(spec)
	await mount(c);host.save_enabled=false
	var feedback=host.campaign_hud.hud.feedback
	feedback.preferences.data.motion="normal" if mode=="skip" else mode;feedback.preferences.data.effects_volume=0.0;feedback.configure()
	var b=host.campaign_hud.board
	if mode=="skip":b.fast_forward=true
	label="%s_%dx%d_%s"%[spec,extent.x,extent.y,mode];spec_id=label
	host.campaign_hud.select_budget(1)
	await capture(label+"_ready")
	if revised and spec.ends_with("blocked"):
		var actors: Dictionary=b.creature_sprites if spec.begins_with("boss") else b.patrol_sprites
		check(not actors[subject].get_node("PatrolSignal").armed_signal,"blocked machine has no extra imminent signal")
	sample_images.clear();sample_bucket=-1;sampling=extent.x==1920
	await command(c,"Fire" if spec in ["wreck","death"] else "Cool")
	if spec=="death":
		# Preserve the real two-stack shield. A first hit is not a defeat.
		for attempt in range(6):
			if int(c.model.s.enemies[subject].hp)<=0:break
			var probe=Model.new();probe.s=c.model.s.duplicate(true)
			if not probe.fire():await command(c,"Cool")
			check(c.model.target_index()==subject,"continued public shot still targets hovering subject")
			await command(c,"Fire")
	sampling=false
	if not sample_images.is_empty():
		var dest:=output.path_join(label);DirAccess.make_dir_recursive_absolute(dest)
		for i in range(sample_images.size()):sample_images[i].save_png(dest.path_join("%03d.png"%i))
	await capture(label+"_result")
	if revised:
		if spec=="wreck":
			check(int(c.model.s.enemies[0].wreckage)==2,"existing foundry cover spawns at its actual death")
			await command(c,"Fire")
			check(int(c.model.s.enemies[0].wreckage)==1,"normal round chips existing cover")
			await command(c,"Fire")
			check(int(c.model.s.enemies[0].wreckage)==0,"following piercing round clears existing cover")
		elif spec=="death":
			check(int(c.model.s.enemies[subject].hp)==0,"hovering death fixture is actually defeated")
			check(not c.model.s.enemies.any(func(e):return int(e.get("wreckage",0))>0),"patrol death does not invent foundry cover")
		else:
			if spec.ends_with("blocked"):check(not b.visual_events.any(func(e):return str(e.kind)=="projectile_launch" or (str(e.kind)=="pull" and str(e.get("tactic",""))=="support")),"blocked action has no fictitious support or launch")
			await command(c,"Reload")
		if b.has_method("patrol_progress"):
			check(b.patrol_support.is_empty() and b.patrol_shot.is_empty(),"support and launch transients clear "+label)
			check(b.actor_layer(subject)<7,"ordinary depth returns when launch settles "+label)
			var original: String=c.model.serialized_state()
			b.patrol_support={"source":subject,"target":0,"from":30,"to":27};b.patrol_shot={"source":subject,"progress":0.2}
			for actors in [b.patrol_sprites,b.creature_sprites]:
				for actor in actors.values():
					var signal_art=actor.get_node_or_null("PatrolSignal")
					if signal_art!=null:signal_art.configure("gate",Rect2(0,0,100,100),1.0,true,false,"shot",0.2)
			b.sync(c.model.s)
			check(b.patrol_support.is_empty() and b.patrol_shot.is_empty() and original==c.model.serialized_state(),"view reuse never writes combat state "+label)
			for actors in [b.patrol_sprites,b.creature_sprites]:
				for actor in actors.values():
					var signal_art=actor.get_node_or_null("PatrolSignal")
					if signal_art!=null:check(signal_art.stage.is_empty() and not signal_art.visible,"sync removes stale machine signal immediately")
	case_rows.append({"label":label,"frames":sample_images.size(),"species":c.model.s.enemies[subject].species,"phase":c.model.s.phase})
	print("CASE "+label)

func compact_probe() -> void:
	root.size=Vector2i(844,390)
	var c=Cases.make(5,1,"boss","single",17)
	await mount(c);host.save_enabled=false
	var b=host.campaign_hud.board
	b.set_process(false);b.actor_clock=0.0;b.queue_redraw();await settle()
	var actor: Sprite2D=b.creature_sprites[0]
	var pose: Dictionary=b.ChallengeArt.pose(b.enemies[0])
	var pivot: Vector2=actor.position+pose.anchor*actor.scale
	var expected: Vector2=b.finish_camera()*b.enemy_feet(0)
	probe_row={"factor":b.actor_factor(),"pivot":str(pivot),"expected":str(expected),"error":pivot.distance_to(expected),"sprite_height":pose.source.size.y*actor.scale.y}
	if revised:check(pivot.distance_to(expected)<2.0,"compact gatekeeper uses its registered floor without double scaling")
	await capture("compact_gatekeeper")
	b.set_process(true)

func regional_save() -> void:
	var c=Live.new()
	var source:="res://../qa_runtime/six_regions_20261119/six_regions_rules/entry_3.json"
	if not check(c.restore(source),"existing third-region entry restores"):return
	var nodes: Array=c.choices().filter(func(n):return n.kind=="combat")
	if not check(not nodes.is_empty() and c.enter(int(nodes[0].id)),"legal next combat from saved third-region entry"):return
	await mount(c);host.save_enabled=false;label="regional_save"
	host.campaign_hud.select_budget(1)
	await command(c,"Fire")
	if int(c.model.s.heat)>0:await command(c,"Cool")
	var path:=output.path_join("regional_resume.json");var restored=Live.new()
	check(c.save(path)==OK and restored.restore(path) and canonical(c.model.s)==canonical(restored.model.s),"regional save resumes complete state/history/RNG after actual input")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/patrol_finish_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");revised=OS.get_environment("QA_PATROL_STAGE")=="after"
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1.0;Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(observe_patrol)
	var probe:=OS.get_environment("QA_PATROL_PROBE")=="1"
	var only_checks:=OS.get_environment("QA_PATROL_CHECKS")=="1"
	if probe:await compact_probe()
	elif only_checks:
		await run_spec("support_blocked","fast",Vector2i(1280,800))
		await run_spec("boss_blocked","fast",Vector2i(1280,800))
		await regional_save()
	else:
		for spec in ["support","artillery","boss_open","boss_fire","wreck","death"]:await run_spec(spec,"normal",Vector2i(1920,1080))
	if revised and not probe and not only_checks:
		for spec in ["support","artillery","boss_fire","wreck","death"]:await run_spec(spec,"fast",Vector2i(1280,800))
		for spec in ["support","artillery","boss_fire"]:
			for mode in ["instant","skip"]:await run_spec(spec,mode,Vector2i(1280,800))
	if is_instance_valid(host):host.free()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":case_rows,"frames":sample_rows,"compact":probe_row},"\t"))
	print("COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
