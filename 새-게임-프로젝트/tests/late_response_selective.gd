extends "res://tests/late_response_journey.gd"
## Visible inventory-gap policy. Persistent debuffs need one copy; existing
## piercing is already an armor answer. No replay/outcome-dependent selection.
func response_limit(c, desired: String) -> int:
	match Live.Ammo.source_id(desired):
		"shatter": return 0 if family_count(c,"pierce")>=3 or family_count(c,"shatter")>0 else 1
		"disrupt": return 0 if family_count(c,"disrupt")>0 else 1
		"pierce": return 0 if family_count(c,"pierce")>=4 else 1
		"vent": return 0 if family_count(c,"cool")+family_count(c,"vent")>=2 else 1
	return 2
