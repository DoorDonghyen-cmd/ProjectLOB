extends "res://tests/launch_tour.gd"
## Combat sound cues in the live magazine combat (2026-11-17, user: "소리 검사 묶음 추가해 줘").
## Replaces the retired presentation_feedback_runner's combat checks. Restores real measured combat
## entries (qa_runtime/zone_pressure_20261115), presses the real 사격 key and records which cues the
## combat HUD's sound node plays, and when. Nothing is listened to: this checks that the right cue
## plays at the right event, not how it sounds.
const SOURCE := "res://../qa_runtime/zone_pressure_20261115/asc_solver_a0/"
const Sound = preload("res://redesign/presentation_feedback.gd")
const Content = preload("res://redesign/content.gd")
const VOICES := ["fire_single", "fire_burst", "fire_scatter", "fire_heavy", "fire_amplifier"]
## The first fight of each gun: its voice, including the rental guns' borrowed voices.
const GUN_FIGHTS := {
	"single": ["single_17", "combat_single_17_r1_n101.json", "fire_single"],
	"burst": ["burst_17", "combat_burst_17_r1_n101.json", "fire_burst"],
	"scatter": ["scatter_17", "combat_scatter_17_r1_n101.json", "fire_scatter"],
	"heavy": ["heavy_17", "combat_heavy_17_r1_n101.json", "fire_heavy"],
	"amplifier": ["amplifier_17", "combat_amplifier_17_r1_n101.json", "fire_amplifier"],
	"rewinder": ["rewinder_17", "combat_rewinder_17_r1_n101.json", "fire_burst"],
	"deadbolt": ["deadbolt_17", "combat_deadbolt_17_r1_n101.json", "fire_single"],
}
var heard: Array = []
## History length before the scene's 사격 key, to read only that action's results.
var history_before := 0
var started := 0

func _heard(cue: String) -> void:
	heard.append([Time.get_ticks_msec() - started, cue])

func cues() -> Array:
	return heard.map(func(item): return str(item[1]))

func at(cue: String) -> Array:
	return heard.filter(func(item): return str(item[1]) == cue).map(func(item): return int(item[0]))

func apply_command(c, item: Dictionary) -> void:
	match str(item.action):
		"fire":
			c.model.s.fire_heat_trial.rounds = int(item.get("rounds", 0)); c.model.fire()
		"reload": c.model.reload_magazine()
		"cool": c.model.cool_magazine()
		"eject": c.model.eject_magazine_rounds(item.indices)
		"emergency": c.model.emergency_resupply()
	c.sync_combat()

## Loads a measured combat entry on screen, optionally replays it to its last command (`node`),
## fires once and listens for `seconds`. Returns the campaign, or null when the scene cannot run.
func fire_scene(label: String, dir_name: String, file: String, motion: String = "normal", node: int = -1, seconds: float = 3.2):
	var dir: String = ProjectSettings.globalize_path(SOURCE + dir_name)
	var data = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(file)))
	var c = Campaign.new()
	if not check(data is Dictionary and c.restore_state(data), label + " entry restores"): return null
	if node >= 0:
		var report = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("balance.json")))
		var path: Array = []
		for battle in report.battles:
			if int(battle.node) == node: path = battle.path
		for i in range(path.size() - 1): apply_command(c, path[i])
	host.campaign = c; host.model = c.model; host.page = "run"
	host._changed(); await settle(); await settle()
	var feedback = host.campaign_hud.hud.feedback if is_instance_valid(host.campaign_hud) and host.campaign_hud.hud != null else null
	if not check(feedback != null and feedback.get("sound") != null, label + " combat sound node"): return null
	feedback.preferences.data.motion = motion
	feedback.preferences.data.effects_volume = 0.5
	feedback.configure()
	if not feedback.sound.cue_played.is_connected(_heard): feedback.sound.cue_played.connect(_heard)
	if not await press(label, "Fire", c, seconds): return null
	return c

## Presses a combat key (Fire, Cool, Reload) and records the cues for `seconds`.
func press(label: String, key: String, c, seconds: float) -> bool:
	var button: Button = host.campaign_hud.node(key)
	if not check(button != null and button.is_visible_in_tree() and not button.disabled, "%s %s key ready" % [label, key]): return false
	history_before = int(c.model.s.history.size())
	heard.clear(); started = Time.get_ticks_msec()
	button.pressed.emit()
	await create_timer(seconds).timeout
	note("%s %s: %s" % [label, key, ", ".join(heard.map(func(item): return "%d %s" % [int(item[0]), str(item[1])]))])
	return true

