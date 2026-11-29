extends VBoxContainer
## 원정 여정 (2026-11-25, Steam quality "결과 화면은 수치 나열 위주"): one row per region the run
## reached, in the order it went — the region, how many fights were won there and a bar for the
## biggest single shot fired there (bars share one scale, so the run's growth reads at a glance).
## The region where a lost run ended is marked red. Shown on the 상세 기록 page.

const Ammo = preload("res://redesign/content.gd")
const World = preload("res://redesign/world_regions.gd")
const GOLD := Color("e9c27f")
const TEXT := Color("ebe2d1")
const MUTED := Color("a59c8b")
const LOST := Color("e5a28d")
const BAR_BACK := Color(0.16, 0.14, 0.12)

## Rows: {region, number, name, clears, peak, peak_id, last}. Fights are matched to regions through
## the combat history's encounter node and the map's enter log (both kept for the whole run).
static func rows(run) -> Array:
	var order: Array = []
	var by := {}
	var enters: Array = []
	for entry in run.s.get("log", []):
		var region := int(entry.get("region", 0))
		var action := str(entry.get("action", ""))
		if action == "enter":
			enters.append([int(entry.get("detail", {}).get("id", -1)), region])
			if not by.has(region):
				by[region] = {"region": region, "clears": 0, "peak": 0, "peak_id": ""}
				order.append(region)
		elif action == "clear" and by.has(region):
			by[region].clears += 1
	var cursor := 0
	var current := -1
	for event in run.model.s.get("history", []):
		var action := str(event.get("action", ""))
		if action == "encounter" and event.has("node"):
			var node := int(event.node)
			while cursor < enters.size() and int(enters[cursor][0]) != node: cursor += 1
			if cursor < enters.size():
				current = int(enters[cursor][1])
				cursor += 1
		elif action == "fire" and by.has(current):
			for shot in event.get("detail", {}).get("results", []):
				var damage := int(shot.get("damage", 0))
				var id := str(shot.get("id", ""))
				if Ammo.AMMO.has(id) and damage > int(by[current].peak):
					by[current].peak = damage
					by[current].peak_id = id
	var result: Array = []
	var map_version := int(run.s.get("map_version", 1))
	for region in order:
		var row: Dictionary = by[region]
		row.number = World.ordinal(int(region), map_version) + 1
		row.name = str(run.region_info(int(region)).get("name", ""))
		row.last = region == order.back()
		result.append(row)
	return result

func present(run, won: bool, tight: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var data := rows(run)
	visible = not data.is_empty()
	if data.is_empty(): return
	# One line of columns (about 46 high): the 상세 기록 page must still fit a 540-high screen.
	var chart := HBoxContainer.new()
	chart.name = "Chart"
	chart.add_theme_constant_override("separation", 6)
	add_child(chart)
	var caption := _label("구역별\n가장 큰 한 발", MUTED)
	caption.name = "JourneyHeading"
	caption.custom_minimum_size.x = 104
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chart.add_child(caption)
	var top := 1
	for row in data: top = maxi(top, int(row.peak))
	var bar_height := 22.0 if tight else 26.0
	for row in data:
		var ended: bool = not won and bool(row.last)
		var color := LOST if ended else GOLD
		var cell := VBoxContainer.new()
		cell.name = "Region%d" % int(row.number)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 2)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		var round_name := str(Ammo.AMMO[row.peak_id].name) if Ammo.AMMO.has(row.peak_id) else "기록 없음"
		cell.tooltip_text = "%d구역 %s\n전투 %d승 · 가장 큰 한 발 %d (%s)%s" % [int(row.number), row.name, int(row.clears), int(row.peak), round_name, "\n여기서 멈췄습니다" if ended else ""]
		chart.add_child(cell)
		var well := Control.new()
		well.custom_minimum_size = Vector2(0, bar_height)
		well.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(well)
		var back := ColorRect.new()
		back.color = BAR_BACK
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		well.add_child(back)
		var bar := ColorRect.new()
		bar.name = "Bar"
		bar.color = color.darkened(0.15)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_bottom = 1.0
		bar.anchor_top = 1.0 - clampf(float(row.peak) / float(top), 0.0, 1.0)
		well.add_child(bar)
		var value := _label(str(int(row.peak)), TEXT)
		value.name = "Peak"
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value.set_anchors_preset(Control.PRESET_FULL_RECT)
		value.add_theme_color_override("font_outline_color", Color(0.04, 0.035, 0.03))
		value.add_theme_constant_override("outline_size", 4)
		well.add_child(value)
		var name_label := _label("%d구역" % int(row.number), color)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(name_label)

func _label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	return label
