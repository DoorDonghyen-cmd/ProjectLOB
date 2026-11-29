extends "res://tests/place_roles_ui.gd"
## Current live screens, controlled wardrobe/route art fixtures, isolated storage.
const CostumeData=preload("res://redesign/content.gd")
var samples:Array=[]

func alpha_pair(viewport:SubViewport,item:CanvasItem,before:Material,after:Material,label:String) -> void:
	item.material=before;item.queue_redraw();await settle();await RenderingServer.frame_post_draw
	var original:Image=viewport.get_texture().get_image();var bytes:PackedByteArray=original.get_data()
	item.material=after;item.queue_redraw();await settle();await RenderingServer.frame_post_draw
	var final:Image=viewport.get_texture().get_image();var revised:PackedByteArray=final.get_data()
	var alpha_errors:=0;var visible:=0;var changed:=0
	for i in range(3,bytes.size(),4):
		if bytes[i]!=revised[i]:alpha_errors+=1
		if bytes[i]>0:
			visible+=1
			if bytes[i-1]!=revised[i-1] or bytes[i-2]!=revised[i-2] or bytes[i-3]!=revised[i-3]:changed+=1
	check(visible>500 and alpha_errors==0,"native GPU alpha silhouette exact "+label)
	check(changed>0,"actual local lighting reaches composed pixels "+label)
	samples.append({"label":label,"visible":visible,"alpha_errors":alpha_errors,"rgb_changed":changed})
	if label in ["workshop_carrier","equipment_carrier"]:
		original.save_png(output.path_join(label+"_original.png"));final.save_png(output.path_join(label+"_lit.png"))

func masks() -> void:
	var viewport:=SubViewport.new();viewport.size=Vector2i(512,512);viewport.transparent_bg=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var room:=TextureRect.new();room.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;room.texture=load("res://assets/art/service_background_grouped_20261025/workshop.png");room.size=Vector2(512,512);room.self_modulate.a=0.0;viewport.add_child(room)
	var actor=load("res://redesign/workbench/actor.gd").new();actor.size=room.size;room.add_child(actor)
	var finish:Material=actor.material
	var legacy:=ShaderMaterial.new();legacy.shader=load("res://redesign/monster_alpha_cutout.gdshader");legacy.set_shader_parameter("shadow_lift",0.65)
	for outfit in CostumeData.OUTFITS:
		actor.profile=load("res://redesign/service_actor_catalog.gd").resolve(str(outfit),"workshop").profile
		await alpha_pair(viewport,actor,legacy,finish,"workshop_"+str(outfit))
	viewport.free()
	var composed=load("res://redesign/equipment_actor.gd").new();composed.size=Vector2(480,496);root.add_child(composed)
	composed.actor_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport=SubViewport.new();viewport.size=Vector2i(480,496);viewport.transparent_bg=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(viewport)
	var portrait:=Sprite2D.new();portrait.centered=false;portrait.texture=composed.actor_viewport.get_texture();portrait.region_enabled=true;portrait.region_rect=composed.SOURCE_RECT;portrait.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;viewport.add_child(portrait)
	for outfit in CostumeData.OUTFITS:
		composed.set_loadout(str(outfit),"single")
		await alpha_pair(viewport,portrait,null,composed.portrait_layer.material,"equipment_"+str(outfit))
	viewport.free();composed.free()

func stable_room() -> void:
	for frame in range(12):await process_frame
	for item in host.find_children("*","CanvasItem",true,false):item.queue_redraw()
	await RenderingServer.frame_post_draw

func picture(label:String,view:Control,actor:Control,room:Control) -> void:
	await stable_room()
	var rect:Rect2=actor.display_rect() if actor.has_method("display_rect") else actor.actor_rect()
	var area:Rect2=actor.get_global_transform_with_canvas()*rect
	var row:Dictionary={"label":label,"size":str(root.size),"actor":str(area),"room":str(room.get_global_rect()),"view":str(view.get_global_rect())}
	row.content_scale=root.content_scale_factor
	if actor.has_method("display_rect"):
		row.boots=str(actor.get_global_transform_with_canvas()*(rect.position+(actor.WeaponActor.FOOT-actor.SOURCE_RECT.position)*rect.size.x/actor.SOURCE_RECT.size.x))
	else:row.boots=str(actor.get_global_transform_with_canvas()*(rect.position+rect.size*actor.profile.foot_in_source))
	if view.name=="EquipmentScreen":
		row.launch=str(view.launch.get_global_rect())
		check(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(view.launch.get_global_rect()),"launch remains visible "+label)
	check(area.size.x>0 and area.size.y>0,"real composed actor is visible "+label)
	samples.append(row)
	await capture(label)
	print("CAPTURE "+label)

