extends "res://tests/response_purchase_journey.gd"
## Historical diagnostic adapter. Shared decisions now live in the existing
## response purchase comparison; retain the original factorial switches.
func decision_mode() -> String:
	var heat := OS.get_environment("QA_DEADBOLT_HEAT") == "1"
	var budget := OS.get_environment("QA_DEADBOLT_BUDGET") == "1"
	return "both" if heat and budget else "heat" if heat else "budget" if budget else "original"
