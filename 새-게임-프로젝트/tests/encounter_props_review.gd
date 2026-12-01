extends "res://tests/art_finish_v3_review.gd"
## 조우 소품 (2026-11-30, 아트 마감 4번, 사용자 "다음 작업 진행해 줘"): each of the seven v3 encounter
## scenes, entered on a real map room of that kind, at 1920×1080 and 1280×800. Checks the scene's prop
## is drawn on the floor line between the hero and the story panel, clear of both.
const Encounters = preload("res://redesign/ammo_v3.gd")

func run_at(kind: String):
	for run_seed in range(17, 400):
		var c = CurrentRun.new()
		c.draw_seed_for_replay = func(): return "241124"
		c.start("single", run_seed, 0, "balanced", CurrentRun.Content.RouteMap.VERSION, "work", true)
		c.begin_ascension()
		c.enable_special_hand()
		while c.departure_pending(): c.advance_departure(true)
		for region in range(3):
			c.s.region = region
			var rooms: Array = c.current_nodes()
			var targets: Array = rooms.filter(func(n): return str(n.kind) == "event" and str(n.get("event", "")) == kind)
			if targets.is_empty(): continue
			var target: Dictionary = targets[0]
			var before: Array = rooms.filter(func(n): return n.next.has(target.id))
			if before.is_empty(): c.s.floor = 0; c.s.node = -1
			else: c.s.floor = int(before[0].floor); c.s.node = int(before[0].id)
			c.s.phase = "map"
			if c.enter(int(target.id)): return c
	return null

func run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa_runtime/art_finish_20261125/"):quit(2);return
	output=OS.get_environment("QA_OUTPUT_DIR");root.content_scale_size=Vector2i.ZERO;root.content_scale_factor=1;Input.emulate_mouse_from_touch=true
	var prefs=preload("res://redesign/preferences.gd").new();prefs.data.first_steps_done=true;prefs.save_preferences()
	for extent in [Vector2i(1920,1080),Vector2i(1280,800)]:
		root.size=extent
		if is_instance_valid(host):host.free()
		if FileAccess.file_exists(Campaign.SAVE):DirAccess.remove_absolute(Campaign.SAVE)
		host=load("res://redesign/main.tscn").instantiate();host.save_enabled=false;root.add_child(host);await settle()
		for kind in Encounters.ENCOUNTERS:
			var c = run_at(kind)
			check(c != null, kind + " has a map room")
			if c == null: continue
			await remount(c)
			await photo("prop_" + kind)
			var screen = host.find_child("EventScreen", true, false)
			if screen == null:
				for child in host.find_children("*", "Control", true, false):
					if child.has_method("prop_rect"): screen = child; break
			check(screen != null and screen.kind == kind, kind + " opens its scene")
			if screen == null: continue
			var prop: Rect2 = screen.prop_rect()
			var hero: Rect2 = screen.actor_rect()
			var panel: Rect2 = Rect2(screen.panel.position, screen.panel.size)
			print("PROP %s|%s|prop=%s|hero=%s|panel=%s" % [kind, str(extent), str(prop), str(hero), str(panel)])
			check(prop.size.x > 0, kind + " draws its prop")
			check(not prop.intersects(hero) and not prop.intersects(panel), kind + " prop clears the hero and the panel")
			check(absf(prop.end.y - hero.end.y) < 1.0, kind + " prop stands on the hero's floor")
	if is_instance_valid(host):host.queue_free();host=null
	await settle()
	print("ART FINISH REVIEW COMPLETE captures=%d checks=%d failures=%d"%[screens.size(),checks,failures.size()]);quit(0 if failures.is_empty() else 1)
