@tool
extends "res://redesign/samples/part_card_prints_20261121/card.gd"
## Palette study only. Original grade hues are mapped onto darker card surfaces.
@export var epic_amber := false
func plate() -> Texture2D:
	var amber := epic_amber and grade==2
	var key := "epic_amber" if amber else "grade_color_"+str(grade)
	if not plates.has(key):
		var file := "D_2.png" if amber else "C_"+str(grade)+".png"
		var path := ProjectSettings.globalize_path("res://redesign/samples/part_card_grade_colors_20261121/art/"+file)
		var raw := Image.load_from_file(path)
		if raw!=null: plates[key]=ImageTexture.create_from_image(raw)
	return plates.get(key) as Texture2D
