extends "res://tests/faction_combat_ui.gd"
const Builder=preload("res://redesign/campaign_content.gd")

func controlled(mask: int, projectile: bool = false):
	Model.Engines.transfer_variant_for_qa=mask
	var c=Cases.make(0 if not projectile else 3,1,"normal" if not projectile else "boss")
	c.s.parts=["siege_drive"];c.s.equipped_parts=["siege_drive"]
	c.model.s.equipped_parts=["siege_drive"];c.model.s.part="none"
	var id: String="bypass" if not projectile else "basic_p2"
	var deck: Array=[]
	for i in range(14):deck.append(id)
	Cases.load_deck(c.model,deck,17)
	if projectile:
		var source: int=c.model.s.enemies.find_custom(func(e):return e.kind=="spitter")
		Model.Ranged._launch(c.model.s,source,0);c.model.s.projectiles[0].distance=10
	else:
		c.model.s.enemies=[Builder._enemy(["runner",60,0,0,10]),Builder._enemy(["wall",1,0,0,20]),Builder._enemy(["runner",80,0,0,30])]
		c.model.s.reinforcements=[];c.model.s.encounter_total=3;c.model.s.deployed=3
	return c

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	process_frame.connect(sample)
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		for mask in [0,5]:
			var c=controlled(mask)
			await mount(c);host.save_enabled=false
			current_case="bypass_%d_%dx%d" % [mask,extent.x,extent.y]
			await capture(current_case+"_before")
			await fire_exact(current_case)
			var r: Dictionary=packets.back().results[0]
			check(r.target==1 and r.secondary[0].target==(0 if mask==0 else 2),"rendered bypass receipt resolves actual transfer direction")
			await capture(current_case+"_after")
			if mask==5:
				var strip: Control=host.campaign_hud.part_strip
				var target: Control=strip if strip.compact else strip.get_child(0)
				await touch(target.get_global_transform_with_canvas()*(target.size*0.5))
				check(find("Detail").visible and find("DetailBody").text.contains("같은 위치나 뒤쪽"),"real part inspection shows final direction rule")
				await capture("detail_%dx%d" % [extent.x,extent.y])
				await tap("CloseDetail")
			c=controlled(mask,true)
			await mount(c);host.save_enabled=false
			var hp: int=c.model.s.enemies.reduce(func(n,e):return n+int(e.hp),0)
			current_case="intercept_%d_%dx%d" % [mask,extent.x,extent.y]
			await capture(current_case+"_before")
			await fire_exact(current_case)
			var intercepted: Dictionary=packets.back().results[0]
			check(intercepted.get("intercept",false),"public intercept still fires and animates")
			check(c.model.s.enemies.reduce(func(n,e):return n+int(e.hp),0)==hp if mask==5 else c.model.s.enemies.reduce(func(n,e):return n+int(e.hp),0)<hp,"actual intercept and enemy damage are separate")
			await capture(current_case+"_after")
	Model.Engines.transfer_variant_for_qa=5
	host.save_enabled=true
	host._to_menu();await settle();await tap("new_run_setup");await tap("weapon_select_single");await tap("outfit_select_work");await tap("start_single")
	check(Model.Engines.transfer_enabled(host.campaign.model.s),"default public start enables selected transfer rule")
	var exact: Dictionary=JSON.parse_string(JSON.stringify(host.campaign.model.s))
	check(host.campaign.save()==OK,"actual default launch saves")
	host._to_menu();await settle();host._resume();await settle()
	var resumed: Dictionary=JSON.parse_string(JSON.stringify(host.campaign.model.s))
	FileAccess.open(output.path_join("public_resume.json"),FileAccess.WRITE).store_string(JSON.stringify({"before":exact,"after":resumed},"  "))
	check(resumed==exact,"title resume preserves version, deck and RNG")
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"packets":packets,"samples":samples,"scope":"controlled transfer/intercept visuals and native touch at PC and simulated mobile; actual default launch/save/resume; no acquisition or physical S26 claim"},"  "))
	print("TRANSFER ROLES UI COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
