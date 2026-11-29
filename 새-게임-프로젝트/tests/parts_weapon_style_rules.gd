extends "res://tests/part_design_rules.gd"
func isolated() -> bool:
	return OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/parts_weapon_style_20261121/")
