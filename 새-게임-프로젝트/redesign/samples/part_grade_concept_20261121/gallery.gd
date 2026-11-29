@tool
extends Control
const FONT = preload("res://redesign/combat_pixel_font.tres")
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("171914"))
	draw_rect(Rect2(32,24,4,48),Color("ac8657"))
	draw_string(FONT,Vector2(52,54),"파츠 카드 · 등급별 디자인 시안",HORIZONTAL_ALIGNMENT_LEFT,-1,32,Color("e7dfca"))
	draw_string(FONT,Vector2(52,84),"일반 / 희귀 / 에픽",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("a7a99b"))
	var titles := ["얇은 철제 프레임","구리 보강 프레임","세라믹 장갑 케이스"]
	var detail := ["얇은 테두리 · 평평한 표면","굵은 레일 · 두 쌍의 고정쇠","밝은 외피 · 네 모서리 · 적갈색 봉인"]
	for i in range(3):
		var cx := 216+i*424
		var tw := FONT.get_string_size(titles[i],HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
		draw_string(FONT,Vector2(cx-tw*0.5,482),titles[i],HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("e0d2b7"))
		var dw := FONT.get_string_size(detail[i],HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
		draw_string(FONT,Vector2(cx-dw*0.5,510),detail[i],HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("a5a593"))
	draw_rect(Rect2(32,548,size.x-64,1),Color("434236"))
	draw_string(FONT,Vector2(36,580),"128×148 카드 · 2배 확대   /   현재 파츠 원화 유지   /   본편 미적용",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("b9b29b"))
