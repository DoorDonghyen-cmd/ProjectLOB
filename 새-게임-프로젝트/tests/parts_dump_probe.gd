extends SceneTree
## Probe (2026-11-27, 사용자: "파츠 효과도 검토해 줘"): every part as a new hand-loading run reads it —
## id, name, grade, slot kind, effect text — to review against 특수탄 손패 장전.
const Map = preload("res://redesign/campaign_content.gd")
const Content = preload("res://redesign/content.gd")

func _initialize() -> void:
	var c = load("res://redesign/live_campaign.gd").new()
	c.start("single", 731042, 0, "balanced", Map.RouteMap.VERSION, "work", true)
	c.enable_special_hand()
	var s: Dictionary = c.model.s
	for id in Content.PartsV3.GRADES:
		if not Content.PARTS.has(id): print("PART %s | (missing)" % id); continue
		var spec: Dictionary = Content.part_spec(str(id), s)
		print("PART %s | %s | %s | %s | %s" % [id, spec.get("name", ""), ["일반", "희귀", "에픽"][int(Content.PartsV3.GRADES[id])], str(spec.get("value", "")).replace("
", " / "), str(spec.get("text", "")).replace("
", " / ")])
	quit(0)
