extends SceneTree
## Asset export only: trim generated transparent margins, nearest sampling,
## binary alpha and a restrained material palette. No semantic repaint.
func _initialize() -> void:
	var image := Image.load_from_file("res://../docs/art/source-backups/pressure_projectile_20261119/source.png")
	image.convert(Image.FORMAT_RGBA8)
	# Faint alpha pixels in generated empty margins are not part of the sprite.
	# Resolve export alpha before computing the trim rectangle.
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel := image.get_pixel(x, y)
			if pixel.a < 0.5: image.set_pixel(x, y, Color.TRANSPARENT)
	image = image.get_region(image.get_used_rect())
	image.resize(18, 10, Image.INTERPOLATE_NEAREST)
	var palette: Array[Color] = [Color("222831"), Color("343d44"), Color("4c565b"), Color("68716e"),
		Color("514538"), Color("75624a"), Color("9d815d"), Color("c5a77a"),
		Color("8b442e"), Color("bb673c"), Color("e4a05c"), Color("f3d496"), Color("fff0c9")]
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel := image.get_pixel(x, y)
			if pixel.a < 0.5:
				image.set_pixel(x, y, Color.TRANSPARENT)
				continue
			var best := palette[0]
			var distance := INF
			for candidate in palette:
				var difference := Vector3(pixel.r - candidate.r, pixel.g - candidate.g, pixel.b - candidate.b).length_squared()
				if difference < distance: distance = difference; best = candidate
			image.set_pixel(x, y, best)
	var code := image.save_png("res://assets/art/pressure_projectile_20261119/pressure_slug.png")
	print("pressure export ", code, " size=", image.get_size())
	quit(0 if code == OK else 1)
