extends SceneTree
## Preserve occupied aspect ratio; export each screen grid directly from source.
const SPECS := {
	"slum": {"desktop": Vector2i(20, 8), "compact": Vector2i(14, 6), "palette": ["2a3039","3c424b","505961","6f787d","92968c","beb7a4","665543","8b7053","ab8d65"]},
	"garden": {"desktop": Vector2i(28, 18), "compact": Vector2i(20, 12), "palette": ["2b414c","3e5863","53727d","71909a","9bb5b9","c3d1c8"]},
	"noble": {"desktop": Vector2i(24, 12), "compact": Vector2i(16, 8), "palette": ["2b3541","3d4a59","576575","768392","a2adb0","d9d0ba","746040","a28956","c2ab74"]},
	"central": {"desktop": Vector2i(32, 16), "compact": Vector2i(22, 12), "palette": ["2a313b","3f4b52","5c6b6e","7c8987","a4a799","c5c3ae","733a37","a8534c","ba6a5d"]},
}

func _initialize() -> void:
	var output := "res://assets/art/enemy_projectiles_20261119_v2"
	DirAccess.make_dir_recursive_absolute(output)
	for id in SPECS:
		var source := Image.load_from_file("res://../docs/art/source-backups/enemy_projectiles_20261119_v2/%s.png" % id)
		if source == null: quit(1); return
		source.convert(Image.FORMAT_RGBA8)
		for y in range(source.get_height()):
			for x in range(source.get_width()):
				if source.get_pixel(x, y).a < 0.5: source.set_pixel(x, y, Color.TRANSPARENT)
		source = source.get_region(source.get_used_rect())
		for variant in ["desktop", "compact"]:
			var target: Vector2i = SPECS[id][variant]
			var factor := minf(float(target.x) / source.get_width(), float(target.y) / source.get_height())
			var occupied := Vector2i(maxi(1, roundi(source.get_width() * factor)), maxi(1, roundi(source.get_height() * factor)))
			var sprite: Image = source.duplicate()
			sprite.resize(occupied.x, occupied.y, Image.INTERPOLATE_NEAREST)
			var palette: Array = SPECS[id].palette.map(func(hex): return Color(hex))
			for y in range(sprite.get_height()):
				for x in range(sprite.get_width()):
					var pixel: Color = sprite.get_pixel(x, y)
					if pixel.a < 0.5: sprite.set_pixel(x, y, Color.TRANSPARENT); continue
					var best: Color = palette[0]
					var distance := INF
					for candidate in palette:
						var difference := Vector3(pixel.r - candidate.r, pixel.g - candidate.g, pixel.b - candidate.b).length_squared()
						if difference < distance: distance = difference; best = candidate
					sprite.set_pixel(x, y, best)
			var canvas := Image.create(target.x, target.y, false, Image.FORMAT_RGBA8)
			canvas.fill(Color.TRANSPARENT)
			canvas.blit_rect(sprite, Rect2i(Vector2i.ZERO, occupied), Vector2i((target - occupied) / 2))
			if canvas.save_png(output.path_join("%s_%s.png" % [id, variant])) != OK: quit(1); return
			print(id, " ", variant, " canvas=", target, " occupied=", occupied)
	quit(0)
