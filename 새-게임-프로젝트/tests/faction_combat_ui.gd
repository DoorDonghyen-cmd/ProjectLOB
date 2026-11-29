extends "res://tests/supply_live_ui.gd"
const Cases=preload("res://tests/faction_combat_cases.gd")
const Factions=preload("res://redesign/faction_combat.gd")
const Model=preload("res://redesign/model.gd")
var watching:=false
var current_case:=""
var captured:=false
var samples: Array=[]
var packets: Array=[]

func sample() -> void:
	if not watching or not is_instance_valid(host.campaign_hud): return
	var b=host.campaign_hud.board
	if captured or b.pulse<0.2 or b.pulse>0.8 or b.damage_popups.is_empty():return
	captured=true
	var row: Dictionary=b.damage_popups[0]
	root.get_texture().get_image().save_png(output.path_join(current_case+"_impact.png"))
	samples.append({"case":current_case,"surface":b.surface_profile.duplicate(true),"number":row.number,"color":str(row.color),"emphasis":row.emphasis,"position":str(b.damage_anchor(int(row.target))) if b.has_method("damage_anchor") else str(b.enemy_position(int(row.target)))})

func fire_exact(label: String) -> void:
	var m=host.campaign.model
	var oracle:=Model.new();oracle.s=m.s.duplicate(true)
	check(oracle.fire(),"legal oracle "+label)
	var expected: Array=oracle.s.history.back().detail.results
	watching=true;captured=false
	await tap("Fire")
	for step in range(600):
		if not host.campaign_hud.busy:break
		await process_frame
	watching=false
	check(m.s==oracle.s,"actual public fire matches model/RNG "+label)
	var copy:=Model.new()
	check(copy.restore_state(JSON.parse_string(m.serialized_state())),"actual shot restores "+label)
	packets.append({"case":label,"results":expected})
	check(captured or host.campaign_hud.board.reduced_feedback,"impact was actually rendered "+label)

func prepare_heavy(id: String, extent: Vector2i) -> void:
	var c=Cases.make(1)
	Cases.load_deck(c.model,Array([id,id,id,id,id,id,id,id,id,id,id,id,id,id]),17)
	await mount(c);host.save_enabled=false
	current_case="%s_%dx%d"%[id,extent.x,extent.y]
	await capture(current_case+"_before")
	await fire_exact(current_case)
	var receipt: Dictionary=packets.back().results.front()
	var expected: String="resisted" if id=="basic_p5" else "pierce" if id=="pierce_p5" else "shatter"
	check(preload("res://redesign/surface_feedback.gd").armor_contact(receipt)==expected,"real receipt selects correct surface "+expected)
	await capture(current_case+"_after")

func touch(point: Vector2) -> void:
	for down in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=point;e.pressed=down
		root.push_input(e,true);await process_frame
	await settle()

func support(extent: Vector2i) -> void:
	var c=Cases.make(5)
	var deck: Array=["disrupt","basic_p5","bypass","arc"]
	while deck.size()<14:deck.append("basic_p2")
	Cases.load_deck(c.model,deck,17)
	# A controlled visible magazine order isolates the UI binding, not acquisition.
	c.model.s.magazine=["disrupt","basic_p5","bypass","arc","basic_p2","basic_p2","basic_p2"]
	c.model.s.magazine_loaded=c.model.s.magazine.duplicate();c.model.s.draw=deck.duplicate()
	for id in c.model.s.magazine:c.model.s.draw.erase(id)
	await mount(c);host.save_enabled=false
	var b=host.campaign_hud.board
	var source: int=b.enemies.find_custom(func(e):return Factions.supporter(e))
	var target:=Factions.link_target(b.enemies,source)
	check(source>=0 and target>=0,"support has a rendered source and receiver")
	check(int(b.status_enemy(target).def)==Factions.armor(c.model.s,target),"HP card uses actual effective support armor")
	current_case="support_%dx%d"%[extent.x,extent.y]
	await capture(current_case+"_linked")
	var before: String=c.model.serialized_state()
	await touch(b.get_global_transform_with_canvas()*b.enemy_plaque(source).get_center())
	check(host.campaign_hud.node("Detail").visible,"touching support HP card opens actual details")
	check(c.model.serialized_state()==before,"inspection is read-only")
	await capture(current_case+"_details")
	await tap("CloseDetail")
	await fire_exact(current_case+"_disrupt")
	check(Factions.support_armor(b.enemies,target)==0 and int(b.status_enemy(target).def)==int(b.enemies[target].def),"real displayed link drops after front disruption")
	await capture(current_case+"_interrupted")

func recovery_and_reduced() -> void:
	var c=Cases.make(2,1,"boss")
	c.model.s.enemies[0].recovering=true
	c.model.s.enemies[0].leap_left=2
	# Controlled post-leap moment: bring the boss in front so the normal public
	# auto-targeted shot actually demonstrates its recovery damage opportunity.
	var nearest: int=c.model.s.enemies.map(func(e):return int(e.distance)).min()
	c.model.s.enemies[0].distance=maxi(1,nearest-1)
	Cases.load_deck(c.model,Array(["basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5","basic_p5"]),17)
	await mount(c);host.save_enabled=false
	var entries: Array=host.campaign_hud.board.EnemyStatusIcons.entries(host.campaign_hud.board.status_enemy(0))
	check(entries.any(func(e):return e.value=="노출" and e.text.contains("+25%")),"garden opening shows its actual damage opportunity")
	await capture("garden_recovery_844x390")
	current_case="garden_recovery"
	await fire_exact(current_case)
	for mode in ["fast","instant"]:
		var probe=Cases.make(1)
		await mount(probe);host.save_enabled=false
		var feedback=host.campaign_hud.hud.feedback
		feedback.preferences.data.motion=mode;feedback.preferences.data.effects_volume=0.0;feedback.configure()
		current_case="feedback_"+mode
		await fire_exact(current_case)
		check(host.campaign_hud.board.surface_profile.is_empty(),"surface feedback resets "+mode)

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/faction_counters_20261120/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1
	Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(sample)
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		for id in ["basic_p5","pierce_p5","shatter"]:await prepare_heavy(id,extent)
		await support(extent)
	await recovery_and_reduced()
	RenderingServer.frame_post_draw.disconnect(sample)
	FileAccess.open(output.path_join("ui.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"samples":samples,"packets":packets,"scope":"authored formations and controlled deck/magazine for UI; actual public inputs and rendering, no acquisition claim"},"  "))
	print("FACTION COMBAT UI checks=%d failures=%d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
