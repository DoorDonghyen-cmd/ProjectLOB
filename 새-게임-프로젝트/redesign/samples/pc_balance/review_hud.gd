extends "res://redesign/campaign_hud/combat.gd"
## The isolated comparison does not autosave an expedition.
func refresh() -> void:
	super.refresh()
	if node("StatusNote")!=null:node("StatusNote").text="비율 비교"
	if node("Other")!=null:node("Other").text="같은 전투 다시 시작"
