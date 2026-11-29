extends "res://tests/part_design_pilot.gd"
const Concept = preload("res://redesign/samples/part_grade_concept_v2_20261121/card.gd")
const Gallery = preload("res://redesign/samples/part_grade_concept_v2_20261121/gallery.tscn")
const FONT = preload("res://redesign/combat_pixel_font.tres")
const IDS := ["magazine_tail","third_striker","siege_drive"]

class SmallBoard extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,size),Color("171914"))
		draw_string(FONT,Vector2(24,38),"동일 파츠 · 실제 크기128×148",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("e1d9c3"))
		draw_string(FONT,Vector2(24,76),"현재",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("9d9e90"))
		draw_string(FONT,Vector2(24,262),"문구 없이",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("c9b38b"))
		draw_string(FONT,Vector2(24,450),"선택 시",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("d5b478"))
		draw_string(FONT,Vector2(24,626),"같은 파츠를 각 등급 틀에 넣은 비교용 표시 · 등급 승급 규칙을 뜻하지 않음",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("a6a28f"))

func add_card(parent: Control,at: Vector2,grade: int,id: String,old: bool=false,selected: bool=false) -> Control:
	var card := Concept.new()
	card.position=at;card.size=Vector2(128,148);card.grade=grade;card.part_id=id;card.current_frame=old;card.selected=selected
	parent.add_child(card)
	return card

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/part_grade_concept_v2_20261121/"): quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	var original_scale_mode := root.content_scale_mode
	var original_scale_size := root.content_scale_size
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,520)
	var gallery: Control=Gallery.instantiate()
	root.add_child(gallery)
	await capture("overview")
	gallery.free()
	root.size=Vector2i(900,650)
	var small := SmallBoard.new()
	small.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(small)
	for grade in range(3):
		for row in range(3):
			add_card(small,Vector2(180+grade*236,58+row*186),grade,"lens",row==0,row==2)
	await capture("native_scale")
	small.free()
	root.content_scale_mode=original_scale_mode
	root.content_scale_size=original_scale_size
	Input.emulate_mouse_from_touch=true
	var bounds_record: Array=[]
	for extent in [Vector2i(1170,540),Vector2i(844,390)]:
		root.size=extent
		var c := Lineup.new()
		if not check(c.restore("res://tests/fixtures/part_art_reward.json"),"isolated earned source restores"): quit(1);return
		c.samples=IDS
		await mount(c)
		if find("ToolLeave")!=null: await tap("ToolLeave")
		# Let the ordinary equipment-unlock toast finish before a design capture.
		await create_timer(3.0).timeout
		var snapshot := c.model.serialized_state()
		await capture("current_%dx%d" % [extent.x,extent.y])
		for grade in range(3):
			var button := find("city_reward_"+IDS[grade])
			if not check(button!=null,"preview target exists"): quit(1);return
			var before := button.get_global_rect()
			for child in button.get_children():
				if child is CanvasItem: child.visible=false
			var card := Concept.new()
			card.grade=grade;card.part_id=IDS[grade]
			card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			button.add_child(card)
			await settle()
			check(before==button.get_global_rect(),"preview preserves existing card bounds")
			bounds_record.append({"viewport":[extent.x,extent.y],"grade":grade,"rect":[before.position.x,before.position.y,before.size.x,before.size.y]})
		check(c.model.serialized_state()==snapshot,"preview leaves model and draw state untouched")
		await capture("proposed_%dx%d" % [extent.x,extent.y])
	FileAccess.open(output.path_join("capture.json"),FileAccess.WRITE).store_string(JSON.stringify({"status":"mockup only; no production style change","checks":checks,"failures":failures,"bounds":bounds_record},"  "))
	print("PART GRADE CONCEPT COMPLETE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
