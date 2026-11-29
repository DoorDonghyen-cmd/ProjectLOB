extends "res://tests/faction_combat_ui.gd"
const Commands=preload("res://redesign/central_guard.gd")

func cool_exact() -> void:
	var oracle:=Model.new();oracle.s=host.campaign.model.s.duplicate(true)
	check(oracle.cool_magazine(),"oracle manual cooling is legal")
	await tap("Cool")
	for frame in range(600):
		if not host.campaign_hud.busy:break
		await process_frame
	await settle()
	check(host.campaign.model.s==oracle.s,"actual cooling matches model including march movement")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	Commands.final_variant_for_qa=10;output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	process_frame.connect(sample)
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_FINAL_CASES")))
	var item: Dictionary=index.cases.filter(func(c):return c.gun=="single")[0]
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		var c=load("res://redesign/live_campaign.gd").new();check(c.restore(item.source),"actual earned final inventory restores for UI")
		c.draw_seed_for_replay=func():return str(item.final_draw)
		c._begin_combat(c.node())
		c.model.s.fire_heat_trial.rounds=1
		await mount(c);host.save_enabled=false
		var source: int=c.model.s.enemies.find_custom(Commands.final_command)
		check(source>=0 and Commands.intent(c.model.s.enemies[source],false).contains("4행동"),"new boss publishes first command before action")
		await capture("telegraph_%dx%d"%[extent.x,extent.y])
		for action in range(2):
			current_case="command_fire_%d_%dx%d"%[action,extent.x,extent.y]
			await fire_exact(current_case);await cool_exact()
		check(c.model.s.enemies[source].hp>0 and Commands.march_remaining(c.model.s.enemies[source])==2,"four public actions trigger march with two future actions left")
		var b=host.campaign_hud.board
		check(Commands.intent(b.enemies[source],false)=="진군 · 2행동","actual source clock matches movement timing")
		var marked:=0
		for i in range(b.enemies.size()):
			if int(b.enemies[i].hp)<=0:continue
			var entries: Array=b.EnemyStatusIcons.entries(b.status_enemy(i))
			if entries.any(func(e):return e.icon=="march"):marked+=1
			if i==source:check(entries.any(func(e):return e.text.contains("진군") and e.value=="2행동"),"source status countdown also shows two")
		check(marked>0,"affected units have actual derived march glyphs")
		await capture("march_%dx%d"%[extent.x,extent.y])
		var state: String=c.model.serialized_state()
		await touch(b.get_global_transform_with_canvas()*b.enemy_plaque(source).get_center())
		check(host.campaign_hud.node("Detail").visible and host.campaign_hud.node("DetailBody").text.replace("\u2060","").contains("진군 3행동"),"tap inspection explains march and recovery window")
		check(c.model.serialized_state()==state,"inspection preserves state/RNG")
		await capture("detail_%dx%d"%[extent.x,extent.y]);await tap("CloseDetail")
		check(c.save()==OK,"active march saves from actual screen")
		var exact: Dictionary=JSON.parse_string(c.model.serialized_state())
		host._to_menu();await settle();host._resume();await settle();c=host.campaign
		check(JSON.parse_string(c.model.serialized_state())==exact,"title resume preserves active march and clip/RNG")
		await capture("resumed_%dx%d"%[extent.x,extent.y])
		current_case="last_burst_%dx%d"%[extent.x,extent.y]
		await fire_exact(current_case)
		if c.model.s.phase=="ready" and c.model.s.heat>0:await cool_exact()
		check(Commands.march_source(c.model.s.enemies,source)<0,"march glyphs clear after the last tick or commander death")
		await capture("ordinary_%dx%d"%[extent.x,extent.y])
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"packets":packets,"samples":samples,"scope":"actual earned inventory/new final entry, native fire/cooling/inspection, precise march countdown, active title resume; PC1280x800 and simulated844x390; no physical S26"},"  "))
	print("FINAL COMMAND UI COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
