extends "res://redesign/live_campaign.gd"
## QA-only price alternative. The first workshop opportunity, then 15Cr for tier two.
## No wallet grants and no changes to the live production class.
func ammo_growth_price(id: String) -> int:
	return workshop_work_price() + charge(15 * Ammo.Growth.level(id, Ammo.AMMO))
