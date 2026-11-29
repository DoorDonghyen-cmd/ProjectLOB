extends "res://tests/art_finish_review.gd"
## Current production information pass. Place/end states are controlled QA fixtures.
const Ammo=preload("res://redesign/content.gd")
var revised := false

func forge_view():return host.find_child("WorkbenchScreen",true,false)

func forge_cases() -> void:
	var c=WorkbenchFixture.make("single")
	if not c.s.parts.has("third_striker"):c.s.parts.append("third_striker")
	c.equip("third_striker")
	await remount(c)
	var id:String=str(c.growable_ammo_ids()[0])
	await tap("Owned_"+id)
	audit_context="controlled current forge; actual growth/part commands, unchanged costs"
	await photo("forge_initial")
	var before:int=c.s.credits;var price:int=c.ammo_growth_price(id);var count:int=c.model.s.deck.size()
	if revised:
		check(forge_view().cost_breakdown.text.contains("작업비 무료"),"initial free label explicitly belongs to work fee")
	await tap("Apply");await create_timer(1.0).timeout
	check(c.s.credits==before-price and c.model.s.deck.size()==count,"one-round growth charges the original total and keeps deck size")
	await photo("forge_after")
	await tap("TabParts");await photo("forge_part")
	if revised:
		var v=forge_view();var plan:Dictionary=v.proposal()
		check(v.cost_breakdown.text.contains("작업비 %d Cr"%c.workshop_work_price()),"second work explains actual surcharge")
		check(v.cost_breakdown.text.contains("개조 %d Cr"%(int(plan.price)-c.workshop_work_price())),"part upgrade base fee is separated from surcharge")
	var stars:int=Ammo.PartsV3.stars(c.model.s,"third_striker")
	await tap("Apply")
	check(Ammo.PartsV3.stars(c.model.s,"third_striker")==stars+1,"public confirm upgrades the selected part")
	await tap("TabAmmo")
	c.s.credits=0;forge_view().refresh();await photo("forge_poor")
	check(forge_view().confirm.disabled,"insufficient credits cannot confirm")

func earned_build():
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../qa_runtime/ammo_growth_final_command_20261123/cases.json"))
	var row:Dictionary=data.cases.filter(func(item):return item.gun=="single")[0]
	var c=CurrentRun.new();check(c.restore(row.source),"earned inventory restores")
	c.s.phase="map"
	return c

func build_and_results() -> void:
	var c=earned_build();await remount(c);host.city_ui.deck();await settle()
	audit_context="earned final inventory; controlled map phase solely to inspect full editable build"
	await photo("build_full")
	if revised:
		var slots:Node=host.find_child("Slots",true,false)
		for slot in slots.get_children():
			var label:Label=slot.get_node("Caption")
			check(not label.text.contains("★"),"slot name does not repeat upgrade stars")
			check(label.size.y+0.5>=label.get_line_count()*label.get_theme_font("font").get_height(label.get_theme_font_size("font_size")),"slot name has room for every rendered line")
	host._close_workspace();await settle()
	c.s.phase="lost";c.model.s.phase="lost"
	await remount(c);await photo("result_full")
	# Keep this display fixture's already-earned ordinary/rare parts; remove the epic core.
	var ordinary:Array=c.equipped_parts().filter(func(id):return not Ammo.is_core_part(str(id),c.model.s) and not Ammo.DRIVE_PARTS.has(id))
	c.s.equipped_parts=ordinary;c._sync_equipped_parts()
	check(c.equipped_parts().size()==ordinary.size() and not ordinary.any(func(id):return Ammo.DRIVE_PARTS.has(id)),"core-free result fixture has only ordinary/rare equipped parts")
	c.s.phase="lost";c.model.s.phase="lost"
	var untouched:String=JSON.stringify([c.s,c.model.s,c.profile])
	await remount(c);await photo("result_without_core")
	if revised:
		var view:Control=host.find_child("CampaignResults",true,false)
		check(view.get_node("%CoreCaption").text.contains("장착 파츠"),"result summary does not require a core")
		for id in ordinary:
			check(view.get_node("%CoreName").text.contains(str(Ammo.part_spec(str(id),c.model.s).name)),"result lists equipped ordinary/rare part "+str(id))
	check(JSON.stringify([c.s,c.model.s,c.profile])==untouched,"opening the result changes no campaign/model/profile state")
	var empty=fresh_run();empty.s.phase="lost";empty.model.s.phase="lost"
	await remount(empty);await photo("result_empty")

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/ui_information_finish_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");revised=OS.get_environment("QA_UI_PHASE")=="after"
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	var prefs=preload("res://redesign/preferences.gd").new();prefs.data.first_steps_done=true;prefs.data.motion="instant";prefs.save_preferences()
	for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size=extent
		if is_instance_valid(host):host.free()
		if FileAccess.file_exists(Campaign.SAVE):DirAccess.remove_absolute(Campaign.SAVE)
		host=load("res://redesign/main.tscn").instantiate();host.save_enabled=false;root.add_child(host);await settle()
		await forge_cases();await build_and_results()
	if is_instance_valid(host):host.queue_free();host=null
	await settle()
	FileAccess.open(output.path_join("screens.json"),FileAccess.WRITE).store_string(JSON.stringify({"phase":OS.get_environment("QA_UI_PHASE"),"checks":checks,"failures":failures,"screens":screens},"\t"))
	print("UI INFORMATION FINISH captures=%d checks=%d failures=%d"%[screens.size(),checks,failures.size()]);quit(0 if failures.is_empty() else 1)
