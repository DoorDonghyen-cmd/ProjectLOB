@tool
extends "res://redesign/samples/hud/prototype_battle_view.gd"
func actor_factor() -> float:
	return super.actor_factor()*preload("res://redesign/samples/pc_balance/sizing.gd").actor_factor(self)
