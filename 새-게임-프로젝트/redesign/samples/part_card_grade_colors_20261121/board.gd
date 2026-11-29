@tool
extends Control
const FONT = preload("res://redesign/combat_pixel_font.tres")
@export var palette_caption := "회백 · 파랑 · 보라 계열   /   카드에는 등급명 없이"
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("1b1d1b"))
	draw_string(FONT,Vector2(40,50),"파츠 카드 · 등급색 맞춤",HORIZONTAL_ALIGNMENT_LEFT,-1,30,Color("e6dfce"))
	draw_string(FONT,Vector2(40,86),palette_caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("b4b3a7"))
	draw_rect(Rect2(40,470,size.x-80,1),Color("46473f"))
	draw_string(FONT,Vector2(40,502),"같은 파츠 · 같은 내용   /   2배 확대 · 본편 미적용",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("aaa79a"))
