extends "res://tests/boss_signals_ui.gd"
func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/boss_signals_20261125/reuse/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");revised=true
	root.size=Vector2i(1280,800);root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1.0;Input.emulate_mouse_from_touch=true
	var c=fixture(1,"boss")
	await mount(c);host.save_enabled=false
	var b=host.campaign_hud.board
	var actor=b.machine_sprites[0]
	var vent=actor.get_node("PressureVent")
	var original: String=c.model.serialized_state()
	vent.configure(Vector2(4,4),0.1,true)
	check(vent.active and vent.visible,"reuse fixture has a live exhaust")
	b.sync(c.model.s)
	check(not vent.active and not vent.visible,"sync immediately clears live exhaust before next redraw")
	var worker: Dictionary=c.model.s.enemies.filter(func(e):return not b.Workers.winding(e))[0].duplicate(true)
	var other: Dictionary=c.model.s.duplicate(true)
	other.enemies[0]=worker
	vent.configure(Vector2(4,4),0.1,true)
	b.enemies=other.enemies.duplicate(true);b.queue_redraw();await settle()
	check(not vent.active and not vent.visible,"reused polygon cannot give an ordinary worker stale boss exhaust")
	check(c.model.serialized_state()==original,"view reuse leaves the complete model alone")
	b.sync(c.model.s);await settle()
	host.campaign_hud.select_budget(1)
	label="reuse_followup"
	await command(c,"Fire")
	await command(c,"Reload")
	await capture("reused_current_view")
	if is_instance_valid(host):host.free()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":[]},"\t"))
	print("COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
