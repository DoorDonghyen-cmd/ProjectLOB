extends SceneTree
## Technical export of generated transparent sprites; no semantic repaint.
const SPECS := {
	"slum": {"size": Vector2i(10, 4), "palette": ["343d44", "657079", "9d815d", "b9b7a2"]},
	"garden": {"size": Vector2i(14, 9), "palette": ["344852", "4a626d", "63808a", "9eb6b9", "cfbe94"]},
	"noble": {"size": Vector2i(12, 6), "palette": ["29363f", "475963", "657982", "adb7b0", "d2c3a4", "9d815d"]},
	"central": {"size": Vector2i(16, 8), "palette": ["29343b", "485456", "69706a", "929487", "b7b6a1", "793f3b", "9d5147"]},
}

func _initialize() -> void:
	var output := "res://assets/art/enemy_projectiles_20261119"
	DirAccess.make_dir_recursive_absolute(output)
	for id in SPECS:
		var image := Image.load_from_file("res://../docs/art/source-backups/enemy_projectiles_20261119/%s.png" % id)
		if image == null: quit(1); return
		image.convert(Image.FORMAT_RGBA8)
		for y in range(image.get_height()):
			for x in range(image.get_width()):
				if image.get_pixel(x, y).a < 0.5: image.set_pixel(x, y, Color.TRANSPARENT)
		image = image.get_region(image.get_used_rect())
		image.resize(SPECS[id].size.x, SPECS[id].size.y, Image.INTERPOLATE_NEAREST)
		var palette: Array = SPECS[id].palette.map(func(hex): return Color(hex))
		for y in range(image.get_height()):
			for x in range(image.get_width()):
				var pixel := image.get_pixel(x, y)
				if pixel.a < 0.5: image.set_pixel(x, y, Color.TRANSPARENT); continue
				var best: Color = palette[0]
				var distance := INF
				for candidate in palette:
					var difference := Vector3(pixel.r - candidate.r, pixel.g - candidate.g, pixel.b - candidate.b).length_squared()
					if difference < distance: distance = difference; best = candidate
				image.set_pixel(x, y, best)
		if image.save_png(output.path_join("%s.png" % id)) != OK: quit(1); return
		print(id, " exported ", image.get_size())
	quit(0)
