extends "res://redesign/samples/pc_balance/review_hud.gd"
const CandidateLayouts=[
	preload("res://redesign/samples/pc_balance/slum.gd"),
	preload("res://redesign/samples/pc_balance/foundry.gd"),
	preload("res://redesign/samples/pc_balance/garden.gd"),
	preload("res://redesign/samples/pc_balance/noble.gd"),
	preload("res://redesign/samples/pc_balance/central.gd"),
	preload("res://redesign/samples/pc_balance/patrol.gd")]

func _ready() -> void:
	super._ready()
	# Build the very same regional board with its candidate scale override before
	# its _ready. No script-state migration or changes to the shared board classes.
	var previous:Control=board
	var parent:Node=previous.get_parent();var position_in_parent:=previous.get_index()
	previous.remove_child(part_strip)
	parent.remove_child(previous);previous.free()
	board=host._new_battle_view()
	board.projectile_inspected.disconnect(host._combat_projectile_details)
	board.set_script(CandidateLayouts[int(host.campaign.s.region)])
	board.name="Battle";board.minimum_battle_height=80.0
	board.custom_minimum_size=Vector2(0,80);board.size_flags_vertical=Control.SIZE_EXPAND_FILL
	board.character_reference_height=300.0;board.proximity_warning_enabled=true
	parent.add_child(board);parent.move_child(board,position_in_parent)
	board.enemy_inspected.connect(inspect_enemy)
	board.reinforcement_inspected.connect(inspect_reinforcement)
	board.projectile_inspected.connect(inspect_projectile)
	board.add_child(part_strip);board.resized.connect(place_part_strip)
	board.set_route_background(int(host.campaign.s.region),int(host.campaign.s.floor),int(host.campaign.region_info().floors),int(host.campaign.s.get("map_version",1)))
	refresh()

func refresh() -> void:
	super.refresh()
	# Authored action width is unchanged; the replacement board queues a parent
	# container sort, so an early fit query can temporarily see a narrow button.
	# Keep the existing 32px primary label rather than capturing that transient 16.
	if node("FireName")!=null:node("FireName").add_theme_font_size_override("font_size",32)
