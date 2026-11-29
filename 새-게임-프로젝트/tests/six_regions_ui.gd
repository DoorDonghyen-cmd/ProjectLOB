extends "res://tests/supply_live_ui.gd"
const Live = preload("res://redesign/live_campaign.gd")
const World = preload("res://redesign/world_regions.gd")
const FIXTURES := "res://../qa_runtime/six_regions_20261119/six_regions_rules/"

func fixture(label: String) -> Live:
	var c := Live.new()
	if not check(c.restore(FIXTURES.path_join(label+".json")),"fixture restores "+label):return null
	return c

func check_battle(label: String, viewport: Vector2i, prepare: bool = false) -> void:
	var c := fixture(label)
	if c==null:return
	if prepare:
		c.model._advance(1 if int(c.s.region)==0 else 2,true)
		c.sync_combat()
	await mount(c)
	var board=host.campaign_hud.board
	board.set_process(false)
	await settle()
	check(board.background_profile.ready,"registered district background is ready")
	for i in range(c.model.s.enemies.size()):
		var r: Rect2=board.concept_rect(i)
		check(r.size.x>0 and r.size.y>0 and Rect2(Vector2.ZERO,board.size).intersects(r),"actor has visible registered bounds")
		var hit: Rect2=board.actor_pick_rect(i)
		check(hit.has_point(board.enemy_position(i)) or hit.intersects(r),"actor pick area follows its art")
	if int(c.s.region)==5:
		check(board.get_script().resource_path.ends_with("patrol_view.gd"),"third district uses mechanical rendering")
	if int(c.s.region)==0:
		check(board.enemies[0].species=="slum_chieftain" and board.human_sprites.has(0),"new human boss renders through the main HUD")
		check(board.human_frame(0)==(1 if prepare else 0),"boss pose follows its public rush clock")
	await capture("%s%s_%dx%d" % [label,"_prepare" if prepare else "",viewport.x,viewport.y])
	var whole:=root.get_texture().get_image()
	var bounds:=Rect2i(board.global_position,board.size).intersection(Rect2i(Vector2i.ZERO,root.size))
	whole.get_region(bounds).save_png(output.path_join("%s%s_stage_%dx%d.png" % [label,"_prepare" if prepare else "",viewport.x,viewport.y]))

func check_map(label: String, viewport: Vector2i) -> void:
	var c:=fixture(label)
	if c==null:return
	await mount(c)
	var rail=host.find_child("RegionRail",true,false)
	check(rail!=null and rail.has_node("Zone5"),"map includes all six district rows")
	check(rail.path==World.ORDER,"map rail uses progression order")
	check(rail.get_node("Zone5/Copy/Name").text=="주거 통제구","patrol district label is distinct")
	await capture("%s_map_%dx%d" % [label,viewport.x,viewport.y])

func check_shop(viewport: Vector2i) -> void:
	var c:=fixture("entry_3")
	if c==null:return
	var rooms:=c.current_nodes()
	var target: Dictionary=rooms.filter(func(n):return n.kind=="shop")[0]
	var parent: Dictionary=rooms.filter(func(n):return n.next.has(target.id))[0]
	var walk:=parent
	var path: Array=[int(parent.id)]
	while int(walk.floor)>1:
		walk=rooms.filter(func(n):return n.next.has(walk.id))[0]
		path.push_front(int(walk.id))
	c.s.visited.append_array(path)
	c.s.node=parent.id;c.s.floor=parent.floor
	if not check(c.enter(int(target.id)),"new district shop enters"):return
	check(c.save(output.path_join("patrol_shop.json"))==OK,"new district shop saves")
	var copy:=Live.new()
	check(copy.restore(output.path_join("patrol_shop.json")),"new district stocked shop restores")
	await mount(c)
	await capture("patrol_shop_%dx%d" % [viewport.x,viewport.y])

func check_ending(viewport: Vector2i) -> void:
	var c:=fixture("homecoming")
	if c==null:return
	check(c.can_resume() and not c.restoration_pending(),"restored six-region win resumes to homecoming")
	await mount(c)
	check(host.find_child("story_results",true,false)!=null,"returning home still offers results")
	await capture("homecoming_%dx%d" % [viewport.x,viewport.y])
	await tap("story_results")
	await capture("results_%dx%d" % [viewport.x,viewport.y])
	host.city_ui.archive()
	await settle()
	var archive=host.workspace_overlay
	check(archive.record_total()==24 and archive.record_buttons.has(21),"archive includes new records and all retained discoveries")
	archive.show_record(24)
	check(archive.record_meta.text.begins_with("3구역"),"appended record IDs display the actual third district")
	await capture("archive_%dx%d" % [viewport.x,viewport.y])

func check_gate(viewport: Vector2i) -> void:
	var c:=fixture("gate_3")
	if c==null:return
	await mount(c)
	var destination: Label=host.find_child("Destination",true,false)
	check(destination!=null and destination.text=="우수 정원","third gate points to the garden")
	var clue: Label=host.find_child("GateStoryClue",true,false)
	check(clue!=null and clue.text.contains("순찰 임무 종료 불가"),"third gate shows its mandatory story clue")
	await capture("gate3_%dx%d" % [viewport.x,viewport.y])

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/six_regions_"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	for viewport in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=viewport
		for label in ["combat_1_7","combat_3_1","combat_3_7"]:
			await check_battle(label,viewport)
		await check_battle("combat_1_7",viewport,true)
		await check_battle("combat_3_7",viewport,true)
		for label in ["entry_1","entry_3","entry_6"]:await check_map(label,viewport)
		await check_shop(viewport)
		await check_gate(viewport)
		await check_ending(viewport)
	print("COMPLETE six_regions_ui checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
