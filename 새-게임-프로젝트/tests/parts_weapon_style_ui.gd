extends "res://tests/part_design_pilot.gd"

func find(id: String) -> Control:
	var overlay: Node = host.find_child("WorkspaceOverlay",true,false)
	if overlay != null and id != "WorkspaceOverlay":
		var inside: Node = overlay.find_child(id,true,false)
		if inside != null: return inside as Control
	return host.find_child(id,true,false) as Control

func isolated() -> bool:
	return OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/parts_weapon_style_20261121/")

func select_visual(revised: bool) -> void:
	# Compare the previous physical family against the redraw; keep card skin,
	# labels, behavior, model, and the live weapon textures identical.
	Art.enabled = true
	Art.textures.clear()
	var path := "res://assets/art/parts_weapon_style_20261121/" if revised else "res://assets/art/parts_redesign_20261120/"
	for id in Live.Ammo.PARTS:
		if id == "none": continue
		for kind in ["card","badge"]:
			var file: String = path + str(id) + "_" + kind + ".png"
			if ResourceLoader.exists(file): Art.textures[str(id)+"_"+kind] = load(file)

func extra_contexts() -> void:
	for extent in [Vector2i(1280,800),Vector2i(844,390)]:
		root.size=extent
		var previous_bounds: Array=[]
		for revised in [false,true]:
			select_visual(revised)
			var c := Live.new()
			if not check(c.restore("res://tests/fixtures/faction_patrol_shop.json"),"actual shop source for gun comparison"): return
			await mount(c)
			var before := c.model.serialized_state()
			await tap("PartsButton")
			var bounds: Array=[]
			for id in ["WeaponArt","Slot1","Slot2","Slot3","Slot4","Slot5"]:
				var item := find(id)
				if item != null: bounds.append(item.get_global_rect())
			check(bounds.size()==6,"actual weapon view and all five slots present")
			if revised: check(bounds==previous_bounds,"weapon and five slot bounds unchanged")
			else: previous_bounds=bounds
			check(c.model.serialized_state()==before,"opening and drawing equipment preserves model")
			await capture("workbench_%s_%dx%d" % ["after" if revised else "before",extent.x,extent.y])
