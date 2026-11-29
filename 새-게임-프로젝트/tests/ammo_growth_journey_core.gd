extends "res://tests/ammo_growth_journey.gd"
## Selection sensitivity: favour the equipped epic's primary-hit role over an
## ordinary passive's family. No future-draw/outcome selection.
func _ammo_choice(c) -> String:
	if not c.equipped_parts().has("siege_drive"):return super._ammo_choice(c)
	var order: Array=["pierce","basic","bypass","vent","arc","bore","chase","precise"]
	var choices: Array=c.growable_ammo_ids().filter(func(id):return Live.Ammo.is_attack(id))
	choices.sort_custom(func(a,b):
		var fa:=order.find(Live.Ammo.source_id(a));var fb:=order.find(Live.Ammo.source_id(b))
		if fa!=fb:return (fa if fa>=0 else 99)<(fb if fb>=0 else 99)
		var ga:=Live.Ammo.Growth.level(a,Live.Ammo.AMMO);var gb:=Live.Ammo.Growth.level(b,Live.Ammo.AMMO)
		if ga!=gb:return ga>gb
		var ha:=Live.Ammo.heat_delta(a,c.model.s);var hb:=Live.Ammo.heat_delta(b,c.model.s)
		return ha<hb if ha!=hb else str(a)<str(b))
	for id in choices:
		if c.s.credits-c.ammo_growth_price(id)>=reserve(c):return str(id)
	return super._ammo_choice(c)
