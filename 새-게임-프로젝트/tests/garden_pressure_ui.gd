extends "res://tests/faction_combat_ui.gd"
const Live=preload("res://redesign/live_campaign.gd")
const Hunters=preload("res://redesign/garden_hunters.gd")

func finish_input() -> void:
	for step in range(1800):
		if not host.campaign_hud.busy:break
		await process_frame
	check(not host.campaign_hud.busy,"actual combat input completes")
	await settle()

func prepare(role: String):
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_GARDEN_CASES")))
	var item: Dictionary=data.cases.filter(func(x):return x.id=="single_mixed_394886_normal")[0]
	var c:=Live.new()
	check(c.restore(item.source),"actual earned garden UI entry")
	c.draw_seed_for_replay=func():return "43"
	if role!="normal":
		var node: Dictionary=c.current_nodes().filter(func(n):return n.kind=="boss" if role=="boss" else n.kind=="combat" and n.get("elite",false)).front()
		c.s.node=node.id;c.s.floor=node.floor
	c._begin_combat(c.node())
	return c

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1
	Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(sample)
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		for role in ["normal","elite","boss"]:
			var c=prepare(role)
			await mount(c);host.save_enabled=false
			var b=host.campaign_hud.board
			var index: int=b.enemies.find_custom(Hunters.pursuer) if role=="normal" else 0
			check(index>=0,"visible pursuit/leader")
			var entries: Array=b.EnemyStatusIcons.entries(b.status_enemy(index))
			check(entries.any(func(e):return e.icon=="leap"),"new clock is present in actual HP plaque")
			current_case="%s_%dx%d" % [role,extent.x,extent.y]
			await capture(current_case+"_before")
			await touch(b.get_global_transform_with_canvas()*b.enemy_plaque(index).get_center())
			check(host.campaign_hud.node("Detail").visible,"touch actual enemy details")
			await capture(current_case+"_details")
			await tap("CloseDetail")
			var before: Dictionary=c.model.s.duplicate(true)
			var oracle:=Model.new();oracle.s=Model.simulation_state(before)
			check(oracle.reload_magazine(),"actual reload is legal")
			await tap("Reload")
			await finish_input()
			check(c.model.s.enemies==oracle.s.enemies,"actual reload and displayed movement use current clocks")
			check(b.enemies==c.model.s.enemies,"rendered foes match actual reload")
			await capture(current_case+"_after_reload")
			if role!="normal":
				check(c.model.s.enemies[0].leap_left==1,"two-action reload leaves first leap imminent")
				await fire_exact(current_case+"_leap")
				check(c.model.s.enemies[0].hp==0 or c.model.s.enemies[0].recovering,"preemption or first landing resolves")
				await capture(current_case+"_after_fire")
	# Reduced motion uses the same rule and clears no new animation state.
	var c=prepare("normal");await mount(c);host.save_enabled=false
	host.campaign_hud.hud.feedback.preferences.data.motion="instant"
	host.campaign_hud.hud.feedback.configure()
	await tap("Reload")
	await finish_input()
	check(host.campaign_hud.board.enemies==c.model.s.enemies,"instant motion keeps pursuit state")
	RenderingServer.frame_post_draw.disconnect(sample)
	FileAccess.open(output.path_join("ui.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"packets":packets,"samples":samples,
		"scope":"actual production touch inputs/renderer at PC and simulated mobile sizes; controlled role entry uses actual earned loadout; no physical phone or balance claim"},"  "))
	print("GARDEN PRESSURE UI COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
