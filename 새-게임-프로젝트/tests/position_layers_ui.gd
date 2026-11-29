extends "res://tests/faction_combat_ui.gd"
const Probe=preload("res://tests/position_layer_config.gd")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	Probe.mode=0
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	process_frame.connect(sample)
	var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_POSITION_CASES")))
	var item: Dictionary=index.cases.filter(func(c):return c.gun=="single" and c.region==6)[0]
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		var c=load("res://redesign/live_campaign.gd").new()
		check(c.restore(item.source),"actual earned late loadout restores for UI")
		c.model.s.fire_heat_trial.rounds=1
		await mount(c);host.save_enabled=false
		current_case="ledger_%dx%d"%[extent.x,extent.y]
		await capture(current_case+"_before")
		await fire_exact(current_case)
		var shot: Dictionary=packets.back().results[0]
		check(shot.math.has("mastery") and shot.math.has("ordinal_factor"),"actual UI fire emits new provenance without a new HUD label")
		await capture(current_case+"_after")
	host.save_enabled=true;host._to_menu();await settle()
	await tap("new_run_setup");await tap("weapon_select_single");await tap("outfit_select_work");await tap("start_single")
	var before: Dictionary=JSON.parse_string(host.campaign.model.serialized_state())
	check(host.campaign.save()==OK,"public default start saves")
	host._to_menu();await settle();host._resume();await settle()
	check(JSON.parse_string(host.campaign.model.serialized_state())==before,"real title resume preserves default state/RNG")
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"packets":packets,"samples":samples,"scope":"actual PC1280x800/simulated small844x390 native touch/rendering, public Fire, existing HUD, default launch/resume; no physical S26"},"  "))
	print("POSITION LEDGER UI COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
