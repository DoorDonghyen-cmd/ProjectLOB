extends "res://tests/art_finish_v3_review.gd"
## 장전 판 배치 시안 (2026-11-30, 아트 마감 1번 '장전 판이 주인공을 가린다', 사용자 "진행해 줘"): the
## same opening loading under each hand_loading.gd placement, at 1920×1080 and 1280×800 — the first
## 1구역 fight (three cards) and a 3구역 fight with every v3 card in the bag. Prints the hero box, the
## rack and the nearest enemy body for each picture.
const HandLoading = preload("res://redesign/campaign_hud/hand_loading.gd")
const PLACEMENTS := ["left", "right", "beside", ""]

func third_region_run():
	var c = fresh_run()
	for id in preload("res://redesign/ammo_v3.gd").POOL: c.model.s.deck.append(id)
	c.s.region = 2
	var rooms: Array = c.current_nodes()
	var fights: Array = rooms.filter(func(n): return str(n.kind) == "combat" and not bool(n.get("elite", false)))
	var target: Dictionary = fights[0]
	var before: Array = rooms.filter(func(n): return n.next.has(target.id))
	if before.is_empty(): c.s.floor = 0; c.s.node = -1
	else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
	c.s.phase = "map"
	c.enter(int(target.id))
	return c

func shoot(label: String) -> void:
	for placement in PLACEMENTS:
		HandLoading.placement = placement
		var panel = host.find_child("HandLoading", true, false)
		check(panel != null, label + " opens the loading")
		if panel == null: return
		panel._relayout()
		await photo("%s_%s" % [label, "chosen" if placement.is_empty() else placement])
		var hero: Rect2 = panel.hero_rect()
		var tray: Rect2 = Rect2(panel.tray.position, panel.tray.size)
		var board = host.find_child("Battle", true, false)
		var near := 99999.0
		if board != null and board.has_method("concept_rect"):
			for i in range(board.enemies.size()):
				var body: Rect2 = board.concept_rect(i)
				near = minf(near, body.position.x + board.get_global_rect().position.x - panel.get_global_rect().position.x)
		var keys: Control = host.find_child("HandKeys", true, false) as Control
		var keys_box := Rect2(keys.position, keys.size) if keys != null else Rect2()
		print("RACK %s|%s|hero=%s|tray=%s|keys=%s|hero_covered=%s|enemy_front=%d" % [label, placement, str(hero), str(tray), str(keys_box), str(tray.intersects(hero) or keys_box.intersects(hero)), int(near)])
		if placement.is_empty():
			check(not tray.intersects(hero) and keys != null and not keys_box.intersects(hero) and not keys_box.intersects(tray), label + " the chosen rack and key plate leave the hero clear")
	HandLoading.placement = ""

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/art_finish_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	var prefs=preload("res://redesign/preferences.gd").new();prefs.data.first_steps_done=true;prefs.save_preferences()
	for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size=extent
		if is_instance_valid(host):host.free()
		if FileAccess.file_exists(Campaign.SAVE):DirAccess.remove_absolute(Campaign.SAVE)
		host=load("res://redesign/main.tscn").instantiate();host.save_enabled=false;root.add_child(host);await settle()
		var c=fresh_run()
		var first:Array=c.choices().filter(func(n):return str(n.kind)=="combat")
		c.enter(int(first[0].id));await remount(c)
		await shoot("first")
		await remount(third_region_run())
		await shoot("third")
	if is_instance_valid(host):host.queue_free();host=null
	await settle()
	print("ART FINISH REVIEW COMPLETE captures=%d checks=%d failures=%d"%[screens.size(),checks,failures.size()]);quit(0 if failures.is_empty() else 1)
