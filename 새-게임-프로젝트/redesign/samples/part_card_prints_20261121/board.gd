@tool
extends Control
const FONT = preload("res://redesign/combat_pixel_font.tres")
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("1b1d1b"))
	draw_string(FONT,Vector2(40,46),"파츠 카드 · 두 가지 새 방향",HORIZONTAL_ALIGNMENT_LEFT,-1,28,Color("e6e0d2"))
	draw_string(FONT,Vector2(40,88),"A   인쇄 표찰",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("cbbca4"))
	draw_string(FONT,Vector2(40,468),"B   금속 인쇄",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("cbbca4"))
	draw_rect(Rect2(40,836,size.x-80,1),Color("46473f"))
	draw_string(FONT,Vector2(40,870),"같은 파츠 · 같은 내용 · 등급명 없음   /   2배 확대 · 본편 미적용",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("aca99b"))
