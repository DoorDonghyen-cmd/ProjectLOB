extends SceneTree
## Probe: every ammo id with its source, effect and attack flag (hand build v2 design, 2026-11-27).
const Content = preload("res://redesign/content.gd")
func _initialize() -> void:
	var ids: Array = Content.AMMO.keys()
	ids.sort()
	var line := PackedStringArray()
	for id in ids:
		if str(id).ends_with("_f"): continue
		line.append("%s[%s|%s|%s|%d]" % [id, Content.source_id(str(id)), str(Content.AMMO[id].get("effect","")), "A" if Content.is_attack(str(id)) else "S", Content.slot_cost(str(id))])
	print(" ".join(line))
	quit(0)
