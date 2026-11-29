extends "res://tests/faction_combat_ui.gd"
const Live=preload("res://redesign/live_campaign.gd")
const Guard=preload("res://redesign/central_guard.gd")

func finish_input() -> void:
	for step in range(1800):
		if not host.campaign_hud.busy:break
		await process_frame
	check(not host.campaign_hud.busy,"real input completes")
	await settle()

func prepare(region: int, role: String):
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_FACTION_CASES")))
	var item: Dictionary=index.cases.filter(func(e):return e.id=="single_mixed_394886_r%d_%s" % [region,role])[0]
	var c:=Live.new()
	check(c.restore(item.source),"actual earned loadout for UI")
	c.draw_seed_for_replay=func():return "43"
	c._begin_combat(c.node())
	return c

func details(index: int, label: String) -> void:
	var b=host.campaign_hud.board
	var before: String=host.campaign.model.serialized_state()
	await touch(b.get_global_transform_with_canvas()*b.enemy_plaque(index).get_center())
	check(host.campaign_hud.node("Detail").visible,"real enemy details open")
	if label.begins_with("support_"):check(host.campaign_hud.node("DetailBody").text.replace(char(0x2060),"").count("3행동마다")==1,"support rule is shown once in actual details")
	check(host.campaign.model.serialized_state()==before,"inspection does not consume clock/RNG")
	await capture(label+"_details")
	await tap("CloseDetail")

func reload_exact(label: String) -> void:
	var m=host.campaign.model
	var oracle:=Model.new();oracle.s=Model.simulation_state(m.s)
	check(oracle.reload_magazine(),"real reload is legal "+label)
	await tap("Reload");await finish_input()
	check(m.s.enemies==oracle.s.enemies,"UI reload uses actual clocks/movement "+label)
	check(host.campaign_hud.board.enemies==m.s.enemies,"rendered clocks match model "+label)
	await capture(label+"_after_reload")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(sample)
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		var c=prepare(3,"normal")
		# One heat is a controlled UI fixture so the third action can be cooling.
		c.model.s.heat=1
		await mount(c);host.save_enabled=false
		var source: int=c.model.s.enemies.find_custom(Factions.supporter)
		current_case="support_%dx%d" % [extent.x,extent.y]
		check(host.campaign_hud.board.EnemyStatusIcons.entries(host.campaign_hud.board.status_enemy(source)).any(func(e):return e.value=="지원 3"),"support clock in actual plaque")
		var layout: Dictionary=host.campaign_hud.board.line_readout.layout(source)
		check(layout.cells.any(func(cell):return cell.entry.icon=="link" and cell.entry.value.contains("3행동")),"rendered link cell retains the support clock")
		check(layout.cells.all(func(cell):return float(cell.x)+float(cell.width)<=host.campaign_hud.board.line_readout.hud_width(source)-6),"rendered link clock fits HP card")
		await capture(current_case+"_before");await details(source,current_case)
		await reload_exact(current_case)
		var oracle:=Model.new();oracle.s=Model.simulation_state(c.model.s)
		check(oracle.cool_magazine(),"third action cool legal")
		await tap("Cool");await finish_input()
		check(c.model.s.enemies==oracle.s.enemies and host.campaign_hud.board.enemies==c.model.s.enemies,"support pulse rendered and clock reset")
		await capture(current_case+"_released")
		# Authored owned-card/order fixture isolates a blocked secondary arc impact.
		c=Cases.make(3,1,"boss")
		Cases.load_deck(c.model,Array(["arc","arc","arc","arc","arc","arc","arc","arc","arc","arc","arc","arc","arc","arc"]),17)
		var front: int=c.model.s.enemies.find_custom(func(e):return int(e.get("barrier",0))==0)
		var shield: int=c.model.s.enemies.find_custom(func(e):return e.get("species","")=="cupronickel_marquis")
		for i in range(c.model.s.enemies.size()):c.model.s.enemies[i].distance=40+i
		c.model.s.enemies[front].distance=10;c.model.s.enemies[shield].distance=20
		c.model.s.enemies[shield].barrier=1
		c.model.assign_opening_lanes()
		await mount(c);host.save_enabled=false
		current_case="arc_shield_%dx%d" % [extent.x,extent.y]
		await capture(current_case+"_before")
		await fire_exact(current_case)
		var secondaries: Array=packets.back().results[0].secondary
		check(secondaries.any(func(e):return int(e.get("blocked_hits",0))>0 and e.damage==0),"actual arc carries blocked shield receipt")
		check(secondaries.any(func(e):return int(e.target)==shield and int(e.get("barrier",-1))==0 and e.get("shield_open_left",-1)==0),"last arc shield strip resets timed opening in the real packet")
		check(host.campaign_hud.board.enemies==c.model.s.enemies,"secondary shield display matches model after impact")
		await capture(current_case+"_after")
		c=prepare(6,"boss")
		var leader: int=c.model.s.enemies.find_custom(Guard.rally)
		c.model.s.enemies[leader].command_order="shield";c.model.s.enemies[leader].command_left=1;c.model.s.enemies[leader].barrier=0
		await mount(c);host.save_enabled=false
		current_case="rally_%dx%d" % [extent.x,extent.y]
		check(Guard.intent(c.model.s.enemies[leader]).contains("재집결"),"rally is telegraphed before input")
		await capture(current_case+"_before");await details(leader,current_case)
		await reload_exact(current_case)
		check(host.campaign_hud.board.visual_events.any(func(e):return e.kind=="central_command" and e.get("tactic","")=="rally" and e.released),"rally actually animated")
	# Instant motion applies the same movement and clears command animation state.
	var c=prepare(6,"boss")
	c.model.s.enemies[0].command_order="shield";c.model.s.enemies[0].command_left=1;c.model.s.enemies[0].barrier=0
	await mount(c);host.save_enabled=false
	host.campaign_hud.hud.feedback.preferences.data.motion="instant";host.campaign_hud.hud.feedback.configure()
	await reload_exact("instant_rally")
	check(host.campaign_hud.board.issuing==-1,"instant rally clears transient animation")
	RenderingServer.frame_post_draw.disconnect(sample)
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"packets":packets,"samples":samples,"scope":"real production touch/rendering at PC and simulated mobile; controlled arc deck and rally clock isolate binding, not natural balance or physical phone"},"  "))
	print("FACTION PRESSURE UI COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
