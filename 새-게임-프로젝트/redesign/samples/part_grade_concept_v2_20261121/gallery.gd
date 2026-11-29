@tool
extends Control
const FONT = preload("res://redesign/combat_pixel_font.tres")
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("171914"))
	draw_rect(Rect2(32,24,4,48),Color("ac8657"))
	draw_string(FONT,Vector2(52,54),"파츠 카드 · 외형 비교",HORIZONTAL_ALIGNMENT_LEFT,-1,32,Color("e7dfca"))
	draw_string(FONT,Vector2(52,84),"같은 파츠 · 같은 크기 · 등급명과 숫자 기호 없음",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("a7a99b"))
	draw_rect(Rect2(32,470,size.x-64,1),Color("434236"))
	draw_string(FONT,Vector2(36,500),"128×148 카드 · 2배 확대   /   프레임만 비교하는 시안   /   본편 미적용",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("b9b29b"))
