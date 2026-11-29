extends SceneTree
## Music mix (2026-11-24, Steam first): Music/Effects buses, the music_volume preference, the
## scene keys and the hidden 음악 row while no track exists.
const Feedback = preload("res://redesign/presentation_feedback.gd")
const Preferences = preload("res://redesign/preferences.gd")
const Campaign = preload("res://redesign/campaign.gd")
var failures: Array = []
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: " + label)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/"): quit(2); return
	var feedback = Feedback.new()
	root.add_child(feedback)
	await process_frame
	check(AudioServer.get_bus_index("Music") != -1 and AudioServer.get_bus_index("Effects") != -1, "Music and Effects buses exist")
	check(feedback.players.all(func(p): return p.bus == &"Effects") and feedback.music.bus == &"Music", "effects on Effects, music on Music")
	feedback.configure({"effects_volume": 0.5, "music_volume": 0.0, "motion": "normal"})
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "music 끄기 mutes the Music bus")
	feedback.configure({"effects_volume": 0.5, "music_volume": 1.0, "motion": "normal"})
	check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Effects")), "music on, effects unaffected")
	check(not Feedback.has_music(), "no track yet: the 음악 row stays hidden")
	feedback.scene_music("combat")
	await create_timer(1.6).timeout
	check(feedback.music_key == "combat" and not feedback.music.playing, "a scene without a track is silent")
	var prefs = Preferences.new()
	var path := "user://music_prefs_test.json"
	check(prefs.set_value("music_volume", 0.25, path) == OK and is_equal_approx(float(prefs.data.music_volume), 0.25), "music_volume saves")
	var again = Preferences.new()
	again.load_preferences(path)
	check(is_equal_approx(float(again.data.music_volume), 0.25) and is_equal_approx(float(again.data.effects_volume), 0.5), "music_volume reloads beside effects_volume")
	check(prefs.set_value("music_volume", "loud", path) != OK, "a non-number volume is refused")
	var old = Preferences.new()
	var file := FileAccess.open("user://music_prefs_old.json", FileAccess.WRITE)
	file.store_string("{\"version\":1,\"effects_volume\":0.75}"); file.close()
	old.load_preferences("user://music_prefs_old.json")
	check(is_equal_approx(float(old.data.music_volume), 0.5) and is_equal_approx(float(old.data.effects_volume), 0.75), "an older preference file gets music 50% and keeps its effects")
	var screen = load("res://redesign/main.tscn").instantiate()
	root.add_child(screen)
	await process_frame
	check(screen.music_key() == "title", "title scene key")
	var c = Campaign.new()
	c.start("single", 17, 0, "balanced", Campaign.Content.RouteMap.VERSION, "carrier", true)
	while c.departure_pending(): c.advance_departure(false)
	screen.campaign = c; screen.page = "run"
	check(screen.music_key() == "map", "map scene key")
	var first: Array = c.choices().filter(func(n): return str(n.kind) == "combat")
	c.enter(int(first[0].id))
	check(screen.music_key() == "combat", "combat scene key")
	print("MUSIC MIX RULES COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
