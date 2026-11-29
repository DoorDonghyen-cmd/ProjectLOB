@tool
extends VBoxContainer
const Art = preload("res://redesign/pipe_map/art.gd")
const MapMaterial = preload("res://redesign/pipe_map/material.gd")
var region := 0
var progress := 0.0
const World = preload("res://redesign/world_regions.gd")
var path: Array = World.LEGACY
func configure(current_region: int, depth: float, map_version: int = 5) -> void:
	region = current_region
	path = World.order(map_version)
	progress = clampf(depth,0,1)
	if map_version >= 6 and not has_node("Zone5"):
		var extra := get_node("Zone0").duplicate()
		extra.name = "Zone5"
		add_child(extra)
		var gap := Control.new()
		gap.name = "Space6"
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(gap)
		# Keep the same rail width and row type; distribute the existing spare height.
		for child in get_children():
			if str(child.name).begins_with("Space"): child.custom_minimum_size.y = 4
	if map_version >= 6:
		var reverse := path.duplicate()
		reverse.reverse()
		var insertion := 1
		for at in range(reverse.size()):
			move_child(get_node("Space"+str(at)),insertion)
			move_child(get_node("Zone"+str(reverse[at])),insertion+1)
			insertion += 2
		move_child(get_node("Space6"),insertion)
		move_child(get_node("Home"),insertion+1)
	for i in path:
		var row := get_node("Zone"+str(i))
		var before: bool = path.find(i) < path.find(region)
		row.get_node("Icon").texture = Art.region_mark(i, "open" if before else "current" if i==region else "closed")
		row.get_node("Copy/Name").text = World.NAMES[i] if map_version >= 6 else row.get_node("Copy/Name").text
		row.get_node("Copy/State").text = "공급 연결" if before else "지금 여기" if i==region else "닫힘"
		row.get_node("Icon").modulate = MapMaterial.TRAIL if before else MapMaterial.PICK if i==region else MapMaterial.FUTURE
		row.get_node("Copy/Name").modulate = MapMaterial.INK if i==region else MapMaterial.MUTED
	queue_redraw()
func _draw() -> void:
	if not has_node("Home"): return
	var top: float = $ControlRoom.position.y+14
	var bottom: float = $Home.position.y+14
	draw_dashed_line(Vector2(14,top),Vector2(14,bottom),MapMaterial.OFF,2,4,false)
	var here: float = get_node("Zone"+str(region)).position.y+14
	var at := path.find(region)
	var next: float = get_node("Zone"+str(path[at+1])).position.y+14 if at+1<path.size() else top
	var end: float = lerpf(here,next,progress)
	draw_line(Vector2(14,bottom),Vector2(14,end),MapMaterial.TRAIL,4,false)
	draw_rect(Rect2(8,end-2,12,4),MapMaterial.PICK)
	# Keep the supply line out of each stencil's negative space; the open coupling
	# supplies its own short shaft at the bottom of the mark.
	var stops := ["ControlRoom","Home"]
	for id in path: stops.append("Zone"+str(id))
	for stop in stops:
		var row: Control=get_node(stop)
		var icon: Control=row.get_node("Icon")
		draw_rect(Rect2(row.position+icon.position,icon.size),MapMaterial.BACKGROUND)
func _ready() -> void: resized.connect(queue_redraw); sort_children.connect(queue_redraw)
