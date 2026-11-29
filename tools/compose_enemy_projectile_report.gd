extends SceneTree
## Arrange unpainted Godot captures for the QA report.
func _initialize() -> void:
	var input := OS.get_environment("PROJECTILE_QA_INPUT")
	var output := ProjectSettings.globalize_path("res://").path_join("../docs/qa/reports/enemy_projectiles_2026-11-19").simplify_path()
	if input.is_empty(): quit(1); return
	DirAccess.make_dir_recursive_absolute(output)
	var image := Image.create(600, 932, false, Image.FORMAT_RGBA8)
	image.fill(Color("111c21"))
	for region in range(5):
		var source := Image.load_from_file(input.path_join("flight_detail_region%d_1280x800.png" % [region + 1]))
		if source == null: quit(1); return
		image.blit_rect(source, Rect2i(0, 40, 600, 180), Vector2i(0, region * 188))
	if image.save_png(output.path_join("regional_flight.png")) != OK: quit(1); return
	print("QA capture sheet saved")
	quit(0)
