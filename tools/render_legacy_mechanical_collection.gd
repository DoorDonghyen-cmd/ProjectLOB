extends SceneTree
## Existing art collection, not new gameplay assets.
var canvas: Node2D
var font: Font
var entries: Array
var textures: Dictionary = {}
var output: String
var item_count := 6
var columns := 3
const BG := Color("191b1e")
const PANEL := Color("202226")
const INK := Color("ded6c4")
const MUTED := Color("aaa69c")
const ACCENT := Color("ba8b62")

func _initialize() -> void:
	var manifest_path := ProjectSettings.globalize_path("res://").path_join("../docs/art/collections/mechanical-patrol-20261119/manifest.json").simplify_path()
	output = manifest_path.get_base_dir()
	entries = JSON.parse_string(FileAccess.get_file_as_string(manifest_path)).files
	font = load("res://assets/fonts/NeoDunggeunmoPro-Regular.ttf")
	for entry in entries:
		var image := Image.load_from_file(output.path_join(entry.file))
		if image == null: quit(1); return
		textures[entry.id] = ImageTexture.create_from_image(image)
	root.size = Vector2i(1200, 860)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_factor = 1.0
	root.content_scale_size = Vector2i.ZERO
	canvas = Node2D.new()
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(canvas)
	canvas.draw.connect(draw_sheet)
	capture.call_deferred()

func draw_sheet() -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(root.size)), BG)
	canvas.draw_string(font, Vector2(30, 42), "이전 기계형 몬스터  ·  " + ("관련 6종" if item_count == 6 else "확인한 4종"), HORIZONTAL_ALIGNMENT_LEFT, -1, 27, INK)
	canvas.draw_string(font, Vector2(30, 73), "철제 청회색 / 적색 표식 / 주황빛 렌즈   ·   기존 원화 모음", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)
	var width := (float(root.size.x) - 60.0 - (columns - 1) * 16.0) / columns
	var card_size := Vector2(width, 348)
	for i in range(item_count):
		var entry: Dictionary = entries[i]
		var top := Vector2(30 + (i % columns) * (width + 16), 98 + (i / columns) * 364)
		canvas.draw_rect(Rect2(top, card_size), PANEL)
		canvas.draw_rect(Rect2(top, Vector2(card_size.x, 2)), ACCENT if i < 4 else Color("585655"))
		canvas.draw_string(font, top + Vector2(14, 29), "%02d  %s" % [i + 1, entry.label], HORIZONTAL_ALIGNMENT_LEFT, width - 28, 21, INK)
		var raw: Array = entry.preview_crop
		var source := Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3]))
		var space := Vector2(width - 36, 248)
		var factor := minf(space.x / source.size.x, space.y / source.size.y)
		var extent := (source.size * factor).round()
		var position := (top + Vector2((width - extent.x) * 0.5, 46 + (248 - extent.y) * 0.5)).round()
		canvas.draw_texture_rect_region(textures[entry.id], Rect2(position, extent), source)
		canvas.draw_string(font, top + Vector2(14, 326), str(entry.group), HORIZONTAL_ALIGNMENT_LEFT, width - 28, 17, ACCENT if i < 4 else MUTED)
	canvas.draw_string(font, Vector2(30, 845), "원본 보존  ·  비교용 표시 크기  ·  2026-11-19", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)

func capture() -> void:
	for i in range(5): await process_frame
	canvas.queue_redraw()
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(output.path_join("overview.png")) != OK: quit(1); return
	item_count = 4; columns = 2
	root.size = Vector2i(900, 860)
	for i in range(5): await process_frame
	canvas.queue_redraw()
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(output.path_join("main_four.png")) != OK: quit(1); return
	print("Existing mechanical art sheets saved: 6 sprites / 4 main sprites")
	quit(0)
