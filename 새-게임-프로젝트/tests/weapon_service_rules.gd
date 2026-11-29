extends SceneTree
const Actor=preload("res://redesign/weapon_actor.gd")
const Content=preload("res://redesign/content.gd")
const Surface=preload("res://redesign/surface_feedback.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label);print("FAIL: "+label)
func run()->void:
	var output:=OS.get_environment("QA_OUTPUT_DIR")
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/weapon_service_20261124/"):quit(2);return
	var before=load(ProjectSettings.globalize_path("res://../qa_runtime/weapon_service_20261124/baseline/redesign__weapon_actor.gd")).new()
	var after=Actor.new()
	before.combat_pose=true;after.combat_pose=true
	before.weapon_size_multiplier=1.15;after.weapon_size_multiplier=1.15
	for outfit in Actor.GRID_OUTFITS:
		before.set_outfit(outfit);after.set_outfit(outfit)
		for gun in Content.GUNS:
			for pose in ["idle","aim","recoil","cooling"]:
				before.configure(gun,pose,0.6);after.configure(gun,pose,0.6)
				check(after.registered_transform().is_equal_approx(before.registered_transform()),"existing wrist/aim/recoil registration stays exact "+outfit+gun+pose)
				check(after.body_texture()==before.body_texture() and after.outfit_grid_region()==before.outfit_grid_region(),"approved body sources stay exact "+outfit+gun+pose)
				if pose=="cooling":check(after.reload_amount==0.0,"cooling is a closed assembly "+gun)
			for progress in [0.0,0.15,0.4,0.65,0.9,1.0]:
				var pose:="reload_open" if progress<0.5 else "reload_seat"
				after.configure(gun,pose,0.0,progress)
				var frame:Dictionary=after.frame_for(outfit,gun,after._art_action())
				var wrist:Vector2=Actor.FOOT+(frame.grip-frame.foot)*float(frame.scale)
				check(wrist.distance_to(after.registered_transform()*Actor.WEAPONS[gun].grip)<0.01,"animated mechanism pivots on the actual wrist "+outfit+gun+str(progress))
				check(after.reload_amount>=0.0 and after.reload_amount<=1.0,"mechanism travel bounded "+gun)
				if progress in [0.0,1.0]:check(after.reload_amount==0.0,"mechanism closes at both endpoints "+gun)
			after.configure(gun,"cooling",0.0,-1.0,0.5)
			check(after.registered_vent(Vector2.ZERO,0.09).distance_to(after.registered_muzzle(Vector2.ZERO,0.09))>=3.0,"vent is on the metal behind the muzzle "+gun)
	before.free();after.free()
	# Exercise actual regional classes: a zero-armor shell must not turn into a cloth impact.
	for entry in [["res://redesign/foundry_battle_view.gd","labor_effigy",3],["res://redesign/noble_battle_view.gd","",4],["res://redesign/central_battle_view.gd","",5],["res://redesign/campaign_hud/patrol_view.gd","patrol_hound",3]]:
		var view=load(entry[0]).new()
		var species:String=entry[1]
		if species.is_empty():species=str(preload("res://redesign/noble_house.gd").BOSS) if entry[2]==4 else str(preload("res://redesign/central_guard.gd").RULER)
		var enemy:Dictionary={"species":species,"kind":"runner","hp":10,"max_hp":10,"def":0,"distance":20,"burn":0}
		if str(entry[0]).contains("foundry"):enemy["foundry_version"]=3
		if entry[2]==4:enemy["noble_version"]=1
		if entry[2]==5:enemy["central_version"]=1
		view.enemies=[enemy]
		check(view.surface_material(0)=="metal","zero armor retains the actual regional metal shell "+entry[0])
		check(view.surface_material(-1)=="body","projectile/default material path is safe "+entry[0])
		view.free()
	FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures},"  "))
	print("WEAPON SERVICE RULES COMPLETE checks=%d failures=%d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