func preparation(extent:Vector2i) -> void:
	root.size=extent
	if is_instance_valid(host):host.free()
	host=load("res://redesign/main.tscn").instantiate();root.add_child(host)
	host.save_enabled=false;await settle();host._open_preparation();await stable_room()
	var view=host.find_child("EquipmentScreen",true,false)
	check(view!=null,"production preparation scene mounted")
	var launch:Rect2=view.launch.get_global_rect()
	for outfit in ["work","carrier"]:
		await press("outfit_select_"+outfit)
		check(host.selected_outfit_id==outfit,"public outfit choice updates live character "+outfit)
		await picture("equipment_%s_%dx%d"%[outfit,extent.x,extent.y],view,view.find_child("OutfitPortrait",true,false),view.get_node("Backdrop"))
		check(view.launch.get_global_rect()==launch,"changing costume preserves launch geometry")
	await press("weapon_select_burst")
	check(host.selected_weapon_id=="burst","public weapon choice updates live loadout")
	await picture("equipment_carrier_burst_%dx%d"%[extent.x,extent.y],view,view.find_child("OutfitPortrait",true,false),view.get_node("Backdrop"))

func workbench(extent:Vector2i) -> void:
	root.size=extent
	# Existing place_roles fixture uses real current workshop binding and commands.
	# It grants preview parts/route position; it is not natural acquisition proof.
	var c=workshop_run("support_link")
	await mount(c);host.save_enabled=false;await stable_room()
	var view=host.find_child("WorkbenchScreen",true,false)
	if not check(view!=null,"current campaign mounts real workshop"):return
	var state:String=JSON.stringify({"campaign":c.s,"combat":c.model.s,"profile":c.profile})
	for outfit in ["work","carrier"]:
		# Presentation-only pose selection; do not change the owned campaign outfit.
		view.get_node("Room/Actor").profile=view.Actors.resolve(outfit,"workshop").profile
		await picture("workshop_%s_%dx%d"%[outfit,extent.x,extent.y],view,view.get_node("Room/Actor"),view.get_node("Room"))
	await press("Tab5")
	check(JSON.stringify({"campaign":c.s,"combat":c.model.s,"profile":c.profile})==state,"pose and real tab preview leave all run data unchanged")
	await picture("workshop_parts_%dx%d"%[extent.x,extent.y],view,view.get_node("Room/Actor"),view.get_node("Room"))

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/indoor_cohesion_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1.0;Input.emulate_mouse_from_touch=true
	if OS.get_environment("QA_INDOOR_MASKS")=="1":await masks()
	elif OS.get_environment("QA_INDOOR_CANDIDATES")=="1":
		root.size=Vector2i(1920,1080)
		var c=workshop_run("support_link");await mount(c);host.save_enabled=false;await stable_room()
		var view=host.find_child("WorkbenchScreen",true,false)
		var actor=view.get_node("Room/Actor")
		var shader:=Shader.new()
		shader.code=FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/indoor_cohesion_20261125/baseline/spatial_and_tone_probe.gdshader"))
		var trial:=ShaderMaterial.new();trial.shader=shader
		trial.set_shader_parameter("alpha_cutout",true);trial.set_shader_parameter("shadow_lift",0.65);trial.set_shader_parameter("lamp_strength",0.08)
		actor.material=trial
		for step in [0,16,12]:
			actor.material.set_shader_parameter("detail_step",0.0)
			actor.material.set_shader_parameter("value_steps",float(step))
			await picture("workshop_tone_%d"%step,view,actor,view.get_node("Room"))
	else:
		for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
			await preparation(extent)
			await workbench(extent)
	if is_instance_valid(host):host.free()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"samples":samples},"\t"))
	print("INDOOR COHESION COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
