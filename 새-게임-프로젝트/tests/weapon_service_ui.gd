extends "res://tests/representative_combat_ui.gd"
## Art fixtures and actual public service commands. No player storage or balance edits.
const Actor = preload("res://redesign/weapon_actor.gd")
const Surface = preload("res://redesign/surface_feedback.gd")
var servicing := false
var service_rows: Array = []
var service_images: Array[Image] = []
var last_sample := -1
var current_service := ""
var is_after := false

func observe_service() -> void:
	if not servicing or not is_instance_valid(host.campaign_hud): return
	var frame := int(Time.get_ticks_msec()/50)
	if frame == last_sample: return
	last_sample = frame
	var b = host.campaign_hud.board
	var a = b.weapon_viewport.get_node("Actor")
	service_rows.append({"case":current_service,"pose":a.pose_id,"opening":a.reload_amount,"progress":b.hero_reload_progress,"turn":b.reload_tick,"time_scale":Engine.time_scale})
	service_images.append(root.get_texture().get_image())
	check(is_equal_approx(Engine.time_scale,1.0),"local service animation leaves simulation clock alone")
	if is_after and a.pose_id == "cooling": check(is_zero_approx(a.reload_amount),"actual cooling keeps ammunition mechanism closed " + current_service)

func service_static(gun: String, suffix: String) -> void:
	var c = make_current(gun)
	await mount(c); host.save_enabled = false
	var b = host.campaign_hud.board
	b.set_process(false); b.reduced_feedback=false; b.fast_forward=false
	var original: String = c.model.serialized_state()
	for state in [["cooling",0.4],["reload",0.15],["reload",0.4],["reload",0.65],["reload",0.9],["aim",0.0]]:
		b.hero_action=state[0]; b.hero_reload_progress=state[1]; b.reload_progress=state[1]
		b.cooling=state[0]=="cooling"; b.heat_debt=6 if b.cooling else 0
		b.reload_tick=1 if state[0] in ["cooling","reload"] else 0
		b._update_weapon_actor(); b.queue_redraw(); await settle()
		await capture("%s_%s_%s_%d" % [gun,suffix,state[0],int(state[1]*100)])
	check(original==c.model.serialized_state(),"pose probes preserve full model " + gun + suffix)
	b.set_process(true)

func public_command(c, command: String, record: bool = false) -> bool:
	var oracle=Model.new(); oracle.s=c.model.s.duplicate(true)
	var legal: bool=oracle.fire() if command=="Fire" else oracle.cool_magazine() if command=="Cool" else oracle.reload_magazine()
	if not check(legal,"legal command " + command + current_service): return false
	service_images.clear(); last_sample=-1; servicing=record
	await tap(command)
	servicing=false
	check(canonical(c.model.s)==canonical(oracle.s),"full model/history/RNG exact " + command + current_service)
	if record and not service_images.is_empty():
		var dest:=output.path_join(current_service+"_"+command)
		DirAccess.make_dir_recursive_absolute(dest)
		for i in range(service_images.size()): service_images[i].save_png(dest.path_join("%03d.png"%i))
	return true

func service_public(gun: String, suffix: String, mode: String) -> void:
	var c=make_current(gun)
	c.model.s.heat=5
	c.sync_combat(); await mount(c); host.save_enabled=false
	var feedback=host.campaign_hud.hud.feedback
	feedback.preferences.data.motion=mode; feedback.preferences.data.effects_volume=0.0; feedback.configure()
	host.campaign_hud.board.speed_scale=1.0 if mode=="normal" else 0.55
	host.campaign_hud.select_budget(1)
	current_service=gun+"_"+suffix+"_"+mode
	await public_command(c,"Cool",true)
	# Fire the actual sealed round before asking Deadbolt to exchange its magazine.
	var unlocked:=false
	for attempt in range(10):
		var probe=Model.new(); probe.s=c.model.s.duplicate(true)
		if probe.reload_magazine(): unlocked=true; break
		if c.model.s.heat>0: await public_command(c,"Cool")
		host.campaign_hud.select_budget(1)
		if not await public_command(c,"Fire"): return
	check(unlocked,"weapon rules allow the requested reload " + current_service)
	if unlocked: await public_command(c,"Reload",true)
	var b=host.campaign_hud.board
	check(b.reload_tick==0 and not b.cooling and b.hero_reload_progress==0,"service state clears " + current_service)
	var path:=output.path_join(current_service+".json")
	var restored=Live.new()
	check(c.save(path)==OK and restored.restore(path) and canonical(restored.model.s)==canonical(c.model.s),"save and resume exact after service " + current_service)

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/weapon_service_20261124/"): quit(2); return
	output=OS.get_environment("QA_OUTPUT_DIR")
	is_after=OS.get_environment("QA_SERVICE_STAGE")=="after"
	root.content_scale_size=Vector2i.ZERO; root.content_scale_factor=1.0
	Input.emulate_mouse_from_touch=true
	RenderingServer.frame_post_draw.connect(observe_service)
	for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size=extent
		var suffix:="%dx%d"%[extent.x,extent.y]
		for gun in ["single","rewinder","deadbolt"]:
			await service_static(gun,suffix)
			if is_after:
				await service_public(gun,suffix,"normal" if extent.x==1920 else "fast")
				await service_public(gun,suffix,"instant")
	RenderingServer.frame_post_draw.disconnect(observe_service)
	FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"service_rows":service_rows},"  "))
	print("WEAPON SERVICE COMPLETE checks=%d failures=%d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
