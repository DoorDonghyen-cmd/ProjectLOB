extends SceneTree
const Board = preload("res://redesign/samples/part_card_grade_colors_20261121/board.tscn")
const AmberBoard = preload("res://redesign/samples/part_card_grade_colors_20261121/amber_board.tscn")
const Card = preload("res://redesign/samples/part_card_grade_colors_20261121/card.gd")
const Prior = preload("res://redesign/samples/part_card_prints_20261121/card.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
var output := ""

class NativeBoard extends Control:
	var amber := false
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,size),Color("1b1d1b"))
		draw_string(FONT,Vector2(24,38),"실제 카드 크기 · 128×148",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("e6dfce"))
		draw_string(FONT,Vector2(24,88),"기존 보라" if amber else "직전A",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("b4af9f"))
		draw_string(FONT,Vector2(24,298),"호박색 안" if amber else "등급색",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("cabaa0"))
		draw_string(FONT,Vector2(24,494),"같은 파츠로 비교 · 등급명 없음 · 본편 미적용",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("aaa79a"))

func _initialize() -> void: run.call_deferred()
func capture(name: String) -> void:
	for i in range(8): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(name+".png"))

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/part_card_grade_colors_20261121/"): quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	var amber := OS.get_environment("QA_EPIC_AMBER")=="1"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,520)
	var board: Control=AmberBoard.instantiate() if amber else Board.instantiate()
	root.add_child(board)
	await capture("overview")
	board.free()
	root.size=Vector2i(900,520)
	var native := NativeBoard.new()
	native.amber=amber
	native.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(native)
	for row in range(2):
		for grade in range(3):
			var card: Control=Prior.new() if row==0 and not amber else Card.new()
			card.position=Vector2(164+grade*240,64+row*210);card.size=Vector2(128,148);card.grade=grade
			if amber: card.epic_amber=row==1
			native.add_child(card)
			if card.plate()==null: printerr("Missing grade color surface");quit(1);return
	await capture("native_comparison")
	print("GRADE COLOR CARD CAPTURE COMPLETE")
	quit(0)
