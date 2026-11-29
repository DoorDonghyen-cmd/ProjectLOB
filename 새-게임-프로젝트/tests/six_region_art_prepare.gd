extends SceneTree
func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://").path_join("../").simplify_path()+"/"
	for pose in ["idle","prepare"]:
		var art := Image.load_from_file(base+"docs/art/source-backups/six_regions_20261119/slum_boss_"+pose+".png")
		art.convert(Image.FORMAT_RGBA8)
		# Technical cutout: discard the generator's soft alpha fringe, then register
		# each pose at a native pixel size. No silhouette is painted or changed.
		for y in range(art.get_height()):
			for x in range(art.get_width()):
				var c := art.get_pixel(x,y)
				c.a = 1.0 if c.a >= 0.82 else 0.0
				art.set_pixel(x,y,c)
		var trim: Image = art.get_region(art.get_used_rect())
		var height := 68 if pose == "idle" else 56
		trim.resize(roundi(trim.get_width()*float(height)/trim.get_height()),height,Image.INTERPOLATE_NEAREST)
		var target: String = base+"새-게임-프로젝트/assets/art/six_regions_20261119/slum_boss_"+pose+".png"
		assert(trim.save_png(target)==OK)
		print("%s %s" % [pose,trim.get_size()])
	quit()
