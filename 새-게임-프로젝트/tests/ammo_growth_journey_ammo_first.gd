extends "res://tests/ammo_growth_journey.gd"
## Declared policy sensitivity: early paid round growth, then parts-first mixed
## from region3. Same public inputs; no outcome/draw lookahead or free grants.
func workshop_step(c) -> bool:
	var original := growth_arm
	if growth_arm == "mixed" and c.region_number() <= 2: growth_arm = "ammo"
	var accepted: bool = super.workshop_step(c)
	growth_arm = original
	return accepted
