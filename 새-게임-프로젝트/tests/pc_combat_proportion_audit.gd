extends "res://tests/campaign_magazine_ui.gd"
## Read-only composition audit. No production layout, art or combat mutation.
const Cases=preload("res://tests/faction_combat_cases.gd")
const Live=preload("res://redesign/live_campaign.gd")
var records:Array=[]

func measure(c,label:String) -> void:
	await mount(c);host.save_enabled=false
	var b=host.campaign_hud.board
	b.set_process(false);b.actor_clock=0.0;b.queue_redraw();await settle()
	await RenderingServer.frame_post_draw
	var before=canonical(c.model.s)
	var transform:Transform2D=root.get_final_transform()*b.get_global_transform_with_canvas()
	var scale_value:float=transform.get_scale().y
	var viewport_image:Image=b.weapon_viewport.get_texture().get_image()
	var used:Rect2i=viewport_image.get_used_rect()
	var hero_height:float=used.size.y*b.character_scale()*b.WeaponActor.BODY_SCALE*scale_value
	var rows:Array=[];var overlap_pairs:Array=[]
	for index in b._alive_indices():
		var body:Rect2=b.concept_rect(index) if b.has_method("concept_rect") else b.enemy_body_rect(index)
		rows.append({"name":b.enemies[index].name,"rank":b.enemies[index].get("rank",""),"height":body.size.y*scale_value,"width":body.size.x*scale_value})
		for other in b._alive_indices():
			if other<=index:continue
			var other_body:Rect2=b.concept_rect(other) if b.has_method("concept_rect") else b.enemy_body_rect(other)
			var common:Rect2=body.intersection(other_body)
			if common.has_area():overlap_pairs.append([index,other])
	var console:Control=host.campaign_hud.node("Console")
	var console_pixels:float=console.size.y*root.get_final_transform().get_scale().y
	var filename:="%s_%dx%d"%[label,root.size.x,root.size.y]
	await capture(filename)
	check(canonical(c.model.s)==before,"capture leaves full model/history/RNG intact "+filename)
	records.append({"case":label,"resolution":[root.size.x,root.size.y],"ui_scale":root.content_scale_factor,"logical_size":str(root.get_visible_rect().size),"compact":b.compact(),"hp_row":b.line_readout.row_layout,"battle_height":b.size.y*scale_value,"battle_percent":100.0*b.size.y*scale_value/root.size.y,"console_height":console_pixels,"console_percent":100.0*console_pixels/root.size.y,"hero_opaque_height":hero_height,"hero_screen_percent":100.0*hero_height/root.size.y,"enemies":rows,"body_overlap_pairs":overlap_pairs,"capture":filename+".png"})

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/pc_proportions_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1
	for extent in [Vector2i(1280,800),Vector2i(1920,1080),Vector2i(2560,1440)]:
		root.size=extent;await settle()
		await measure(Cases.make(0),"opening")
		await measure(Cases.make(3,1,"boss"),"noble_boss")
		var index:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/ammo_growth_final_command_20261123/cases.json")))
		var item:Dictionary=index.cases.filter(func(row):return row.gun=="single")[0]
		var c=Live.new()
		if check(c.restore(item.source),"earned final entry restores"):
			await measure(c,"earned_final")
	if is_instance_valid(host):host.queue_free();host=null
	await settle()
	FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":records},"\t"))
	print("PC PROPORTION AUDIT COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