func shot_results(c, before: int) -> Array:
	var shots: Array = []
	for event in c.model.s.history.slice(before):
		if str(event.get("action", "")) == "fire": shots.append_array(event.get("detail", {}).get("results", []))
	return shots

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("/qa_runtime/combat_sound_20261117/"): quit(2); return
	output = OS.get_environment("QA_OUTPUT_DIR")
	root.size = Vector2i(1170, 540)
	host = load("res://redesign/main.tscn").instantiate()
	root.add_child(host); await settle()

	# Assets: every cue the player knows loads, and the manifest lists each file.
	var probe = Sound.new()
	root.add_child(probe)
	await process_frame
	for cue in Sound.CUES: check(probe.streams.get(cue) != null, "cue asset loads " + cue)
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/feedback/manifest.json"))
	var files: Array = manifest.sounds.map(func(item): return str(item.file))
	check(Sound.CUES.all(func(cue): return files.has(cue + ".wav")), "manifest lists every cue")
	# Voice choice without the scene: rental guns borrow, an unknown gun falls back to "fire".
	probe.configure({"effects_volume": 0.5, "motion": "normal"})
	for pair in [["single", "fire_single"], ["rewinder", "fire_burst"], ["deadbolt", "fire_single"], ["prototype", "fire"]]:
		probe.trace.clear(); probe.last_played.clear()
		probe.shot({"id": "basic"}, str(pair[0]))
		check(probe.trace.has(pair[1]), "voice for %s is %s" % pair)
	probe.queue_free()

	# 1 · Every gun fires in its own voice, and only its voice (no generic "fire").
	for gun in GUN_FIGHTS:
		var spec: Array = GUN_FIGHTS[gun]
		var c = await fire_scene(gun, spec[0], spec[1], "normal", -1, 1.6)
		if c == null: continue
		check(cues().has(spec[2]), "%s fires as %s" % [gun, spec[2]])
		check(not cues().has("fire") and VOICES.filter(func(v): return v != spec[2]).all(func(v): return not cues().has(v)), "%s uses no other voice" % gun)

	# 2 · Rivet, plain hits: hit sounds, no kill, no amplify, no part latch.
	var plain = await fire_scene("rivet plain", "single_17", "combat_single_17_r1_n101.json")
	if plain != null:
		check(cues().count("hit") >= 2, "plain hits sound as hit")
		check(not cues().has("kill") and not cues().has("amplify") and not cues().has("part") and not cues().has("finish"), "plain hits stay plain")

	# 3 · Ratchet, two kills with parts that grow the number.
	# 3.6s: the forced cooling after the overheat sounds at about 2.5s. (4.5s before 보통 became 0.8 on
	# 2026-11-27; the "ready again" cue that ends the cooling, like after a manual cool, now lands at
	# about 4.45s and stays outside the window, as it did at the old speed.)
	var ratchet = await fire_scene("ratchet kills", "burst_43", "combat_burst_43_r3_n20101.json", "normal", -1, 3.6)
	if ratchet != null:
		# One kill cue per shot that kills, its main target or a chained one.
		var kills := shot_results(ratchet, history_before).filter(func(r):
			if int(r.get("damage", 0)) > 0 and int(r.get("hp", 1)) <= 0: return true
			return r.get("secondary", []).any(func(x): return int(x.get("damage", 0)) > 0 and int(x.get("hp", 1)) <= 0)).size()
		check(at("kill").size() == kills and kills >= 2, "each killing shot sounds as kill (%d)" % kills)
		check(not cues().has("finish"), "a kill with reinforcements left is not a finish")
		check(at("amplify").size() >= 1, "a grown number sounds as amplify")
		# The amplify cue starts with its impact: its landing then meets the number's 0.11s swap.
		check(at("amplify").all(func(t): return at("kill").any(func(k): return absi(k - t) <= 20) or at("hit").any(func(h): return absi(h - t) <= 20)), "amplify starts on an impact")
		check(at("fire_power").all(func(t): return not at("kill").any(func(k): return absi(k - t) <= 20)), "no payoff thump stacked on a kill")
		# The third shot overheats: one overheat cue, then the forced cooling sounds as cooling,
		# never as a magazine swap (2026-11-17, user: "과열·교체·냉각 소리 검사도 추가해 줘").
		var overheated := shot_results(ratchet, history_before).any(func(r): return r.get("overheated", false))
		check(overheated, "ratchet fixture overheats")
		check(at("overheat").size() == 1, "overheat sounds once")
		check(at("cool").size() == 1 and at("overheat").size() == 1 and at("cool")[0] > at("overheat")[0], "forced cooling after the overheat sounds as cool")
		check(not cues().has("reload") and not cues().has("ready"), "forced cooling is not a magazine swap")

	# 3b · Cooling with the magazine kept: one cool cue, no swap sounds.
	var cooled = await fire_scene("rivet cooling", "single_17", "combat_single_17_r1_n101.json", "normal", -1, 1.6)
	if cooled != null and await press("rivet cooling", "Cool", cooled, 2.4):
		check(cooled.model.s.history.slice(history_before).any(func(e): return str(e.get("action", "")) == "cool"), "cooling fixture records a cool action")
		check(at("cool").size() == 1, "cooling sounds once as cool")
		check(not cues().has("reload") and not cues().has("overheat") and not cues().any(func(cue): return cue.begins_with("fire")), "cooling makes no swap, overheat or shot sound")

	# 3c · Magazine swap: one reload cue as it starts, one ready cue once the gun is ready.
	var swapped = await fire_scene("rivet swap", "single_17", "combat_single_17_r1_n101.json", "normal", -1, 1.6)
	if swapped != null and await press("rivet swap", "Reload", swapped, 3.0):
		check(swapped.model.s.history.slice(history_before).any(func(e): return str(e.get("action", "")) == "reload"), "swap fixture records a reload action")
		check(at("reload").size() == 1, "a swap sounds once as reload")
		check(at("ready").size() == 1 and at("ready")[0] > at("reload")[0], "the swap ends with one ready cue")
		check(not cues().has("cool") and not cues().has("overheat"), "a swap is not cooling")

	# 4 · The last blow: finish, not kill; no amplify (the finish shows its final number at once).
	var finish = await fire_scene("finish", "burst_43", "combat_burst_43_r5_n41002.json", "normal", 41002)
	if finish != null:
		check(at("finish").size() == 1, "the last kill sounds once as finish")
		check(not cues().has("kill") and not cues().has("amplify"), "finish replaces kill and amplify")

	# 5 · '즉시' combat speed is silent in combat.
	var instant = await fire_scene("rivet instant", "single_17", "combat_single_17_r1_n101.json", "instant", -1, 1.2)
	if instant != null:
		check(not cues().any(func(cue): return cue == "fire" or cue.begins_with("fire_") or cue in ["hit", "kill", "finish", "amplify", "part"]), "instant combat plays no combat cues")

	# 6 · Equipping a drive or core part chimes once.
	var source_dir := ProjectSettings.globalize_path("res://../qa_runtime/ammo_upgrade_single_20261106/balance_final")
	var c = Campaign.new()
	if check(c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(source_dir.path_join("entry_single_17_r5.json")))), "equip entry restores"):
		await mount(c)
		await tap("city_deck")
		var part: String = str(c.equipped_parts()[0])
		check(Content.DRIVE_PARTS.has(part) or Content.is_core_part(part, c.model.s), "equip fixture is a drive or core part")
		await tap("Slot1"); await tap("Apply")
		await tap("Stored_" + part)
		heard.clear(); started = Time.get_ticks_msec()
		if not host.feedback.cue_played.is_connected(_heard): host.feedback.cue_played.connect(_heard)
		(host.find_child("Apply", true, false) as Button).pressed.emit()
		await create_timer(0.6).timeout
		check(c.is_equipped(part), "equip fixture equipped")
		check(at("equip_rare").size() == 1, "rare equip chimes once")
	# 7 · Shop purchase (2026-11-17, user: "상점 구매 소리 검사도 추가해 줘"): an accepted purchase
	# sounds one receipt; a sold-out or unaffordable purchase stays silent. Earned ratchet shop,
	# 18 Cr: offer 0 already sold, offer 1 제3 격발기 18 Cr, offer 2 30 Cr.
	var shop_c = Campaign.new()
	if check(shop_c.restore_state(JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../qa_runtime/ammo_upgrade_single_20261106/balance_final/shop_burst_17_r1_n503.json")))), "shop entry restores"):
		await mount(shop_c)
		var shop: Node = host.find_child("ShopScreen", true, false)
		check(shop != null and str(shop_c.s.phase) == "shop", "shop screen open")
		if shop != null:
			if not host.feedback.cue_played.is_connected(_heard): host.feedback.cue_played.connect(_heard)
			var offer: Dictionary = shop_c.s.offers[1]
			var credits := int(shop_c.s.credits)
			check(not offer.sold and int(offer.price) <= credits and bool(shop_c.s.offers[0].sold) and int(shop_c.s.offers[2].price) > credits - int(offer.price), "shop fixture: one affordable, one sold, one too dear after buying")
			(shop.find_child("Offer1", true, false) as Button).pressed.emit()
			await settle()
			heard.clear(); started = Time.get_ticks_msec()
			(shop.find_child("Buy", true, false) as Button).pressed.emit()
			await settle(); await create_timer(0.3).timeout
			note("shop buy: %s" % ", ".join(cues()))
			check(bool(shop_c.s.offers[1].sold) and int(shop_c.s.credits) == credits - int(offer.price), "shop purchase accepted")
			check(at("confirm").size() == 1, "an accepted purchase sounds one receipt")
			for attempt in [[1, "the same offer again"], [0, "an offer sold before"], [2, "an unaffordable offer"]]:
				heard.clear()
				var accepted: bool = host._campaign_action("buy", attempt[0])
				await settle()
				check(not accepted and not cues().has("confirm"), "buying %s is rejected silently" % attempt[1])
	FileAccess.open(output.path_join("sound_log.txt"), FileAccess.WRITE).store_string("\n".join(log_lines))
	print("COMBAT SOUND CUES COMPLETE checks=%d failures=%d" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
