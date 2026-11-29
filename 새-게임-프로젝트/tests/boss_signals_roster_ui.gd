extends "res://tests/boss_signals_ui.gd"
## Current encounter rows, HP, distances and starting shuffle are unmodified.
## This is a regional presentation entry, not a claim of earning the route.
func fixture(region: int, role: String):
	return Cases.make(region,1,role,"single",17)

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\","/").contains("/qa_runtime/boss_signals_20261125/roster/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");revised=true
	root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1.0;Input.emulate_mouse_from_touch=true
	for region in range(3):await inspect(region,"boss","normal",Vector2i(1280,800))
	if is_instance_valid(host):host.free()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":case_rows},"\t"))
	print("COMPLETE checks=%d failures=%d"%[checks,failures.size()]);quit(0 if failures.is_empty() else 1)
