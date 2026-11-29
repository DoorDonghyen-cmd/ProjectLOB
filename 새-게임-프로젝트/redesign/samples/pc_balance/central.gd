@tool
extends "res://redesign/campaign_hud/central_view.gd"
func actor_factor() -> float:
	return super.actor_factor()*preload("res://redesign/samples/pc_balance/sizing.gd").actor_factor(self)
