@tool
extends Button

@export var sample_part := "opening":
	set(value):
		sample_part = value
		if Engine.is_editor_hint() and is_node_ready(): display(value, sample_caption)
@export var sample_caption := "선두 격발기":
	set(value):
		sample_caption = value
		if Engine.is_editor_hint() and is_node_ready(): display(sample_part, value)

var caption_text := ""
## The rack shows names and ★; full effects belong to the selected inspector/tooltip.
var detail_text := ""

func _ready() -> void:
	resized.connect(_layout_caption)
	display(sample_part, sample_caption)

func display(id: String, caption: String, detail: String = "") -> void:
	$Glyph.visible = not id.is_empty()
	if not id.is_empty(): $Glyph.item_id = id
	caption_text = caption
	detail_text = detail
	_layout_caption()

## Text review 2026-11-15: at 844×390 a slot is about 80px wide and "보조 연동기" was cut to
## "보조 연…". A name that does not fit is split at its last space into two lines; the glyph
## gives up the line's height.
func _layout_caption() -> void:
	var label := $Caption as Label
	var font := label.get_theme_font("font")
	var width := maxf(1.0, size.x - 8.0)
	var split := caption_text.rfind(" ")
	var two := split > 0 and size.x > 0 and font.get_string_size(caption_text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x > width
	label.text = caption_text.substr(0, split) + "\n" + caption_text.substr(split + 1) if two else caption_text
	var detail := $Detail as Label
	var extra := 0.0
	if detail != null:
		detail.text = detail_text
		detail.visible = not detail_text.is_empty()
		if detail.visible: extra = 18.0
	var line_height := ceilf(font.get_height(label.get_theme_font_size("font_size")))
	label.offset_top = -3.0 - extra - line_height * (2.0 if two else 1.0)
	label.offset_bottom = -3.0 - extra
	$Glyph.offset_bottom = label.offset_top - 3.0
