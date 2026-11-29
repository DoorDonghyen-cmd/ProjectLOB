extends "res://tests/supply_live_ui.gd"
## 문구 수집 (2026-11-22, user: "문구들이랑 사람이 이해할 수 있는 표현과 단어들로 정리해 줘 · 게임 전체적으로
## 검토 · AI슬롭 같은 단어와 표현들이 없으면 좋겠어"). Opens each screen of a new run on the real main
## scene and writes every visible text (labels, buttons, rich text) per screen to
## QA_OUTPUT_DIR/text_harvest.txt, for a reading pass. Not a pass/fail check.
const Data = preload("res://redesign/campaign_content.gd")
var lines: PackedStringArray = []

func kind_of(n: Dictionary) -> String:
	if str(n.kind) == "supply" and n.get("workshop", false): return "workshop"
	return str(n.kind)

func new_run(gun: String = "single"):
	var c = Campaign.new()
	c.start(gun, 17, 0, "balanced", Data.RouteMap.VERSION, "carrier", true)
	if c.has_method("advance_departure"): c.advance_departure(true)
	return c

func walk_to(c, target: Dictionary) -> void:
	var rooms: Array = c.current_nodes()
	var parents: Array = rooms.filter(func(n): return n.next.has(target.id))
	if parents.is_empty():
		c.enter(int(target.id)); return
	var parent: Dictionary = parents[0]
	var path: Array = [parent.id]
	var walk: Dictionary = parent
	while int(walk.floor) > 1:
		walk = rooms.filter(func(n): return n.next.has(walk.id))[0]
		path.push_front(walk.id)
	c.s.node = parent.id; c.s.floor = parent.floor; c.s.visited = path
	c.enter(int(target.id))

func harvest(screen: String) -> void:
	await settle()
	var seen: Dictionary = {}
	lines.append("== %s ==" % screen)
	for node in host.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree(): continue
		var text := ""
		if control is Label: text = (control as Label).text
		elif control is Button: text = (control as Button).text
		elif control is RichTextLabel: text = (control as RichTextLabel).get_parsed_text()
		text = text.strip_edges()
		if text.is_empty() or seen.has(text): continue
		seen[text] = true
		lines.append("  " + text.replace("\n", " ⏎ "))
	lines.append("")

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1280, 800)
	# Map.
	var c = new_run()
	await mount(c); await harvest("지도")
	# Build workspace from the map.
	await tap("city_deck"); await harvest("빌드 작업실")
	# First combat.
	c = new_run()
	var first: Dictionary = c.choices().filter(func(n): return str(n.kind) == "combat")[0]
	c.enter(int(first.id))
	await mount(c); await harvest("전투")
	# Battle reward.
	c = new_run()
	var fight: Dictionary = c.current_nodes().filter(func(n): return str(n.kind) == "combat" and int(n.floor) == 3)[0]
	c.s.floor = fight.floor; c.s.node = fight.id; c.s.visited = [fight.id]; c.s.phase = "reward"; c.s.resolved = false
	c.s.clears = 3; c.s.opening_reward_step = 2
	await mount(c); await harvest("전투 보상")
	# Bosses (1구역: 희귀, 2구역: 에픽) and the gate.
	for region in [0, 1]:
		c = new_run()
		var boss: Dictionary = Data.nodes(region, int(c.s.seed), int(c.s.map_version)).filter(func(n): return str(n.kind) == "boss")[0]
		c.s.region = region; c.s.floor = boss.floor; c.s.node = boss.id; c.s.visited = [boss.id]; c.s.phase = "reward"; c.s.resolved = false
		await mount(c); await harvest("%d구역 보스 보상" % (region + 1))
		if region == 0:
			c.reward("skip")
			await mount(c); await harvest("관문 · 개조")
			var options: Array = c.gate_options()
			if not options.is_empty(): c.gate(str(options[0]))
			await mount(c); await harvest("관문 · 재정비")
	# Places.
	for kind in ["shop", "workshop", "supply", "event"]:
		c = new_run()
		var places: Array = c.current_nodes().filter(func(n): return kind_of(n) == kind)
		if places.is_empty(): continue
		walk_to(c, places[0])
		c.s.credits = 60
		await mount(c); await harvest({"shop": "상점", "workshop": "공방", "supply": "탄약고", "event": "조우"}[kind])
	FileAccess.open(output.path_join("text_harvest.txt"), FileAccess.WRITE).store_string("\n".join(lines))
	print("TEXT HARVEST lines=%d" % lines.size())
	quit(0)
