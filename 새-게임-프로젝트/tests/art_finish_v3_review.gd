extends "res://tests/art_finish_review.gd"
## 아트 마감·통일성 점검 (2026-11-30, 사용자 "아트의 마감, 통일성 이러한 부분들을 중점으로 점검해주면
## 좋겠어"): the 11-25 production audit, with runs started the way the title starts them now (승천 ·
## 손패 장전 · 탄환 v3), so the hand-loading panel, v3 cards, outfits and gate appear as players see them.

func fresh_run():
	var c = CurrentRun.new()
	c.draw_seed_for_replay = func(): return "241124"
	c.start("single", 17, 0, "balanced", CurrentRun.Content.RouteMap.VERSION, "work", true)
	c.begin_ascension()
	c.enable_special_hand()
	while c.departure_pending(): c.advance_departure(true)
	return c
