extends SceneTree
## Probe (2026-11-28, 탄띠): specials a new hand run starts with, per gun, and whether the opening
## package / epic kit can push the pile past its capacity.
const Map = preload("res://redesign/campaign_content.gd")
func _initialize() -> void:
	for gun in ["single", "burst", "scatter", "heavy", "amplifier", "rewinder", "deadbolt"]:
		var c = load("res://redesign/live_campaign.gd").new()
		c.start(gun, 731042, 0, "balanced", Map.RouteMap.VERSION, "work", true)
		c.enable_special_hand()
		var focus: bool = c.Model.FocusBuild.enabled(c.s) if "Model" in c else false
		print("PILE %s specials=%d cap=%d basics=%d focus=%s kit=%s" % [gun, c.model.special_count(), c.special_capacity(), c.model.carried(), focus, str(load("res://redesign/part_grades_v3.gd").epic_kit)])
	quit(0)
