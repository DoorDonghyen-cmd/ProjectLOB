extends SceneTree
## Compare unpainted live captures. Each row is region 1..5, old left/new right.
func _initialize() -> void:
	var input := OS.get_environment("PROJECTILE_QA_INPUT")
	var output := ProjectSettings.globalize_path("res://").path_join("../docs/qa/reports/enemy_projectiles_v2_2026-11-19").simplify_path()
	var before := ProjectSettings.globalize_path("res://").path_join("../docs/qa/reports/enemy_projectiles_2026-11-19").simplify_path()
	if input.is_empty(): quit(1); return
	DirAccess.make_dir_recursive_absolute(output)
	var compare := Image.create(1208, 692, false, Image.FORMAT_RGBA8)
	var after := Image.create(600, 692, false, Image.FORMAT_RGBA8)
	compare.fill(Color("111c21")); after.fill(Color("111c21"))
	for region in range(5):
		var name := "flight_detail_region%d_1280x800.png" % [region + 1]
		var old := Image.load_from_file(before.path_join(name))
		var current := Image.load_from_file(input.path_join(name))
		if old == null or current == null: quit(1); return
		compare.blit_rect(old, Rect2i(0, 60, 600, 132), Vector2i(0, region * 140))
		compare.blit_rect(current, Rect2i(0, 60, 600, 132), Vector2i(608, region * 140))
		after.blit_rect(current, Rect2i(0, 60, 600, 132), Vector2i(0, region * 140))
	if compare.save_png(output.path_join("before_after.png")) != OK: quit(1); return
	if after.save_png(output.path_join("regional_flight.png")) != OK: quit(1); return
	print("v2 comparison sheets saved")
	quit(0)
