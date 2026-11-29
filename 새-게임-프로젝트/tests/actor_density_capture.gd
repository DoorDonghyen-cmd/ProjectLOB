extends "res://tests/launch_tour.gd"
## Steam quality (2026-11-24): the 장비 준비 figure at three sizes on a 1080p screen, to compare the
## figure's pixel size with the room art (mixed pixel density). Capture only; changes nothing.
const EquipmentActor = preload("res://redesign/equipment_actor.gd")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1920, 1080)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()
	host._open_preparation(false); await settle()
	var actors: Array = host.find_children("*", "Control", true, false).filter(func(n): return n.get_script() == EquipmentActor)
	if actors.is_empty(): print("no actor"); quit(1); return
	for value in [0.85, 0.7, 0.6]:
		actors[0].preview_scale = value
		await settle()
		await capture("prepare_actor_%d" % int(value * 100))
	print("ACTOR DENSITY captures=3")
	quit(0)
