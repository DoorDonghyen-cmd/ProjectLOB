extends "res://tests/supply_live_ui.gd"
const Live = preload("res://redesign/live_campaign.gd")
const Art = preload("res://redesign/part_equipment_art.gd")
const Style = preload("res://redesign/ui/part_grade_style.gd")
var records: Array = []

class Lineup extends "res://redesign/live_campaign.gd":
	var samples: Array = []
	func part_rewards() -> Array: return samples if boss_loot() else super.part_rewards()

func isolated() -> bool:
	return OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/part_redesign_20261120/")

func select_visual(revised: bool) -> void:
	Art.enabled = revised

func extra_contexts() -> void:
	pass

func run() -> void:
	if not isolated(): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	Input.emulate_mouse_from_touch = true
	var source := "res://tests/fixtures/part_art_reward.json"
	var sample_sets := [["lens","third_striker","siege_drive"],["magazine_tail","opening","thermal_drive"]]
	for extent in [Vector2i(1280,800),Vector2i(1170,540),Vector2i(844,390)]:
		root.size = extent
		for set_index in range(sample_sets.size()):
			var previous_rects: Array = []
			var previous_model := ""
			for revised in [false,true]:
				select_visual(revised)
				var c := Lineup.new()
				if not check(c.restore(source),"earned visual source restores"): quit(1); return
				c.samples = sample_sets[set_index]
				await mount(c)
				if find("ToolLeave") != null:
					await tap("ToolLeave") # Close the actual pending tool choice through its public input.
				# The public tool choice legitimately synchronizes campaign fields.
				# Compare the same settled choice, then test only the repaint itself.
				var before := c.model.serialized_state()
				if revised: check(before==previous_model,"same model after identical public input")
				else: previous_model=before
				await settle()
				var rects: Array = []
				for id in c.samples:
					var card := find("city_reward_"+str(id))
					check(card != null,"real reward component shows "+id)
					if card != null: rects.append(card.get_global_rect())
					if revised: check(Art.texture(id,"card") != null and Art.texture(id,"badge") != null,"new source and badge registered "+id)
				if revised: check(previous_rects==rects,"same layout and card bounds")
				else: previous_rects = rects
				check(c.model.serialized_state()==before,"art leaves battle and draw state untouched")
				var label := "%s_%d_%dx%d" % ["after" if revised else "before",set_index,extent.x,extent.y]
				await capture(label)
				records.append({"file":label+".png","revised":revised,"parts":c.samples,"rects":rects.map(func(r): return [r.position.x,r.position.y,r.size.x,r.size.y])})
	await extra_contexts()
	Art.enabled = true
	FileAccess.open(output.path_join("pilot.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"records":records},"  "))
	print("PART DESIGN PILOT checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
