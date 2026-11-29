extends SceneTree
const Board = preload("res://redesign/samples/part_card_prints_20261121/board.tscn")
const Card = preload("res://redesign/samples/part_card_prints_20261121/card.gd")
const FONT = preload("res://redesign/combat_pixel_font.tres")
var output := ""

class NativeBoard extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,size),Color("1b1d1b"))
		draw_string(FONT,Vector2(28,38),"실제 카드 크기 · 128×148",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("e6dfce"))
		draw_string(FONT,Vector2(28,88),"A",HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color("cbbca4"))
		draw_string(FONT,Vector2(28,298),"B",HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color("cbbca4"))
		draw_string(FONT,Vector2(28,494),"같은 파츠로 카드 표면만 비교한 시안 · 본편 미적용",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("a9a596"))

func _initialize() -> void: run.call_deferred()

func capture(name: String) -> void:
	for i in range(8): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(name+".png"))

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/part_card_prints_20261121/"): quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,900)
	var board: Control=Board.instantiate()
	root.add_child(board)
	await capture("comparison")
	board.free()
	root.size=Vector2i(900,520)
	var native := NativeBoard.new()
	native.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(native)
	for row in range(2):
		for grade in range(3):
			var card := Card.new()
			card.position=Vector2(164+grade*240,64+row*210)
			card.size=Vector2(128,148);card.family="A" if row==0 else "B";card.grade=grade
			native.add_child(card)
			if card.plate()==null: printerr("Missing plate");quit(1);return
	await capture("native_size")
	print("PRINTED CARD CAPTURE COMPLETE")
	quit(0)
